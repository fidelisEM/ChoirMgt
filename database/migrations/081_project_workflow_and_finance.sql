-- 081: Projects: an approval workflow, milestones, funding records, a history
-- of changes, project updates, and money that is voided, never deleted.
-- Needs migrations 027, 037 and 079. Run it BEFORE deploying the app that
-- uses it. Existing projects, tasks and expenses are kept as they are.
--
-- What changes, in plain words:
--  * A new project starts as a DRAFT. It is submitted, reviewed and approved
--    or rejected (with a reason) by someone who oversees projects, never by
--    the person who made or submitted it (a platform admin excepted). Only
--    then can it be started. Projects that already exist are treated as
--    approved ("planned" stays a valid status for them).
--  * The status can no longer be written directly: it moves through
--    submit_project, review_project, decide_project, start_project,
--    hold_project, cancel_project and close_project.
--  * Closing needs every task done or cancelled, every milestone achieved
--    and a final report. Progress is counted from tasks and milestones; a
--    hand-typed figure is only used when there are none, and never reaches
--    100 before completion.
--  * Money: project_funding records funds received. Funds and expenses are
--    always in the project's own currency, so currencies never mix, and
--    neither can be edited or deleted; a mistake is voided with a reason
--    and stays on record. The budget and currency are fixed once the
--    project is submitted (a choir admin can still correct them, and it is
--    written down).
--  * project_audit: who changed what, when (status, budget, dates,
--    coordinator, money, tasks, milestones, decisions).
--  * Notifications through the existing in-app system: a proposal waiting,
--    a decision, an assigned task, a completed project.
--  * projects_summary / projects_page: the cards and the list, counted and
--    paged here. Money is returned only to people who manage or oversee
--    projects; members get approved, public projects with no money.

-- --------------------------------------------------------------- columns
alter table public.projects
  add column if not exists code text,
  add column if not exists priority text not null default 'normal',
  add column if not exists location text,
  add column if not exists fundraising_target numeric(14, 2),
  add column if not exists submitted_at timestamptz,
  add column if not exists submitted_by uuid references public.users(id),
  add column if not exists reviewed_by uuid references public.users(id),
  add column if not exists reviewed_at timestamptz,
  add column if not exists decision_note text,
  add column if not exists completed_at timestamptz,
  add column if not exists cancelled_reason text;

alter table public.projects drop constraint if exists projects_priority_check;
alter table public.projects add constraint projects_priority_check
  check (priority in ('low', 'normal', 'high', 'urgent'));
alter table public.projects drop constraint if exists projects_fundraising_check;
alter table public.projects add constraint projects_fundraising_check
  check (fundraising_target is null or fundraising_target > 0);

do $$
declare
  rule record;
begin
  for rule in
    select conname from pg_constraint
    where conrelid = 'public.projects'::regclass and contype = 'c'
      and pg_get_constraintdef(oid) ~ '\mstatus\M'
      and pg_get_constraintdef(oid) !~ 'manual_progress'
  loop
    execute format('alter table public.projects drop constraint %I', rule.conname);
  end loop;
end $$;
alter table public.projects add constraint projects_status_check
  check (status in ('draft', 'submitted', 'under_review', 'approved', 'rejected',
                    'planned', 'active', 'on_hold', 'completed', 'cancelled'));
alter table public.projects alter column status set default 'draft';

-- A short, readable project number per choir: PRJ-001, PRJ-002 ...
update public.projects p set code = n.code
from (
  select id, 'PRJ-' || lpad(row_number() over (partition by choir_id order by created_at, id)::text, 3, '0') as code
  from public.projects where code is null
) n
where p.id = n.id;
create unique index if not exists projects_code_idx on public.projects (choir_id, code);

create or replace function public.projects_before_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  nxt int;
begin
  if coalesce(current_setting('app.project_flow', true), '') <> 'on'
     and new.status <> 'draft' then
    raise exception 'A new project starts as a draft and goes through approval'
      using errcode = 'P0001';
  end if;
  if new.code is null then
    perform pg_advisory_xact_lock(hashtext('project-code-' || new.choir_id::text));
    select coalesce(max(nullif(regexp_replace(code, '\D', '', 'g'), '')::int), 0) + 1
      into nxt from public.projects where choir_id = new.choir_id;
    new.code := 'PRJ-' || lpad(nxt::text, 3, '0');
  end if;
  return new;
end;
$$;
drop trigger if exists projects_before_insert on public.projects;
create trigger projects_before_insert
  before insert on public.projects
  for each row execute function public.projects_before_insert();

create or replace function public.projects_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status is distinct from old.status
     and coalesce(current_setting('app.project_flow', true), '') <> 'on' then
    raise exception 'Change a project''s status through the approval steps'
      using errcode = 'P0001';
  end if;
  if new.choir_id is distinct from old.choir_id then
    raise exception 'A project cannot move to another choir' using errcode = 'P0001';
  end if;
  if (new.budget is distinct from old.budget or new.currency is distinct from old.currency)
     and old.status not in ('draft', 'rejected')
     and not public.choir_can(old.choir_id, 'assign_roles') then
    raise exception 'The budget is fixed once a project is submitted' using errcode = '42501';
  end if;
  if new.currency is distinct from old.currency and (
       exists (select 1 from public.project_funding where project_id = old.id)
       or exists (select 1 from public.project_expenses where project_id = old.id)) then
    raise exception 'The currency cannot change once money is recorded' using errcode = 'P0001';
  end if;
  if new.manual_progress >= 100 and new.status <> 'completed' then
    raise exception 'Progress reaches 100 only when the project is completed'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create or replace function public.projects_protect_delete()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.status not in ('draft', 'rejected')
     or exists (select 1 from public.project_funding where project_id = old.id)
     or exists (select 1 from public.project_expenses where project_id = old.id) then
    raise exception 'A project that was submitted or has money recorded is kept. Cancel it instead.'
      using errcode = 'P0001';
  end if;
  return old;
end;
$$;

-- ------------------------------------------------------ tasks, milestones
alter table public.project_tasks
  add column if not exists description text,
  add column if not exists start_on date,
  add column if not exists priority text not null default 'normal',
  add column if not exists status text not null default 'not_started',
  add column if not exists notes text;
alter table public.project_tasks drop constraint if exists project_tasks_status_check;
alter table public.project_tasks add constraint project_tasks_status_check
  check (status in ('not_started', 'in_progress', 'completed', 'blocked', 'cancelled'));
alter table public.project_tasks drop constraint if exists project_tasks_priority_check;
alter table public.project_tasks add constraint project_tasks_priority_check
  check (priority in ('low', 'normal', 'high', 'urgent'));
update public.project_tasks set status = 'completed' where done and status = 'not_started';

-- The old "done" tick and the new status always agree.
create or replace function public.project_tasks_sync()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if new.done and new.status = 'not_started' then new.status := 'completed'; end if;
  elsif new.done is distinct from old.done and new.status is not distinct from old.status then
    new.status := case when new.done then 'completed'
                       when old.status = 'completed' then 'not_started'
                       else new.status end;
  end if;
  new.done := (new.status = 'completed');
  if new.done then
    new.done_at := coalesce(new.done_at, now());
  else
    new.done_at := null;
  end if;
  return new;
end;
$$;
drop trigger if exists project_tasks_sync on public.project_tasks;
create trigger project_tasks_sync
  before insert or update on public.project_tasks
  for each row execute function public.project_tasks_sync();

create table if not exists public.project_milestones (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  title text not null,
  description text,
  target_on date,
  responsible_id uuid references public.users(id),
  achieved boolean not null default false,
  achieved_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists project_milestones_project_idx
  on public.project_milestones (project_id);
alter table public.project_milestones enable row level security;

drop policy if exists "Leaders read milestones" on public.project_milestones;
create policy "Leaders read milestones" on public.project_milestones
  for select using (
    exists (select 1 from public.projects p
            where p.id = project_milestones.project_id
              and (public.choir_can(p.choir_id, 'manage_projects')
                   or public.choir_can(p.choir_id, 'oversee_projects')
                   or (p.is_public and p.status in ('approved', 'planned', 'active', 'on_hold', 'completed')
                       and public.is_choir_member(p.choir_id))))
  );
drop policy if exists "Managers write milestones" on public.project_milestones;
create policy "Managers write milestones" on public.project_milestones
  for all
  using (exists (select 1 from public.projects p
                 where p.id = project_milestones.project_id
                   and public.choir_can(p.choir_id, 'manage_projects')))
  with check (exists (select 1 from public.projects p
                      where p.id = project_milestones.project_id
                        and public.choir_can(p.choir_id, 'manage_projects')));

create or replace function public.project_milestones_sync()
returns trigger
language plpgsql
as $$
begin
  new.achieved_at := case when new.achieved then coalesce(new.achieved_at, now()) else null end;
  return new;
end;
$$;
drop trigger if exists project_milestones_sync on public.project_milestones;
create trigger project_milestones_sync
  before insert or update on public.project_milestones
  for each row execute function public.project_milestones_sync();

-- --------------------------------------------------------------- money
alter table public.project_expenses
  add column if not exists category text,
  add column if not exists paid_to text,
  add column if not exists payment_method text,
  add column if not exists reference text,
  add column if not exists voided_at timestamptz,
  add column if not exists voided_by uuid references public.users(id),
  add column if not exists void_reason text;
create unique index if not exists project_expenses_reference_idx
  on public.project_expenses (project_id, lower(reference))
  where reference is not null and voided_at is null;

create table if not exists public.project_funding (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  amount numeric(14, 2) not null check (amount > 0),
  currency text not null,
  source text not null default '',
  contributor text,
  received_on date not null default current_date,
  reference text,
  notes text,
  recorded_by uuid references public.users(id),
  created_at timestamptz not null default now(),
  voided_at timestamptz,
  voided_by uuid references public.users(id),
  void_reason text
);
create index if not exists project_funding_project_idx on public.project_funding (project_id);
create unique index if not exists project_funding_reference_idx
  on public.project_funding (project_id, lower(reference))
  where reference is not null and voided_at is null;
alter table public.project_funding enable row level security;

-- Money may be recorded while a project is approved, running or on hold, and
-- always in the project's own currency.
create or replace function public.project_money_before_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  p record;
begin
  select status, currency into p from public.projects where id = new.project_id;
  if not found then raise exception 'Project not found'; end if;
  if p.status not in ('approved', 'planned', 'active', 'on_hold') then
    raise exception 'Money can be recorded only for an approved, active or paused project'
      using errcode = 'P0001';
  end if;
  if tg_table_name = 'project_funding' then
    new.currency := p.currency;
  end if;
  new.recorded_by := coalesce(new.recorded_by, auth.uid());
  return new;
end;
$$;

-- A record is never edited or deleted: it is voided, with a reason.
create or replace function public.project_money_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  o jsonb := to_jsonb(old) - 'voided_at' - 'voided_by' - 'void_reason';
  n jsonb := to_jsonb(new) - 'voided_at' - 'voided_by' - 'void_reason';
begin
  if tg_op = 'DELETE' then
    raise exception 'Financial records are kept. Void the record with a reason instead.'
      using errcode = 'P0001';
  end if;
  if o is distinct from n then
    raise exception 'A financial record cannot be edited. Void it and record it again.'
      using errcode = 'P0001';
  end if;
  if old.voided_at is not null then
    raise exception 'This record is already voided' using errcode = 'P0001';
  end if;
  if new.voided_at is not null then
    if nullif(btrim(coalesce(new.void_reason, '')), '') is null then
      raise exception 'A reason is needed to void a record' using errcode = '22023';
    end if;
    new.voided_at := now();
    new.voided_by := auth.uid();
  end if;
  return new;
end;
$$;

drop trigger if exists project_funding_insert on public.project_funding;
create trigger project_funding_insert before insert on public.project_funding
  for each row execute function public.project_money_before_insert();
drop trigger if exists project_funding_guard on public.project_funding;
create trigger project_funding_guard before update or delete on public.project_funding
  for each row execute function public.project_money_guard();
drop trigger if exists project_expenses_insert on public.project_expenses;
create trigger project_expenses_insert before insert on public.project_expenses
  for each row execute function public.project_money_before_insert();
drop trigger if exists project_expenses_guard on public.project_expenses;
create trigger project_expenses_guard before update or delete on public.project_expenses
  for each row execute function public.project_money_guard();

drop trigger if exists projects_guard on public.projects;
create trigger projects_guard before update on public.projects
  for each row execute function public.projects_guard();
drop trigger if exists projects_protect_delete on public.projects;
create trigger projects_protect_delete before delete on public.projects
  for each row execute function public.projects_protect_delete();

-- Who may see and record project money: people who run or oversee projects
-- read it; people who run projects or manage payments (the treasurer) record
-- and void it.
drop policy if exists "Leaders read funding" on public.project_funding;
create policy "Leaders read funding" on public.project_funding
  for select using (
    exists (select 1 from public.projects p where p.id = project_funding.project_id
            and (public.choir_can(p.choir_id, 'manage_projects')
                 or public.choir_can(p.choir_id, 'oversee_projects')))
  );
drop policy if exists "Record funding" on public.project_funding;
create policy "Record funding" on public.project_funding
  for insert with check (
    exists (select 1 from public.projects p where p.id = project_funding.project_id
            and (public.choir_can(p.choir_id, 'manage_projects')
                 or public.choir_can(p.choir_id, 'manage_payments')))
  );
drop policy if exists "Void funding" on public.project_funding;
create policy "Void funding" on public.project_funding
  for update using (
    exists (select 1 from public.projects p where p.id = project_funding.project_id
            and (public.choir_can(p.choir_id, 'manage_projects')
                 or public.choir_can(p.choir_id, 'manage_payments')))
  );

drop policy if exists "Treasurer records expenses" on public.project_expenses;
create policy "Treasurer records expenses" on public.project_expenses
  for insert with check (
    exists (select 1 from public.projects p where p.id = project_expenses.project_id
            and public.choir_can(p.choir_id, 'manage_payments'))
  );
drop policy if exists "Treasurer voids expenses" on public.project_expenses;
create policy "Treasurer voids expenses" on public.project_expenses
  for update using (
    exists (select 1 from public.projects p where p.id = project_expenses.project_id
            and public.choir_can(p.choir_id, 'manage_payments'))
  );
drop policy if exists "Treasurer reads expenses" on public.project_expenses;
create policy "Treasurer reads expenses" on public.project_expenses
  for select using (
    exists (select 1 from public.projects p where p.id = project_expenses.project_id
            and public.choir_can(p.choir_id, 'manage_payments'))
  );

-- --------------------------------------------------------------- updates
create table if not exists public.project_updates (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  title text not null,
  body text not null default '',
  progress_summary text,
  challenges text,
  next_steps text,
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);
create index if not exists project_updates_project_idx
  on public.project_updates (project_id, created_at desc);
alter table public.project_updates enable row level security;

drop policy if exists "Read project updates" on public.project_updates;
create policy "Read project updates" on public.project_updates
  for select using (
    exists (select 1 from public.projects p where p.id = project_updates.project_id
            and (public.choir_can(p.choir_id, 'manage_projects')
                 or public.choir_can(p.choir_id, 'oversee_projects')
                 or (p.is_public and p.status in ('approved', 'planned', 'active', 'on_hold', 'completed')
                     and public.is_choir_member(p.choir_id))))
  );
drop policy if exists "Coordinators post updates" on public.project_updates;
create policy "Coordinators post updates" on public.project_updates
  for insert with check (
    created_by = auth.uid() and exists (
      select 1 from public.projects p where p.id = project_updates.project_id
        and (public.choir_can(p.choir_id, 'manage_projects') or p.responsible_id = auth.uid()))
  );
-- No update or delete policy: an update stays as it was posted.

-- --------------------------------------------------------------- history
create table if not exists public.project_audit (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null,
  choir_id uuid not null,
  changed_by uuid,
  changed_at timestamptz not null default now(),
  field text not null,
  old_value text,
  new_value text,
  note text
);
create index if not exists project_audit_project_idx
  on public.project_audit (project_id, changed_at desc);
alter table public.project_audit enable row level security;
drop policy if exists "Leaders read project history" on public.project_audit;
create policy "Leaders read project history" on public.project_audit
  for select using (
    public.choir_can(choir_id, 'manage_projects')
    or public.choir_can(choir_id, 'oversee_projects')
  );

create or replace function public.project_log(
  p_project uuid, p_choir uuid, p_field text, p_old text, p_new text, p_note text default null
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.project_audit (project_id, choir_id, changed_by, field, old_value, new_value, note)
  values (p_project, p_choir, auth.uid(), p_field, p_old, p_new, p_note);
$$;
revoke all on function public.project_log(uuid, uuid, text, text, text, text) from public, anon, authenticated;

create or replace function public.audit_project_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  f text; o text; n text;
begin
  if tg_op = 'INSERT' then
    perform public.project_log(new.id, new.choir_id, 'created', null, new.code, new.title);
    return new;
  end if;
  foreach f in array array['status','title','budget','currency','responsible_id',
      'starts_on','ends_on','fundraising_target','priority','decision_note',
      'cancelled_reason','is_public'] loop
    execute format('select ($1).%I::text, ($2).%I::text', f, f) into o, n using old, new;
    if o is distinct from n then
      perform public.project_log(new.id, new.choir_id, f, o, n,
        case when f = 'status' then coalesce(new.decision_note, new.cancelled_reason) end);
    end if;
  end loop;
  return new;
end;
$$;
drop trigger if exists projects_audit on public.projects;
create trigger projects_audit after insert or update on public.projects
  for each row execute function public.audit_project_change();

create or replace function public.audit_project_child()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  cid uuid;
  pid uuid := new.project_id;
begin
  select choir_id into cid from public.projects where id = pid;
  if cid is null then return new; end if;
  if tg_table_name = 'project_funding' then
    if tg_op = 'INSERT' then
      perform public.project_log(pid, cid, 'funding_received', null,
        new.amount::text || ' ' || new.currency, coalesce(nullif(new.source, ''), new.contributor));
    elsif new.voided_at is not null and old.voided_at is null then
      perform public.project_log(pid, cid, 'funding_voided', old.amount::text || ' ' || old.currency, null, new.void_reason);
    end if;
  elsif tg_table_name = 'project_expenses' then
    if tg_op = 'INSERT' then
      perform public.project_log(pid, cid, 'expense_recorded', null,
        new.amount::text, new.description);
    elsif new.voided_at is not null and old.voided_at is null then
      perform public.project_log(pid, cid, 'expense_voided', old.amount::text, null, new.void_reason);
    end if;
  elsif tg_table_name = 'project_tasks' then
    if tg_op = 'INSERT' then
      perform public.project_log(pid, cid, 'task_added', null, new.title, null);
    elsif new.status is distinct from old.status then
      perform public.project_log(pid, cid, 'task_status', old.status, new.status, new.title);
    end if;
  elsif tg_table_name = 'project_milestones' then
    if tg_op = 'INSERT' then
      perform public.project_log(pid, cid, 'milestone_added', null, new.title, null);
    elsif new.achieved is distinct from old.achieved then
      perform public.project_log(pid, cid, 'milestone_achieved', old.achieved::text, new.achieved::text, new.title);
    end if;
  elsif tg_table_name = 'project_updates' then
    perform public.project_log(pid, cid, 'update_posted', null, new.title, null);
  end if;
  return new;
end;
$$;
drop trigger if exists project_funding_audit on public.project_funding;
create trigger project_funding_audit after insert or update on public.project_funding
  for each row execute function public.audit_project_child();
drop trigger if exists project_expenses_audit on public.project_expenses;
create trigger project_expenses_audit after insert or update on public.project_expenses
  for each row execute function public.audit_project_child();
drop trigger if exists project_tasks_audit on public.project_tasks;
create trigger project_tasks_audit after insert or update on public.project_tasks
  for each row execute function public.audit_project_child();
drop trigger if exists project_milestones_audit on public.project_milestones;
create trigger project_milestones_audit after insert or update on public.project_milestones
  for each row execute function public.audit_project_child();
drop trigger if exists project_updates_audit on public.project_updates;
create trigger project_updates_audit after insert on public.project_updates
  for each row execute function public.audit_project_child();

-- ---------------------------------------------------------- notifications
create or replace function public.project_approvers(p_choir uuid)
returns uuid[]
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(array_agg(u), '{}'::uuid[])
  from unnest(public.choir_audience(p_choir)) as u
  where public.choir_can_for(u, p_choir, 'oversee_projects');
$$;
revoke all on function public.project_approvers(uuid) from public, anon, authenticated;

create or replace function public.notify_project_task()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  p record;
begin
  if new.assignee_id is null
     or (tg_op = 'UPDATE' and new.assignee_id is not distinct from old.assignee_id)
     or new.assignee_id = auth.uid() then
    return new;
  end if;
  select choir_id, title into p from public.projects where id = new.project_id;
  perform public.notify_users(array[new.assignee_id], p.choir_id, 'project_task',
    'Task assigned', new.title || ' - ' || p.title, new.project_id);
  return new;
end;
$$;
drop trigger if exists project_tasks_notify on public.project_tasks;
create trigger project_tasks_notify after insert or update on public.project_tasks
  for each row execute function public.notify_project_task();

-- ------------------------------------------------------ the workflow steps
create or replace function public.project_step_start(p_project uuid)
returns public.projects
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.projects;
begin
  if auth.uid() is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  select * into p from public.projects where id = p_project for update;
  if not found then
    raise exception 'Project not found' using errcode = 'P0002';
  end if;
  perform set_config('app.project_flow', 'on', true);
  return p;
end;
$$;
revoke all on function public.project_step_start(uuid) from public, anon, authenticated;

create or replace function public.submit_project(p_project uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.projects := public.project_step_start(p_project);
begin
  if not (public.choir_can(p.choir_id, 'manage_projects') or p.created_by = auth.uid()) then
    raise exception 'You may not submit this project' using errcode = '42501';
  end if;
  if p.status not in ('draft', 'rejected') then
    raise exception 'Only a draft or a rejected project can be submitted' using errcode = 'P0001';
  end if;
  if btrim(p.title) = '' or nullif(btrim(p.objective), '') is null then
    raise exception 'A project needs a title and an objective before it is submitted' using errcode = '22023';
  end if;
  update public.projects
  set status = 'submitted', submitted_at = now(), submitted_by = auth.uid(),
      reviewed_by = null, reviewed_at = null, decision_note = null
  where id = p_project;
  perform public.notify_users(array_remove(public.project_approvers(p.choir_id), auth.uid()),
    p.choir_id, 'project_submitted', 'Project proposal', p.title, p.id);
end;
$$;

create or replace function public.review_project(p_project uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.projects := public.project_step_start(p_project);
begin
  if not public.choir_can(p.choir_id, 'oversee_projects') then
    raise exception 'Only an approver may review proposals' using errcode = '42501';
  end if;
  if p.status <> 'submitted' then
    raise exception 'Only a submitted proposal can be taken for review' using errcode = 'P0001';
  end if;
  if p.created_by = auth.uid() or p.submitted_by = auth.uid() then
    raise exception 'You cannot review your own proposal' using errcode = '42501';
  end if;
  update public.projects set status = 'under_review', reviewed_by = auth.uid() where id = p_project;
end;
$$;

create or replace function public.decide_project(
  p_project uuid, p_approve boolean, p_note text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.projects := public.project_step_start(p_project);
  note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if not public.choir_can(p.choir_id, 'oversee_projects') then
    raise exception 'Only an approver may decide on proposals' using errcode = '42501';
  end if;
  if p.status not in ('submitted', 'under_review') then
    raise exception 'This proposal is not waiting for a decision' using errcode = 'P0001';
  end if;
  if (p.created_by = auth.uid() or p.submitted_by = auth.uid())
     and not public.is_users_table_admin() then
    raise exception 'You cannot decide on your own proposal' using errcode = '42501';
  end if;
  if not p_approve and note is null then
    raise exception 'A reason is needed to reject a proposal' using errcode = '22023';
  end if;
  update public.projects
  set status = case when p_approve then 'approved' else 'rejected' end,
      reviewed_by = auth.uid(), reviewed_at = now(), decision_note = left(note, 500)
  where id = p_project;
  perform public.notify_users(
    array_remove(array[p.created_by, p.submitted_by, p.responsible_id], auth.uid()),
    p.choir_id, 'project_decided',
    case when p_approve then 'Project approved' else 'Project rejected' end,
    p.title, p.id);
end;
$$;

create or replace function public.start_project(p_project uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.projects := public.project_step_start(p_project);
begin
  if not (public.choir_can(p.choir_id, 'manage_projects') or p.responsible_id = auth.uid()) then
    raise exception 'You may not start this project' using errcode = '42501';
  end if;
  if p.status not in ('approved', 'planned') then
    raise exception 'Only an approved project can be started' using errcode = 'P0001';
  end if;
  update public.projects set status = 'active' where id = p_project;
end;
$$;

create or replace function public.hold_project(p_project uuid, p_hold boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.projects := public.project_step_start(p_project);
begin
  if not (public.choir_can(p.choir_id, 'manage_projects') or p.responsible_id = auth.uid()) then
    raise exception 'You may not change this project' using errcode = '42501';
  end if;
  if p_hold and p.status <> 'active' then
    raise exception 'Only an active project can be paused' using errcode = 'P0001';
  end if;
  if not p_hold and p.status <> 'on_hold' then
    raise exception 'Only a paused project can be resumed' using errcode = 'P0001';
  end if;
  update public.projects set status = case when p_hold then 'on_hold' else 'active' end
  where id = p_project;
end;
$$;

create or replace function public.cancel_project(p_project uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.projects := public.project_step_start(p_project);
  why text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if not public.choir_can(p.choir_id, 'manage_projects') then
    raise exception 'You may not cancel this project' using errcode = '42501';
  end if;
  if p.status in ('completed', 'cancelled') then
    raise exception 'This project is already closed' using errcode = 'P0001';
  end if;
  if why is null then
    raise exception 'A reason is needed to cancel a project' using errcode = '22023';
  end if;
  update public.projects set status = 'cancelled', cancelled_reason = left(why, 500)
  where id = p_project;
end;
$$;

create or replace function public.close_project(p_project uuid, p_report text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  p public.projects := public.project_step_start(p_project);
  report text := nullif(btrim(coalesce(p_report, '')), '');
  open_tasks int;
  open_milestones int;
begin
  if not (public.choir_can(p.choir_id, 'manage_projects') or p.responsible_id = auth.uid()) then
    raise exception 'You may not close this project' using errcode = '42501';
  end if;
  if p.status not in ('active', 'on_hold') then
    raise exception 'Only an active or paused project can be completed' using errcode = 'P0001';
  end if;
  select count(*) into open_tasks from public.project_tasks
    where project_id = p_project and status not in ('completed', 'cancelled');
  select count(*) into open_milestones from public.project_milestones
    where project_id = p_project and not achieved;
  if open_tasks > 0 or open_milestones > 0 then
    raise exception 'Not finished: % task(s) and % milestone(s) are still open', open_tasks, open_milestones
      using errcode = 'P0001';
  end if;
  if report is null then
    raise exception 'A final report is needed to complete a project' using errcode = '22023';
  end if;
  update public.projects
  set status = 'completed', final_report = report, completed_at = now(), manual_progress = 0
  where id = p_project;
  perform public.notify_users(
    array_remove(case when p.is_public then public.choir_audience(p.choir_id)
                      else public.project_approvers(p.choir_id) end, auth.uid()),
    p.choir_id, 'project_completed', 'Project completed', p.title, p.id);
end;
$$;

-- ------------------------------------------------------------ the list
create or replace function public.projects_enriched(p_choir uuid)
returns table (
  id uuid, choir_id uuid, code text, title text, objective text,
  expected_results text, area text, priority text, location text,
  responsible_id uuid, coordinator text, budget numeric, currency text,
  fundraising_target numeric, starts_on date, ends_on date, status text,
  manual_progress integer, is_public boolean, final_report text,
  created_by uuid, created_at timestamptz, submitted_at timestamptz,
  decision_note text, reviewed_at timestamptz, completed_at timestamptz,
  cancelled_reason text, tasks_total int, tasks_done int, overdue_tasks int,
  milestones_total int, milestones_done int, progress int,
  received numeric, spent numeric, attention boolean, leader boolean
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  lead boolean;
begin
  if auth.uid() is null or not public.is_choir_member(p_choir) then
    raise exception 'Not allowed to see this choir''s projects' using errcode = '42501';
  end if;
  lead := public.choir_can(p_choir, 'manage_projects') or public.choir_can(p_choir, 'oversee_projects');
  return query
  select x.*,
         (x.status not in ('completed', 'cancelled', 'rejected', 'draft') and (
            (x.ends_on is not null and x.ends_on < current_date)
            or x.overdue_tasks > 0
            or (x.budget is not null and x.spent is not null and x.spent > x.budget)
            or x.status in ('submitted', 'under_review')
         )) as attention,
         lead
  from (
    select p.id, p.choir_id, p.code, p.title, p.objective, p.expected_results,
           p.area, p.priority, p.location, p.responsible_id,
           u.full_name as coordinator,
           case when lead then p.budget end as budget, p.currency,
           case when lead then p.fundraising_target end as fundraising_target,
           p.starts_on, p.ends_on, p.status, p.manual_progress, p.is_public,
           case when lead then p.final_report end as final_report,
           p.created_by, p.created_at, p.submitted_at,
           case when lead then p.decision_note end as decision_note,
           p.reviewed_at, p.completed_at,
           case when lead then p.cancelled_reason end as cancelled_reason,
           t.total::int as tasks_total, t.done::int as tasks_done,
           t.overdue::int as overdue_tasks,
           m.total::int as milestones_total, m.done::int as milestones_done,
           (case
              when p.status = 'completed' then 100
              when t.total + m.total > 0 then round((t.done + m.done)::numeric * 100 / (t.total + m.total))
              else least(p.manual_progress, 99)
            end)::int as progress,
           case when lead then (select coalesce(sum(f.amount), 0) from public.project_funding f
                                where f.project_id = p.id and f.voided_at is null) end as received,
           case when lead then (select coalesce(sum(e.amount), 0) from public.project_expenses e
                                where e.project_id = p.id and e.voided_at is null) end as spent
    from public.projects p
    left join public.users u on u.id = p.responsible_id
    cross join lateral (
      select count(*) filter (where k.status <> 'cancelled') as total,
             count(*) filter (where k.status = 'completed') as done,
             count(*) filter (where k.status not in ('completed', 'cancelled')
                              and k.due_on is not null and k.due_on < current_date) as overdue
      from public.project_tasks k where k.project_id = p.id) t
    cross join lateral (
      select count(*) as total, count(*) filter (where s.achieved) as done
      from public.project_milestones s where s.project_id = p.id) m
    where p.choir_id = p_choir
      and (lead or (p.is_public and p.status in ('approved', 'planned', 'active', 'on_hold', 'completed')))
  ) x;
end;
$$;
revoke all on function public.projects_enriched(uuid) from public, anon, authenticated;

create or replace function public.projects_summary(p_choir uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  lead boolean;
  counts jsonb;
  money jsonb := '[]'::jsonb;
begin
  perform 1 from public.projects_enriched(p_choir) limit 1;
  lead := public.choir_can(p_choir, 'manage_projects') or public.choir_can(p_choir, 'oversee_projects');
  select jsonb_build_object(
    'total', count(*),
    'proposed', count(*) filter (where status in ('draft', 'submitted', 'under_review')),
    'approved', count(*) filter (where status in ('approved', 'planned')),
    'active', count(*) filter (where status = 'active'),
    'on_hold', count(*) filter (where status = 'on_hold'),
    'completed', count(*) filter (where status = 'completed'),
    'cancelled', count(*) filter (where status = 'cancelled'),
    'rejected', count(*) filter (where status = 'rejected'),
    'attention', count(*) filter (where attention)
  ) into counts
  from public.projects_enriched(p_choir);
  if lead then
    select coalesce(jsonb_agg(to_jsonb(c) order by c.currency), '[]'::jsonb) into money
    from (
      select currency,
             coalesce(sum(budget) filter (where status in ('approved', 'planned', 'active', 'on_hold', 'completed')), 0) as budget,
             coalesce(sum(received), 0) as received,
             coalesce(sum(spent), 0) as spent
      from public.projects_enriched(p_choir)
      where status not in ('draft', 'rejected', 'cancelled') or received > 0 or spent > 0
      group by currency
    ) c;
  end if;
  return counts || jsonb_build_object('money', case when lead then money end);
end;
$$;

create or replace function public.projects_page(
  p_choir uuid,
  p_status text default null,
  p_area text default null,
  p_coordinator uuid default null,
  p_currency text default null,
  p_from date default null,
  p_to date default null,
  p_query text default null,
  p_attention boolean default false,
  p_sort text default 'created',
  p_desc boolean default true,
  p_limit int default 20,
  p_offset int default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  q text;
  result jsonb;
begin
  q := case when nullif(btrim(coalesce(p_query, '')), '') is null then null
       else '%' || replace(replace(replace(btrim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  p_limit := least(greatest(coalesce(p_limit, 20), 1), 200);
  p_offset := greatest(coalesce(p_offset, 0), 0);
  with f as (
    select * from public.projects_enriched(p_choir) e
    where (p_status is null or e.status = p_status
           or (p_status = 'approved' and e.status = 'planned')
           or (p_status = 'proposed' and e.status in ('draft', 'submitted', 'under_review')))
      and (p_area is null or e.area = p_area)
      and (p_coordinator is null or e.responsible_id = p_coordinator)
      and (p_currency is null or e.currency = p_currency)
      and (p_from is null or e.starts_on >= p_from)
      and (p_to is null or e.starts_on <= p_to)
      and (not coalesce(p_attention, false) or e.attention)
      and (q is null or e.title ilike q or e.code ilike q or e.objective ilike q
           or e.expected_results ilike q or e.coordinator ilike q)
  )
  select jsonb_build_object(
    'total', (select count(*) from f),
    'rows', coalesce((
      select jsonb_agg(to_jsonb(x) - 'ord' order by x.ord)
      from (
        select f.*, row_number() over (
          order by
            case when p_sort = 'name' and not p_desc then lower(f.title) end asc,
            case when p_sort = 'name' and p_desc then lower(f.title) end desc,
            case when p_sort = 'created' and not p_desc then f.created_at end asc,
            case when p_sort = 'created' and p_desc then f.created_at end desc,
            case when p_sort = 'start' and not p_desc then f.starts_on end asc nulls last,
            case when p_sort = 'start' and p_desc then f.starts_on end desc nulls last,
            case when p_sort = 'end' and not p_desc then f.ends_on end asc nulls last,
            case when p_sort = 'end' and p_desc then f.ends_on end desc nulls last,
            case when p_sort = 'status' and not p_desc then f.status end asc,
            case when p_sort = 'status' and p_desc then f.status end desc,
            case when p_sort = 'progress' and not p_desc then f.progress end asc,
            case when p_sort = 'progress' and p_desc then f.progress end desc,
            f.created_at desc, f.id
        ) as ord
        from f
        order by ord
        limit p_limit offset p_offset
      ) x
    ), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

revoke all on function public.submit_project(uuid) from public;
revoke all on function public.review_project(uuid) from public;
revoke all on function public.decide_project(uuid, boolean, text) from public;
revoke all on function public.start_project(uuid) from public;
revoke all on function public.hold_project(uuid, boolean) from public;
revoke all on function public.cancel_project(uuid, text) from public;
revoke all on function public.close_project(uuid, text) from public;
revoke all on function public.projects_summary(uuid) from public;
revoke all on function public.projects_page(uuid, text, text, uuid, text, date, date, text, boolean, text, boolean, int, int) from public;
grant execute on function public.submit_project(uuid) to authenticated;
grant execute on function public.review_project(uuid) to authenticated;
grant execute on function public.decide_project(uuid, boolean, text) to authenticated;
grant execute on function public.start_project(uuid) to authenticated;
grant execute on function public.hold_project(uuid, boolean) to authenticated;
grant execute on function public.cancel_project(uuid, text) to authenticated;
grant execute on function public.close_project(uuid, text) to authenticated;
grant execute on function public.projects_summary(uuid) to authenticated;
grant execute on function public.projects_page(uuid, text, text, uuid, text, date, date, text, boolean, text, boolean, int, int) to authenticated;

notify pgrst, 'reload schema';

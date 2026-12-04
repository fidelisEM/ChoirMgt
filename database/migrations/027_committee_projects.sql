-- Phase 4: committee projects. A project has an objective, a responsible
-- person, a budget and a timeline; tasks give it progress; expenses give it
-- spending; members can see the public ones and volunteer; a final report
-- closes it.
--
-- choir_can (025) with two more permissions:
--   manage_projects   create and run projects (admin, chair, secretary,
--                     committee)
--   oversee_projects  see every project with its budget and spending, without
--                     changing it (board, treasurer)
create or replace function public.choir_can(p_choir uuid, p_permission text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
  m record;
  meta jsonb;
  pos text;
  roles text[];
  r text;
  perms text[] := '{}';
  chair text[] := array['chairperson','vice-chairperson','assistant chairperson',
                        'president','vice-president','assistant president'];
  secretary text[] := array['secretary','vice-secretary','assistant secretary',
                            'organizing secretary'];
  treasurer text[] := array['treasurer','assistant treasurer'];
  music text[] := array['music director','assistant music director','director',
                        'assistant director'];
begin
  if me is null then return false; end if;
  if public.is_users_table_admin() then return true; end if;
  if exists (
    select 1 from public.choirs c
    where c.id = p_choir and (c.admin_id = me or c.leader_id = me)
  ) then
    return true;
  end if;

  select cm.role, cm.metadata into m
  from public.choir_members cm
  where cm.choir_id = p_choir and cm.user_id = me
  limit 1;
  if not found then return false; end if;

  meta := coalesce(m.metadata::jsonb, '{}'::jsonb);
  pos := lower(trim(coalesce(meta->>'position', '')));
  roles := array[m.role];
  if jsonb_typeof(meta->'extra_roles') = 'array' then
    roles := roles || array(select jsonb_array_elements_text(meta->'extra_roles'));
  end if;

  foreach r in array roles loop
    if r = 'admin' then
      perms := perms || array['approve_join_requests','manage_members',
        'manage_payments','take_attendance','send_messages','view_reports',
        'assign_roles','manage_events','manage_rehearsals',
        'manage_committee_events','manage_projects','oversee_projects'];
    elsif r = 'leader' then
      if pos = any (chair) or pos = any (secretary) then
        perms := perms || array['approve_join_requests','manage_members',
          'take_attendance','send_messages','view_reports','manage_events',
          'manage_projects'];
      elsif pos = any (treasurer) then
        perms := perms || array['manage_payments','send_messages','view_reports',
          'oversee_projects'];
      elsif pos = any (music) then
        perms := perms || array['approve_join_requests','take_attendance',
          'send_messages','manage_rehearsals'];
      end if;
    elsif r = 'patron' then
      perms := perms || array['approve_join_requests','send_messages','view_reports'];
    elsif r = 'trainer' then
      perms := perms || array['take_attendance'];
    elsif r = 'committee' then
      perms := perms || array['send_messages','view_reports',
        'manage_committee_events','manage_projects'];
    elsif r = 'board' then
      perms := perms || array['view_reports','oversee_projects'];
    end if;
  end loop;

  return p_permission = any (perms);
end;
$$;



revoke all on function public.choir_can(uuid, text) from public;
grant execute on function public.choir_can(uuid, text) to authenticated;

create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  title text not null,
  objective text not null default '',
  expected_results text not null default '',
  area text not null default 'other'
    check (area in ('spiritual', 'musical', 'welfare', 'financial', 'mission',
                    'digital', 'social', 'other')),
  responsible_id uuid references public.users(id),
  budget numeric(14, 2) not null default 0 check (budget >= 0),
  currency text not null default 'TZS',
  starts_on date,
  ends_on date,
  status text not null default 'planned'
    check (status in ('planned', 'active', 'on_hold', 'completed', 'cancelled')),
  -- Used when the project has no tasks; otherwise progress follows the tasks.
  manual_progress integer not null default 0
    check (manual_progress between 0 and 100),
  -- Members can see it and volunteer. Budget and spending are never public.
  is_public boolean not null default true,
  final_report text,
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

create index if not exists projects_choir_idx on public.projects (choir_id, status);

create table if not exists public.project_tasks (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  title text not null,
  assignee_id uuid references public.users(id),
  due_on date,
  done boolean not null default false,
  done_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists project_tasks_project_idx on public.project_tasks (project_id);

create table if not exists public.project_expenses (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  description text not null,
  amount numeric(14, 2) not null check (amount > 0),
  spent_on date not null default current_date,
  recorded_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

create index if not exists project_expenses_project_idx on public.project_expenses (project_id);

create table if not exists public.project_volunteers (
  project_id uuid not null references public.projects(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (project_id, user_id)
);

alter table public.projects enable row level security;
alter table public.project_tasks enable row level security;
alter table public.project_expenses enable row level security;
alter table public.project_volunteers enable row level security;

-- Anyone who runs or oversees projects reads the full row, budget included.
drop policy if exists "Leaders read projects" on public.projects;
create policy "Leaders read projects" on public.projects
  for select using (
    public.choir_can(choir_id, 'manage_projects')
    or public.choir_can(choir_id, 'oversee_projects')
  );

drop policy if exists "Managers create projects" on public.projects;
create policy "Managers create projects" on public.projects
  for insert with check (
    created_by = auth.uid() and public.choir_can(choir_id, 'manage_projects')
  );

drop policy if exists "Managers change projects" on public.projects;
create policy "Managers change projects" on public.projects
  for update using (public.choir_can(choir_id, 'manage_projects'));

drop policy if exists "Managers delete projects" on public.projects;
create policy "Managers delete projects" on public.projects
  for delete using (public.choir_can(choir_id, 'manage_projects'));

-- Members read the public projects through this function, which leaves out
-- the budget, the spending and the final report.
create or replace function public.choir_projects_for_members(p_choir uuid)
returns table (
  id uuid, choir_id uuid, title text, objective text, expected_results text,
  area text, responsible_id uuid, starts_on date, ends_on date, status text,
  manual_progress integer
)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.choir_id, p.title, p.objective, p.expected_results, p.area,
         p.responsible_id, p.starts_on, p.ends_on, p.status, p.manual_progress
  from public.projects p
  where p.choir_id = p_choir
    and p.is_public
    and p.status <> 'cancelled'
    and public.is_choir_member(p.choir_id)
  order by p.starts_on nulls last, p.created_at;
$$;

revoke all on function public.choir_projects_for_members(uuid) from public;
grant execute on function public.choir_projects_for_members(uuid) to authenticated;

-- Tasks: leaders read and manage them; the person a task is given to can tick
-- it off.
drop policy if exists "Leaders read tasks" on public.project_tasks;
create policy "Leaders read tasks" on public.project_tasks
  for select using (
    assignee_id = auth.uid()
    or exists (
      select 1 from public.projects p
      where p.id = project_tasks.project_id
        and (public.choir_can(p.choir_id, 'manage_projects')
             or public.choir_can(p.choir_id, 'oversee_projects'))
    )
  );

drop policy if exists "Managers add tasks" on public.project_tasks;
create policy "Managers add tasks" on public.project_tasks
  for insert with check (
    exists (
      select 1 from public.projects p
      where p.id = project_tasks.project_id
        and public.choir_can(p.choir_id, 'manage_projects')
    )
  );

drop policy if exists "Managers and assignees update tasks" on public.project_tasks;
create policy "Managers and assignees update tasks" on public.project_tasks
  for update using (
    assignee_id = auth.uid()
    or exists (
      select 1 from public.projects p
      where p.id = project_tasks.project_id
        and public.choir_can(p.choir_id, 'manage_projects')
    )
  );

drop policy if exists "Managers delete tasks" on public.project_tasks;
create policy "Managers delete tasks" on public.project_tasks
  for delete using (
    exists (
      select 1 from public.projects p
      where p.id = project_tasks.project_id
        and public.choir_can(p.choir_id, 'manage_projects')
    )
  );

-- Spending: managers record it; overseers read it.
drop policy if exists "Leaders read expenses" on public.project_expenses;
create policy "Leaders read expenses" on public.project_expenses
  for select using (
    exists (
      select 1 from public.projects p
      where p.id = project_expenses.project_id
        and (public.choir_can(p.choir_id, 'manage_projects')
             or public.choir_can(p.choir_id, 'oversee_projects'))
    )
  );

drop policy if exists "Managers write expenses" on public.project_expenses;
create policy "Managers write expenses" on public.project_expenses
  for all
  using (
    exists (
      select 1 from public.projects p
      where p.id = project_expenses.project_id
        and public.choir_can(p.choir_id, 'manage_projects')
    )
  )
  with check (
    exists (
      select 1 from public.projects p
      where p.id = project_expenses.project_id
        and public.choir_can(p.choir_id, 'manage_projects')
    )
  );

-- Volunteers: a member sees and sets their own; managers see everyone's.
drop policy if exists "See volunteers" on public.project_volunteers;
create policy "See volunteers" on public.project_volunteers
  for select using (
    user_id = auth.uid()
    or exists (
      select 1 from public.projects p
      where p.id = project_volunteers.project_id
        and (public.choir_can(p.choir_id, 'manage_projects')
             or public.choir_can(p.choir_id, 'oversee_projects'))
    )
  );

drop policy if exists "Volunteer for a project" on public.project_volunteers;
create policy "Volunteer for a project" on public.project_volunteers
  for insert with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.projects p
      where p.id = project_volunteers.project_id
        and p.is_public and p.status in ('planned', 'active')
        and public.is_choir_member(p.choir_id)
    )
  );

drop policy if exists "Step back from a project" on public.project_volunteers;
create policy "Step back from a project" on public.project_volunteers
  for delete using (user_id = auth.uid());

notify pgrst, 'reload schema';

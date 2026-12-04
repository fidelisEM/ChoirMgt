-- 082: Governance: board members and office bearers with terms, committees,
-- meetings with invitees and attendance, resolutions with a fuller life,
-- private governance documents, appointment and election records, and a
-- history of every change.
-- Needs migrations 028 (board meetings and resolutions) and 037. Run it BEFORE
-- deploying the app that uses it. Nothing existing is changed or removed:
-- existing meetings and resolutions keep working and keep their data.
--
-- How it fits together (plain words):
--  * A person is always a row of choir_members. Board, office and committee
--    appointments point at that row; no personal details are copied.
--  * governance_appointments is ONE table for the three kinds of seat
--    (board, office bearer, committee), told apart by "body". Holding one
--    never creates another, and none of them grants any access to the app:
--    what a person may do still comes only from choir_can (their account
--    role). Being Board Chairperson here does not make anyone an admin.
--  * Positions are the choir's own list (choir admins configure them), with a
--    number of seats, so vacancies can be shown. standard_governance_positions
--    offers the usual set to start from; it does not assume every choir has
--    the same board.
--  * An appointment is never deleted. When it ends it gets a status (term
--    completed, resigned, removed) and an end date, so the history stays.
--  * Meetings (board_meetings) gain a type, a committee, an end time, a state
--    (scheduled, held, cancelled with a reason) and invitees with attendance.
--    Attendance uses the same four marks and the same rate as the Attendance
--    screen, but lives in its own small table because the choir attendance
--    sessions are for choir activities and visible to people who take
--    attendance, which would expose board attendance to them.
--  * Documents are stored in a private bucket; reading needs a signed link
--    and the database decides who may get one.
--  * governance_audit records who changed what and when.
--  * Who may do what: people with manage_governance read and write; choir
--    admins (assign_roles) configure positions; any choir member may read the
--    current office bearers (name, position, term) and documents marked for
--    members. Everything is scoped to the choir.

-- ------------------------------------------------------------ committees
create table if not exists public.governance_committees (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  name text not null,
  description text not null default '',
  responsibilities text not null default '',
  status text not null default 'active' check (status in ('active', 'dissolved')),
  dissolved_on date,
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);
create unique index if not exists governance_committees_name_idx
  on public.governance_committees (choir_id, lower(btrim(name)));

-- ------------------------------------------------------------- positions
create table if not exists public.governance_positions (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  body text not null check (body in ('board', 'office', 'committee')),
  key text not null,
  name text not null,
  name_sw text,
  -- How many people hold it at once; null means no limit.
  seats integer check (seats is null or seats > 0),
  sort integer not null default 100,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index if not exists governance_positions_key_idx
  on public.governance_positions (choir_id, body, key);

-- ------------------------------------------------------------- documents
create table if not exists public.governance_documents (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  title text not null,
  category text not null default 'other'
    check (category in ('constitution', 'appointment_letter', 'election_record',
                        'minutes', 'committee_report', 'policy', 'resolution',
                        'annual_report', 'other')),
  description text not null default '',
  file_path text not null,
  file_name text,
  mime_type text,
  version integer not null default 1,
  supersedes_id uuid references public.governance_documents(id),
  committee_id uuid references public.governance_committees(id),
  meeting_id uuid references public.board_meetings(id) on delete set null,
  -- governance: people who manage governance; members: every choir member.
  access text not null default 'governance' check (access in ('governance', 'members')),
  archived_at timestamptz,
  uploaded_by uuid references public.users(id),
  uploaded_at timestamptz not null default now()
);
create index if not exists governance_documents_choir_idx
  on public.governance_documents (choir_id, uploaded_at desc);
create unique index if not exists governance_documents_path_idx
  on public.governance_documents (file_path);

-- ------------------------------------------------- elections and nominations
create table if not exists public.governance_elections (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  kind text not null default 'election' check (kind in ('election', 'appointment')),
  title text not null,
  body text not null default 'board' check (body in ('board', 'office', 'committee')),
  committee_id uuid references public.governance_committees(id),
  held_on date not null,
  outcome text not null default '',
  notes text not null default '',
  document_id uuid references public.governance_documents(id),
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);
create index if not exists governance_elections_choir_idx
  on public.governance_elections (choir_id, held_on desc);

-- Nominations for an election or appointment record.
create table if not exists public.governance_nominations (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.governance_elections(id),
  member_id uuid not null references public.choir_members(id),
  position_id uuid not null references public.governance_positions(id),
  outcome text not null default 'nominated'
    check (outcome in ('nominated', 'elected', 'not_elected', 'withdrew')),
  votes integer check (votes is null or votes >= 0),
  created_at timestamptz not null default now()
);
create unique index if not exists governance_nominations_one_idx
  on public.governance_nominations (election_id, member_id, position_id);
alter table public.governance_nominations enable row level security;
drop policy if exists "Governance nominations" on public.governance_nominations;
create policy "Governance nominations" on public.governance_nominations
  for all
  using (exists (select 1 from public.governance_elections e
                 where e.id = governance_nominations.election_id
                   and public.choir_can(e.choir_id, 'manage_governance')))
  with check (exists (select 1 from public.governance_elections e
                      where e.id = governance_nominations.election_id
                        and public.choir_can(e.choir_id, 'manage_governance')));

-- ---------------------------------------------------------- appointments
create table if not exists public.governance_appointments (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  body text not null check (body in ('board', 'office', 'committee')),
  committee_id uuid references public.governance_committees(id),
  position_id uuid not null references public.governance_positions(id),
  member_id uuid not null references public.choir_members(id),
  election_id uuid references public.governance_elections(id),
  appointment_type text not null default 'appointment'
    check (appointment_type in ('election', 'appointment', 'co_option', 'acting')),
  appointed_on date not null,
  term_start date not null,
  term_end date,
  reference text,
  notes text,
  status text not null default 'active'
    check (status in ('active', 'term_completed', 'resigned', 'removed', 'suspended')),
  ended_on date,
  end_reason text,
  document_id uuid references public.governance_documents(id),
  created_by uuid references public.users(id),
  created_at timestamptz not null default now(),
  updated_by uuid references public.users(id),
  updated_at timestamptz not null default now(),
  constraint governance_appointments_committee_check
    check ((body = 'committee') = (committee_id is not null)),
  constraint governance_appointments_term_check
    check (term_end is null or term_end >= term_start),
  constraint governance_appointments_end_check
    check (status in ('active', 'suspended') or ended_on is not null)
);
create index if not exists governance_appointments_choir_idx
  on public.governance_appointments (choir_id, body, status);
create index if not exists governance_appointments_member_idx
  on public.governance_appointments (member_id);
-- The same person cannot hold the same seat twice at once.
create unique index if not exists governance_appointments_one_seat_idx
  on public.governance_appointments
  (member_id, position_id, coalesce(committee_id, '00000000-0000-0000-0000-000000000000'::uuid))
  where status in ('active', 'suspended');

-- ------------------------------------------------- meetings and resolutions
alter table public.board_meetings
  add column if not exists meeting_type text,
  add column if not exists committee_id uuid references public.governance_committees(id),
  add column if not exists ends_at timestamptz,
  add column if not exists state text,
  add column if not exists cancelled_reason text,
  add column if not exists cancelled_at timestamptz;
update public.board_meetings set meeting_type = case kind
    when 'board' then 'board' when 'committee' then 'committee' else 'special' end
  where meeting_type is null;
update public.board_meetings set state = case when held_at <= now() then 'held' else 'scheduled' end
  where state is null;
alter table public.board_meetings alter column meeting_type set default 'board';
alter table public.board_meetings alter column meeting_type set not null;
alter table public.board_meetings alter column state set default 'scheduled';
alter table public.board_meetings alter column state set not null;
alter table public.board_meetings drop constraint if exists board_meetings_type_check;
alter table public.board_meetings add constraint board_meetings_type_check
  check (meeting_type in ('board', 'executive', 'committee', 'agm', 'emergency', 'special', 'general'));
alter table public.board_meetings drop constraint if exists board_meetings_state_check;
alter table public.board_meetings add constraint board_meetings_state_check
  check (state in ('scheduled', 'held', 'cancelled'));

-- The older "kind" column follows the new type, so older code keeps working.
create or replace function public.board_meetings_sync()
returns trigger
language plpgsql
as $$
begin
  new.kind := case new.meeting_type
    when 'board' then 'board' when 'executive' then 'board'
    when 'committee' then 'committee' else 'general' end;
  -- A meeting added with a date already past was held, not "scheduled".
  if tg_op = 'INSERT' and new.state = 'scheduled' and new.held_at < now() then
    new.state := 'held';
  end if;
  if new.state = 'cancelled' and new.cancelled_at is null then
    new.cancelled_at := now();
  end if;
  return new;
end;
$$;
drop trigger if exists board_meetings_sync on public.board_meetings;
create trigger board_meetings_sync before insert or update on public.board_meetings
  for each row execute function public.board_meetings_sync();

alter table public.board_resolutions
  add column if not exists resolution_no text,
  add column if not exists committee_id uuid references public.governance_committees(id);
do $$
declare
  rule record;
begin
  for rule in
    select conname from pg_constraint
    where conrelid = 'public.board_resolutions'::regclass and contype = 'c'
      and pg_get_constraintdef(oid) ~ '\mstatus\M'
  loop
    execute format('alter table public.board_resolutions drop constraint %I', rule.conname);
  end loop;
end $$;
-- "implemented" stays valid for what was already recorded; it reads as
-- completed.
alter table public.board_resolutions add constraint board_resolutions_status_check
  check (status in ('proposed', 'under_review', 'approved', 'rejected', 'in_progress',
                    'completed', 'deferred', 'implemented'));
create unique index if not exists board_resolutions_no_idx
  on public.board_resolutions (choir_id, lower(btrim(resolution_no)))
  where resolution_no is not null and btrim(resolution_no) <> '';

create table if not exists public.governance_meeting_attendance (
  meeting_id uuid not null references public.board_meetings(id) on delete cascade,
  member_id uuid not null references public.choir_members(id),
  status text not null default 'invited'
    check (status in ('invited', 'present', 'late', 'absent', 'excused')),
  reason text,
  noted_by uuid references public.users(id),
  noted_at timestamptz not null default now(),
  primary key (meeting_id, member_id)
);

-- ----------------------------------------------------------------- audit
create table if not exists public.governance_audit (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null,
  entity text not null,
  entity_id uuid not null,
  action text not null,
  old_value text,
  new_value text,
  note text,
  changed_by uuid,
  changed_at timestamptz not null default now()
);
create index if not exists governance_audit_choir_idx
  on public.governance_audit (choir_id, changed_at desc);
create index if not exists governance_audit_entity_idx
  on public.governance_audit (entity, entity_id, changed_at desc);

create or replace function public.governance_log(
  p_choir uuid, p_entity text, p_id uuid, p_action text,
  p_old text default null, p_new text default null, p_note text default null
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.governance_audit
    (choir_id, entity, entity_id, action, old_value, new_value, note, changed_by)
  values (p_choir, p_entity, p_id, p_action, p_old, p_new, p_note, auth.uid());
$$;
revoke all on function public.governance_log(uuid, text, uuid, text, text, text, text) from public, anon, authenticated;

-- ------------------------------------------------------- appointment rules
create or replace function public.governance_appointments_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  pos record;
  mem record;
  taken integer;
begin
  if tg_op = 'DELETE' then
    raise exception 'Appointments are kept for the record. End the appointment instead of deleting it.'
      using errcode = 'P0001';
  end if;

  select * into pos from public.governance_positions where id = new.position_id;
  if not found or pos.choir_id <> new.choir_id or pos.body <> new.body then
    raise exception 'That position does not belong to this choir and body' using errcode = '22023';
  end if;
  select choir_id, status::text as status into mem from public.choir_members where id = new.member_id;
  if not found or mem.choir_id <> new.choir_id then
    raise exception 'That person is not a member of this choir' using errcode = '22023';
  end if;
  if new.committee_id is not null and not exists (
       select 1 from public.governance_committees c
       where c.id = new.committee_id and c.choir_id = new.choir_id) then
    raise exception 'That committee does not belong to this choir' using errcode = '22023';
  end if;

  if tg_op = 'INSERT' then
    if not pos.is_active then
      raise exception 'That position is switched off' using errcode = 'P0001';
    end if;
    if mem.status <> 'active' then
      raise exception 'Only an active member can be appointed' using errcode = 'P0001';
    end if;
    new.created_by := coalesce(new.created_by, auth.uid());
  else
    if new.choir_id <> old.choir_id or new.member_id <> old.member_id
       or new.position_id <> old.position_id or new.body <> old.body
       or new.committee_id is distinct from old.committee_id then
      raise exception 'Who holds which seat cannot be changed: end this appointment and make a new one'
        using errcode = 'P0001';
    end if;
    if old.status not in ('active', 'suspended') and new.status <> old.status then
      raise exception 'An ended appointment cannot be reopened' using errcode = 'P0001';
    end if;
  end if;

  if new.status in ('active', 'suspended') then
    new.ended_on := null;
    if pos.seats is not null then
      select count(*) into taken from public.governance_appointments a
      where a.position_id = new.position_id
        and coalesce(a.committee_id, '00000000-0000-0000-0000-000000000000'::uuid)
            = coalesce(new.committee_id, '00000000-0000-0000-0000-000000000000'::uuid)
        and a.status in ('active', 'suspended')
        and a.id <> new.id;
      if taken >= pos.seats then
        raise exception 'All % seat(s) of this position are filled', pos.seats using errcode = 'P0001';
      end if;
    end if;
  else
    new.ended_on := coalesce(new.ended_on, current_date);
  end if;
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end;
$$;
drop trigger if exists governance_appointments_guard on public.governance_appointments;
create trigger governance_appointments_guard
  before insert or update or delete on public.governance_appointments
  for each row execute function public.governance_appointments_guard();

-- Documents are kept: a new version supersedes, an old one is archived.
create or replace function public.governance_keep_rows()
returns trigger
language plpgsql
as $$
begin
  raise exception 'Governance records are kept. Archive or end the record instead of deleting it.'
    using errcode = 'P0001';
end;
$$;
drop trigger if exists governance_documents_keep on public.governance_documents;
create trigger governance_documents_keep before delete on public.governance_documents
  for each row execute function public.governance_keep_rows();
drop trigger if exists governance_elections_keep on public.governance_elections;
create trigger governance_elections_keep before delete on public.governance_elections
  for each row execute function public.governance_keep_rows();
drop trigger if exists governance_audit_keep on public.governance_audit;
create trigger governance_audit_keep before update or delete on public.governance_audit
  for each row execute function public.governance_keep_rows();

create or replace function public.governance_protect_meeting()
returns trigger
language plpgsql
as $$
begin
  if old.state in ('held', 'cancelled') or old.held_at < now() then
    raise exception 'A meeting that was held or cancelled is kept. Cancel an upcoming one instead.'
      using errcode = 'P0001';
  end if;
  return old;
end;
$$;
drop trigger if exists board_meetings_protect on public.board_meetings;
create trigger board_meetings_protect before delete on public.board_meetings
  for each row execute function public.governance_protect_meeting();

-- ------------------------------------------------------------ audit triggers
create or replace function public.audit_governance()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  f text; o text; n text;
begin
  if tg_table_name = 'governance_appointments' then
    if tg_op = 'INSERT' then
      perform public.governance_log(new.choir_id, 'appointment', new.id, 'appointed',
        null, new.status, new.body || ' · ' || coalesce(new.reference, ''));
    else
      foreach f in array array['status','term_start','term_end','appointment_type','end_reason'] loop
        execute format('select ($1).%I::text, ($2).%I::text', f, f) into o, n using old, new;
        if o is distinct from n then
          perform public.governance_log(new.choir_id, 'appointment', new.id, f, o, n, new.end_reason);
        end if;
      end loop;
    end if;
  elsif tg_table_name = 'governance_committees' then
    if tg_op = 'INSERT' then
      perform public.governance_log(new.choir_id, 'committee', new.id, 'created', null, new.name);
    else
      foreach f in array array['name','status','description'] loop
        execute format('select ($1).%I::text, ($2).%I::text', f, f) into o, n using old, new;
        if o is distinct from n then
          perform public.governance_log(new.choir_id, 'committee', new.id, f, o, n);
        end if;
      end loop;
    end if;
  elsif tg_table_name = 'board_resolutions' then
    if tg_op = 'INSERT' then
      perform public.governance_log(new.choir_id, 'resolution', new.id, 'created', null, new.status, new.title);
    else
      foreach f in array array['status','title','resolution_no','deadline','responsible_id','implementation_notes'] loop
        execute format('select ($1).%I::text, ($2).%I::text', f, f) into o, n using old, new;
        if o is distinct from n then
          perform public.governance_log(new.choir_id, 'resolution', new.id, f, o, n, new.title);
        end if;
      end loop;
    end if;
  elsif tg_table_name = 'board_meetings' then
    if tg_op = 'INSERT' then
      perform public.governance_log(new.choir_id, 'meeting', new.id, 'created', null, new.state, new.title);
    else
      foreach f in array array['state','held_at','venue','status','cancelled_reason','meeting_type'] loop
        execute format('select ($1).%I::text, ($2).%I::text', f, f) into o, n using old, new;
        if o is distinct from n then
          perform public.governance_log(new.choir_id, 'meeting', new.id, f, o, n, new.title);
        end if;
      end loop;
      if new.minutes is distinct from old.minutes then
        perform public.governance_log(new.choir_id, 'meeting', new.id, 'minutes', null, 'updated', new.title);
      end if;
    end if;
  elsif tg_table_name = 'governance_documents' then
    if tg_op = 'INSERT' then
      perform public.governance_log(new.choir_id, 'document', new.id, 'uploaded', null,
        'v' || new.version, new.title);
    elsif new.archived_at is distinct from old.archived_at then
      perform public.governance_log(new.choir_id, 'document', new.id, 'archived', null, null, new.title);
    end if;
  elsif tg_table_name = 'governance_elections' then
    perform public.governance_log(new.choir_id, 'election', new.id, 'recorded', null, new.kind, new.title);
  end if;
  return new;
end;
$$;
do $$
declare t text;
begin
  foreach t in array array['governance_appointments','governance_committees',
      'board_resolutions','board_meetings','governance_documents','governance_elections'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_audit', t);
    execute format('create trigger %I after insert or update on public.%I
                    for each row execute function public.audit_governance()', t || '_audit', t);
  end loop;
end $$;

-- ---------------------------------------------------- row level security
alter table public.governance_committees enable row level security;
alter table public.governance_positions enable row level security;
alter table public.governance_documents enable row level security;
alter table public.governance_elections enable row level security;
alter table public.governance_appointments enable row level security;
alter table public.governance_meeting_attendance enable row level security;
alter table public.governance_audit enable row level security;

-- Committees and positions are not secret: any choir member may read them.
-- Who sits on them is read through governance_appointments_page.
drop policy if exists "Members read committees" on public.governance_committees;
create policy "Members read committees" on public.governance_committees
  for select using (public.is_choir_member(choir_id));
drop policy if exists "Governance writes committees" on public.governance_committees;
create policy "Governance writes committees" on public.governance_committees
  for insert with check (public.choir_can(choir_id, 'manage_governance'));
drop policy if exists "Governance changes committees" on public.governance_committees;
create policy "Governance changes committees" on public.governance_committees
  for update using (public.choir_can(choir_id, 'manage_governance'));

drop policy if exists "Members read positions" on public.governance_positions;
create policy "Members read positions" on public.governance_positions
  for select using (public.is_choir_member(choir_id));
drop policy if exists "Admins add positions" on public.governance_positions;
create policy "Admins add positions" on public.governance_positions
  for insert with check (public.choir_can(choir_id, 'assign_roles'));
drop policy if exists "Admins change positions" on public.governance_positions;
create policy "Admins change positions" on public.governance_positions
  for update using (public.choir_can(choir_id, 'assign_roles'));

-- Appointments are read through the function below (so contact details follow
-- their own permission); managers may also write them directly.
drop policy if exists "Governance reads appointments" on public.governance_appointments;
create policy "Governance reads appointments" on public.governance_appointments
  for select using (public.choir_can(choir_id, 'manage_governance'));
drop policy if exists "Governance adds appointments" on public.governance_appointments;
create policy "Governance adds appointments" on public.governance_appointments
  for insert with check (public.choir_can(choir_id, 'manage_governance'));
drop policy if exists "Governance changes appointments" on public.governance_appointments;
create policy "Governance changes appointments" on public.governance_appointments
  for update using (public.choir_can(choir_id, 'manage_governance'));

drop policy if exists "Read governance documents" on public.governance_documents;
create policy "Read governance documents" on public.governance_documents
  for select using (
    public.choir_can(choir_id, 'manage_governance')
    or (access = 'members' and archived_at is null and public.is_choir_member(choir_id))
  );
drop policy if exists "Add governance documents" on public.governance_documents;
create policy "Add governance documents" on public.governance_documents
  for insert with check (
    uploaded_by = auth.uid() and public.choir_can(choir_id, 'manage_governance'));
drop policy if exists "Change governance documents" on public.governance_documents;
create policy "Change governance documents" on public.governance_documents
  for update using (public.choir_can(choir_id, 'manage_governance'));

drop policy if exists "Governance elections" on public.governance_elections;
create policy "Governance elections" on public.governance_elections
  for select using (public.choir_can(choir_id, 'manage_governance'));
drop policy if exists "Governance records elections" on public.governance_elections;
create policy "Governance records elections" on public.governance_elections
  for insert with check (public.choir_can(choir_id, 'manage_governance'));
drop policy if exists "Governance edits elections" on public.governance_elections;
create policy "Governance edits elections" on public.governance_elections
  for update using (public.choir_can(choir_id, 'manage_governance'));

drop policy if exists "Governance attendance" on public.governance_meeting_attendance;
create policy "Governance attendance" on public.governance_meeting_attendance
  for all
  using (exists (select 1 from public.board_meetings m
                 where m.id = governance_meeting_attendance.meeting_id
                   and public.choir_can(m.choir_id, 'manage_governance')))
  with check (exists (select 1 from public.board_meetings m
                      where m.id = governance_meeting_attendance.meeting_id
                        and public.choir_can(m.choir_id, 'manage_governance')));

drop policy if exists "Governance reads history" on public.governance_audit;
create policy "Governance reads history" on public.governance_audit
  for select using (public.choir_can(choir_id, 'manage_governance'));
-- No insert policy: only the triggers write the history.

-- ---------------------------------------------------------- private storage
do $$
begin
  insert into storage.buckets (id, name, public)
  values ('governance-docs', 'governance-docs', false)
  on conflict (id) do nothing;

  drop policy if exists "governance docs add" on storage.objects;
  create policy "governance docs add" on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'governance-docs'
      and public.choir_can(((storage.foldername(name))[1])::uuid, 'manage_governance')
    );

  drop policy if exists "governance docs read" on storage.objects;
  create policy "governance docs read" on storage.objects
    for select to authenticated
    using (
      bucket_id = 'governance-docs'
      and exists (
        select 1 from public.governance_documents d
        where d.file_path = name
          and (public.choir_can(d.choir_id, 'manage_governance')
               or (d.access = 'members' and d.archived_at is null
                   and public.is_choir_member(d.choir_id)))
      )
    );
exception when others then
  raise notice 'Could not set up the governance document storage: %', sqlerrm;
end $$;

-- --------------------------------------------------------------- functions
-- The usual positions, to start from. Only fills a body the choir has not
-- set up yet; the choir then edits its own list.
create or replace function public.seed_governance_positions(p_choir uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  made int := 0;
begin
  if not public.choir_can(p_choir, 'assign_roles') then
    raise exception 'Only a choir admin can set up positions' using errcode = '42501';
  end if;
  if not exists (select 1 from public.governance_positions where choir_id = p_choir and body = 'board') then
    insert into public.governance_positions (choir_id, body, key, name, name_sw, seats, sort) values
      (p_choir, 'board', 'chair', 'Board Chairperson', 'Mwenyekiti wa Bodi', 1, 10),
      (p_choir, 'board', 'vice_chair', 'Vice Chairperson', 'Makamu Mwenyekiti', 1, 20),
      (p_choir, 'board', 'secretary', 'Secretary', 'Katibu', 1, 30),
      (p_choir, 'board', 'asst_secretary', 'Assistant Secretary', 'Katibu Msaidizi', 1, 40),
      (p_choir, 'board', 'treasurer', 'Treasurer', 'Mweka Hazina', 1, 50),
      (p_choir, 'board', 'member', 'Board Member', 'Mjumbe wa Bodi', 3, 60);
    made := made + 6;
  end if;
  if not exists (select 1 from public.governance_positions where choir_id = p_choir and body = 'office') then
    insert into public.governance_positions (choir_id, body, key, name, name_sw, seats, sort) values
      (p_choir, 'office', 'patron', 'Choir Patron', 'Mlezi wa Kwaya', 1, 10),
      (p_choir, 'office', 'chair', 'Chairperson', 'Mwenyekiti', 1, 20),
      (p_choir, 'office', 'vice_chair', 'Vice Chairperson', 'Makamu Mwenyekiti', 1, 30),
      (p_choir, 'office', 'secretary', 'Secretary', 'Katibu', 1, 40),
      (p_choir, 'office', 'asst_secretary', 'Assistant Secretary', 'Katibu Msaidizi', 1, 50),
      (p_choir, 'office', 'treasurer', 'Treasurer', 'Mweka Hazina', 1, 60);
    made := made + 6;
  end if;
  if not exists (select 1 from public.governance_positions where choir_id = p_choir and body = 'committee') then
    insert into public.governance_positions (choir_id, body, key, name, name_sw, seats, sort) values
      (p_choir, 'committee', 'chair', 'Committee Chairperson', 'Mwenyekiti wa Kamati', 1, 10),
      (p_choir, 'committee', 'secretary', 'Committee Secretary', 'Katibu wa Kamati', 1, 20),
      (p_choir, 'committee', 'member', 'Committee Member', 'Mjumbe wa Kamati', null, 30);
    made := made + 3;
  end if;
  return made;
end;
$$;

-- Who holds what. Managers see everything (current, former, suspended) with
-- contact details if they also manage members. Any other choir member sees
-- only the current office bearers, with name, position and term.
create or replace function public.governance_appointments_page(
  p_choir uuid,
  p_body text default null,
  p_committee uuid default null,
  p_scope text default 'current',     -- current | former | all
  p_position uuid default null,
  p_member uuid default null,
  p_from date default null,
  p_to date default null,
  p_query text default null,
  p_limit int default 50,
  p_offset int default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  manager boolean;
  contact boolean;
  q text;
  result jsonb;
begin
  if auth.uid() is null or not public.is_choir_member(p_choir) then
    raise exception 'Not allowed to see this choir''s governance' using errcode = '42501';
  end if;
  manager := public.choir_can(p_choir, 'manage_governance');
  contact := manager and public.choir_can(p_choir, 'manage_members');
  if not manager then
    p_body := 'office';
    p_scope := 'current';
    p_committee := null;
  end if;
  q := case when nullif(btrim(coalesce(p_query, '')), '') is null then null
       else '%' || replace(replace(replace(btrim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  p_limit := least(greatest(coalesce(p_limit, 50), 1), 200);
  p_offset := greatest(coalesce(p_offset, 0), 0);

  with f as (
    select a.*, pos.name as position_name, pos.name_sw as position_name_sw,
           pos.sort as position_sort, pos.seats as position_seats,
           c.name as committee_name,
           u.full_name, u.profile_image_url as photo,
           coalesce(nullif(cm.member_id, ''), cm.registration_number) as member_number,
           case when contact then u.phone_number end as phone,
           case when contact then u.email end as email,
           (a.status = 'active' and a.term_end is not null and a.term_end < current_date) as expired
    from public.governance_appointments a
    join public.governance_positions pos on pos.id = a.position_id
    join public.choir_members cm on cm.id = a.member_id
    left join public.users u on u.id = cm.user_id
    left join public.governance_committees c on c.id = a.committee_id
    where a.choir_id = p_choir
      and (p_body is null or a.body = p_body)
      and (p_committee is null or a.committee_id = p_committee)
      and (p_position is null or a.position_id = p_position)
      and (p_member is null or a.member_id = p_member)
      and (case p_scope
             when 'current' then a.status in ('active', 'suspended')
             when 'former' then a.status not in ('active', 'suspended')
             else true end)
      and (p_from is null or coalesce(a.term_end, a.term_start) >= p_from)
      and (p_to is null or a.term_start <= p_to)
      and (q is null or u.full_name ilike q or a.reference ilike q or pos.name ilike q)
  )
  select jsonb_build_object(
    'total', (select count(*) from f),
    'manager', manager,
    'rows', coalesce((
      select jsonb_agg(to_jsonb(x) - 'ord' order by x.ord)
      from (
        select f.*, row_number() over (
          order by f.position_sort, f.full_name, f.term_start desc) as ord
        from f order by ord limit p_limit offset p_offset
      ) x
    ), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

-- The numbers for the overview.
create or replace function public.governance_overview(p_choir uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.choir_can(p_choir, 'manage_governance') then
    raise exception 'Not allowed to see this choir''s governance' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'board', (select count(*) from public.governance_appointments
              where choir_id = p_choir and body = 'board' and status = 'active'
                and (term_end is null or term_end >= current_date)),
    'office', (select count(*) from public.governance_appointments
               where choir_id = p_choir and body = 'office' and status = 'active'
                 and (term_end is null or term_end >= current_date)),
    'committees', (select count(*) from public.governance_committees
                   where choir_id = p_choir and status = 'active'),
    'meetings', (select count(*) from public.board_meetings
                 where choir_id = p_choir and state = 'scheduled' and held_at >= now()),
    'pending', (select count(*) from public.board_resolutions
                where choir_id = p_choir and status in ('proposed', 'under_review')),
    'active', (select count(*) from public.governance_appointments
               where choir_id = p_choir and status = 'active'
                 and (term_end is null or term_end >= current_date)),
    'expired', (select count(*) from public.governance_appointments
                where choir_id = p_choir and status = 'active'
                  and term_end is not null and term_end < current_date),
    'expiring', (select count(*) from public.governance_appointments
                 where choir_id = p_choir and status = 'active'
                   and term_end between current_date and current_date + 90),
    'next_meetings', coalesce((
      select jsonb_agg(to_jsonb(m)) from (
        select id, title, meeting_type, held_at, venue from public.board_meetings
        where choir_id = p_choir and state = 'scheduled' and held_at >= now()
        order by held_at limit 3) m), '[]'::jsonb),
    'recent_decisions', coalesce((
      select jsonb_agg(to_jsonb(r)) from (
        select id, title, resolution_no, status, decided_at from public.board_resolutions
        where choir_id = p_choir and status in ('approved', 'in_progress', 'completed', 'implemented')
        order by decided_at desc nulls last, created_at desc limit 3) r), '[]'::jsonb),
    'recent_activity', coalesce((
      select jsonb_agg(to_jsonb(g)) from (
        select a.entity, a.action, a.old_value, a.new_value, a.note, a.changed_at, u.full_name as by
        from public.governance_audit a left join public.users u on u.id = a.changed_by
        where a.choir_id = p_choir order by a.changed_at desc limit 8) g), '[]'::jsonb)
  );
end;
$$;

-- Ends an appointment and keeps it on record.
create or replace function public.end_governance_appointment(
  p_id uuid, p_status text, p_ended_on date default null, p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  a public.governance_appointments;
begin
  select * into a from public.governance_appointments where id = p_id for update;
  if not found then
    raise exception 'Appointment not found' using errcode = 'P0002';
  end if;
  if not public.choir_can(a.choir_id, 'manage_governance') then
    raise exception 'You may not change this appointment' using errcode = '42501';
  end if;
  if p_status not in ('term_completed', 'resigned', 'removed', 'suspended', 'active') then
    raise exception 'Unknown status' using errcode = '22023';
  end if;
  if p_status in ('removed', 'suspended', 'resigned')
     and nullif(btrim(coalesce(p_reason, '')), '') is null then
    raise exception 'A reason is needed' using errcode = '22023';
  end if;
  if a.status not in ('active', 'suspended') then
    raise exception 'This appointment has already ended' using errcode = 'P0001';
  end if;
  update public.governance_appointments
  set status = p_status,
      ended_on = case when p_status in ('active', 'suspended') then null
                      else coalesce(p_ended_on, current_date) end,
      end_reason = nullif(left(btrim(coalesce(p_reason, '')), 500), '')
  where id = p_id;
end;
$$;

-- Marks every active appointment whose term has ended as completed, on the
-- day its term ended.
create or replace function public.complete_expired_governance_terms(p_choir uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  n int;
begin
  if not public.choir_can(p_choir, 'manage_governance') then
    raise exception 'You may not change appointments' using errcode = '42501';
  end if;
  with done as (
    update public.governance_appointments
    set status = 'term_completed', ended_on = term_end
    where choir_id = p_choir and status = 'active'
      and term_end is not null and term_end < current_date
    returning 1)
  select count(*) into n from done;
  return n;
end;
$$;

create or replace function public.cancel_governance_meeting(p_meeting uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.board_meetings;
begin
  select * into m from public.board_meetings where id = p_meeting for update;
  if not found then
    raise exception 'Meeting not found' using errcode = 'P0002';
  end if;
  if not public.choir_can(m.choir_id, 'manage_governance') then
    raise exception 'You may not change this meeting' using errcode = '42501';
  end if;
  if m.state <> 'scheduled' then
    raise exception 'Only an upcoming meeting can be cancelled' using errcode = 'P0001';
  end if;
  if nullif(btrim(coalesce(p_reason, '')), '') is null then
    raise exception 'A reason is needed to cancel a meeting' using errcode = '22023';
  end if;
  update public.board_meetings
  set state = 'cancelled', cancelled_reason = left(btrim(p_reason), 500)
  where id = p_meeting;
end;
$$;

-- Invites the people the meeting is for: the board, the office bearers, the
-- committee, or (for general meetings) every active member. Marks are kept
-- for anyone already invited.
create or replace function public.invite_governance_meeting(p_meeting uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.board_meetings;
  n int;
begin
  select * into m from public.board_meetings where id = p_meeting;
  if not found then
    raise exception 'Meeting not found' using errcode = 'P0002';
  end if;
  if not public.choir_can(m.choir_id, 'manage_governance') then
    raise exception 'You may not change this meeting' using errcode = '42501';
  end if;
  with who as (
    select a.member_id from public.governance_appointments a
    where a.choir_id = m.choir_id and a.status in ('active', 'suspended')
      and ((m.meeting_type = 'board' and a.body = 'board')
        or (m.meeting_type = 'executive' and a.body = 'office')
        or (m.meeting_type = 'committee' and a.body = 'committee'
            and a.committee_id is not distinct from m.committee_id))
    union
    select cm.id from public.choir_members cm
    where cm.choir_id = m.choir_id and cm.status::text = 'active'
      and m.meeting_type in ('agm', 'general')
    union
    -- emergency and special meetings: the board and the office bearers
    select a.member_id from public.governance_appointments a
    where a.choir_id = m.choir_id and a.status in ('active', 'suspended')
      and a.body in ('board', 'office') and m.meeting_type in ('emergency', 'special')
  ), added as (
    insert into public.governance_meeting_attendance (meeting_id, member_id, noted_by)
    select p_meeting, member_id, auth.uid() from who
    on conflict (meeting_id, member_id) do nothing
    returning 1)
  select count(*) into n from added;
  return n;
end;
$$;

revoke all on function public.seed_governance_positions(uuid) from public;
revoke all on function public.governance_appointments_page(uuid, text, uuid, text, uuid, uuid, date, date, text, int, int) from public;
revoke all on function public.governance_overview(uuid) from public;
revoke all on function public.end_governance_appointment(uuid, text, date, text) from public;
revoke all on function public.complete_expired_governance_terms(uuid) from public;
revoke all on function public.cancel_governance_meeting(uuid, text) from public;
revoke all on function public.invite_governance_meeting(uuid) from public;
grant execute on function public.seed_governance_positions(uuid) to authenticated;
grant execute on function public.governance_appointments_page(uuid, text, uuid, text, uuid, uuid, date, date, text, int, int) to authenticated;
grant execute on function public.governance_overview(uuid) to authenticated;
grant execute on function public.end_governance_appointment(uuid, text, date, text) to authenticated;
grant execute on function public.complete_expired_governance_terms(uuid) to authenticated;
grant execute on function public.cancel_governance_meeting(uuid, text) to authenticated;
grant execute on function public.invite_governance_meeting(uuid) to authenticated;

notify pgrst, 'reload schema';

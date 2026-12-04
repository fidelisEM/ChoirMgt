-- Phase 5: board governance. Meetings with their minutes, resolutions that
-- the board votes on and follows up, annual objectives, and a risk register.
--
-- All of it is restricted. The people who see and write it are the board, the
-- choir admin, the Chairperson and the Secretary (and their assistants).
-- Ordinary members and the committee never see board minutes or resolutions.
--
-- choir_can (027) with two more permissions:
--   manage_governance  read and write the board's records
--   vote_resolutions   vote on a resolution (board members and the choir admin)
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
        'manage_committee_events','manage_projects','oversee_projects',
        'manage_governance','vote_resolutions'];
    elsif r = 'leader' then
      if pos = any (chair) or pos = any (secretary) then
        perms := perms || array['approve_join_requests','manage_members',
          'take_attendance','send_messages','view_reports','manage_events',
          'manage_projects','manage_governance'];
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
      perms := perms || array['view_reports','oversee_projects',
        'manage_governance','vote_resolutions'];
    end if;
  end loop;

  return p_permission = any (perms);
end;
$$;




revoke all on function public.choir_can(uuid, text) from public;
grant execute on function public.choir_can(uuid, text) to authenticated;

create table if not exists public.board_meetings (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  title text not null,
  kind text not null default 'board'
    check (kind in ('board', 'committee', 'general')),
  held_at timestamptz not null,
  venue text not null default '',
  agenda text not null default '',
  minutes text not null default '',
  -- Minutes are a draft until the board approves them.
  status text not null default 'draft' check (status in ('draft', 'approved')),
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.board_resolutions (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  meeting_id uuid references public.board_meetings(id) on delete set null,
  title text not null,
  description text not null default '',
  status text not null default 'proposed'
    check (status in ('proposed', 'approved', 'rejected', 'deferred', 'implemented')),
  responsible_id uuid references public.users(id),
  deadline date,
  implementation_notes text not null default '',
  decided_at timestamptz,
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.resolution_votes (
  resolution_id uuid not null references public.board_resolutions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  vote text not null check (vote in ('approve', 'reject', 'abstain')),
  voted_at timestamptz not null default now(),
  primary key (resolution_id, user_id)
);

create table if not exists public.board_objectives (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  year integer not null,
  title text not null,
  description text not null default '',
  progress integer not null default 0 check (progress between 0 and 100),
  status text not null default 'planned'
    check (status in ('planned', 'in_progress', 'achieved', 'dropped')),
  owner_id uuid references public.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.board_risks (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  title text not null,
  description text not null default '',
  likelihood integer not null default 2 check (likelihood between 1 and 3),
  impact integer not null default 2 check (impact between 1 and 3),
  status text not null default 'open'
    check (status in ('open', 'mitigating', 'closed')),
  owner_id uuid references public.users(id),
  mitigation text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists board_meetings_choir_idx on public.board_meetings (choir_id, held_at);
create index if not exists board_resolutions_choir_idx on public.board_resolutions (choir_id, status);
create index if not exists board_objectives_choir_idx on public.board_objectives (choir_id, year);
create index if not exists board_risks_choir_idx on public.board_risks (choir_id, status);

alter table public.board_meetings enable row level security;
alter table public.board_resolutions enable row level security;
alter table public.resolution_votes enable row level security;
alter table public.board_objectives enable row level security;
alter table public.board_risks enable row level security;

-- One rule for the board's records: whoever manages governance in the choir.
drop policy if exists "Governance meetings" on public.board_meetings;
create policy "Governance meetings" on public.board_meetings
  for all
  using (public.choir_can(choir_id, 'manage_governance'))
  with check (public.choir_can(choir_id, 'manage_governance'));

drop policy if exists "Governance resolutions" on public.board_resolutions;
create policy "Governance resolutions" on public.board_resolutions
  for all
  using (public.choir_can(choir_id, 'manage_governance'))
  with check (public.choir_can(choir_id, 'manage_governance'));

drop policy if exists "Governance objectives" on public.board_objectives;
create policy "Governance objectives" on public.board_objectives
  for all
  using (public.choir_can(choir_id, 'manage_governance'))
  with check (public.choir_can(choir_id, 'manage_governance'));

drop policy if exists "Governance risks" on public.board_risks;
create policy "Governance risks" on public.board_risks
  for all
  using (public.choir_can(choir_id, 'manage_governance'))
  with check (public.choir_can(choir_id, 'manage_governance'));

-- Votes: the board reads them all; a voter sets and changes only their own,
-- and only while the resolution is still proposed.
drop policy if exists "Read votes" on public.resolution_votes;
create policy "Read votes" on public.resolution_votes
  for select using (
    exists (
      select 1 from public.board_resolutions r
      where r.id = resolution_votes.resolution_id
        and public.choir_can(r.choir_id, 'manage_governance')
    )
  );

drop policy if exists "Cast a vote" on public.resolution_votes;
create policy "Cast a vote" on public.resolution_votes
  for insert with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.board_resolutions r
      where r.id = resolution_votes.resolution_id
        and r.status = 'proposed'
        and public.choir_can(r.choir_id, 'vote_resolutions')
    )
  );

drop policy if exists "Change your vote" on public.resolution_votes;
create policy "Change your vote" on public.resolution_votes
  for update using (
    user_id = auth.uid()
    and exists (
      select 1 from public.board_resolutions r
      where r.id = resolution_votes.resolution_id and r.status = 'proposed'
    )
  );

drop policy if exists "Withdraw your vote" on public.resolution_votes;
create policy "Withdraw your vote" on public.resolution_votes
  for delete using (
    user_id = auth.uid()
    and exists (
      select 1 from public.board_resolutions r
      where r.id = resolution_votes.resolution_id and r.status = 'proposed'
    )
  );

notify pgrst, 'reload schema';

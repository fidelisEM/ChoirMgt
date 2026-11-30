-- Phase 2: events, calendar, RSVP with capacity and a waiting list, and the
-- link from an event to an attendance session.
--
-- Registration (event_rsvps) and attendance (attendance_records) stay separate
-- records tied to the same event: changing an RSVP never changes attendance.

-- ---------------------------------------------------------------- roles
-- choir_can (022) with three more permissions:
--   manage_events           create/edit/cancel/delete any event
--   manage_rehearsals       the same, for rehearsals only
--   manage_committee_events create events and manage the ones you created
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
        'manage_committee_events'];
    elsif r = 'leader' then
      if pos = any (chair) or pos = any (secretary) then
        perms := perms || array['approve_join_requests','manage_members',
          'take_attendance','send_messages','view_reports','manage_events'];
      elsif pos = any (treasurer) then
        perms := perms || array['manage_payments','send_messages','view_reports'];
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
        'manage_committee_events'];
    elsif r = 'board' then
      perms := perms || array['view_reports'];
    end if;
  end loop;

  return p_permission = any (perms);
end;
$$;


revoke all on function public.choir_can(uuid, text) from public;
grant execute on function public.choir_can(uuid, text) to authenticated;

-- ----------------------------------------------------------- categories
-- Rows with a null choir_id are the defaults every choir sees; a choir admin
-- adds the choir's own.
create table if not exists public.event_categories (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid references public.choirs(id) on delete cascade,
  key text not null,
  name text not null,
  color text not null default '#6366F1',
  -- Rehearsals and Masses normally have no registration limit.
  registration_default boolean not null default false,
  created_at timestamptz not null default now()
);

create unique index if not exists event_categories_default_key
  on public.event_categories (key) where choir_id is null;

insert into public.event_categories (choir_id, key, name, color, registration_default)
select null, v.key, v.name, v.color, v.reg
from (values
  ('rehearsal',  'Rehearsal',             '#6366F1', false),
  ('mass',       'Mass / Church Service', '#0EA5E9', false),
  ('meeting',    'Meeting',               '#64748B', false),
  ('retreat',    'Retreat / Spiritual',   '#8B5CF6', true),
  ('trip',       'Trip / Pilgrimage',     '#F59E0B', true),
  ('concert',    'Concert / Performance', '#EC4899', false),
  ('social',     'Social / Fellowship',   '#10B981', true),
  ('training',   'Training / Workshop',   '#14B8A6', true),
  ('fundraising','Fundraising',           '#EF4444', false),
  ('other',      'Other',                 '#94A3B8', false)
) as v(key, name, color, reg)
where not exists (
  select 1 from public.event_categories c where c.choir_id is null and c.key = v.key
);

-- ---------------------------------------------------------------- events
create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  category_id uuid references public.event_categories(id) on delete set null,
  title text not null,
  description text not null default '',
  venue text not null default '',
  starts_at timestamptz not null,
  ends_at timestamptz,
  status text not null default 'published'
    check (status in ('draft', 'published', 'cancelled')),
  cancelled_reason text,
  registration_required boolean not null default false,
  registration_deadline timestamptz,
  -- Null means unlimited.
  capacity integer check (capacity is null or capacity > 0),
  -- Programs, documents and instructions: [{"title": "...", "url": "..."}]
  links jsonb not null default '[]'::jsonb,
  -- Events made together as a series share this id.
  series_id uuid,
  attendance_session_id uuid references public.attendance_sessions(id) on delete set null,
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

create index if not exists events_choir_start_idx on public.events (choir_id, starts_at);

create table if not exists public.event_rsvps (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  response text not null check (response in ('going', 'not_going', 'maybe')),
  -- Going but over the limit: on the waiting list until a place frees up.
  waitlisted boolean not null default false,
  responded_at timestamptz not null default now(),
  unique (event_id, user_id)
);

create index if not exists event_rsvps_event_idx on public.event_rsvps (event_id);

-- ------------------------------------------------------------- helpers
create or replace function public.is_choir_member(p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_users_table_admin()
    or exists (select 1 from public.choir_members m
               where m.choir_id = p_choir and m.user_id = auth.uid())
    or exists (select 1 from public.choirs c
               where c.id = p_choir and (c.admin_id = auth.uid() or c.leader_id = auth.uid()));
$$;

-- Who may create an event of this category in this choir.
create or replace function public.can_create_event(p_choir uuid, p_category uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.choir_can(p_choir, 'manage_events')
    or public.choir_can(p_choir, 'manage_committee_events')
    or (public.choir_can(p_choir, 'manage_rehearsals')
        and exists (select 1 from public.event_categories c
                    where c.id = p_category and c.key = 'rehearsal'));
$$;

-- Who may change, cancel, delete and see the responses to this event.
create or replace function public.can_organize_event(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.events e
    left join public.event_categories c on c.id = e.category_id
    where e.id = p_event
      and (
        public.choir_can(e.choir_id, 'manage_events')
        or (c.key = 'rehearsal' and public.choir_can(e.choir_id, 'manage_rehearsals'))
        or (e.created_by = auth.uid()
            and public.choir_can(e.choir_id, 'manage_committee_events'))
      )
  );
$$;

revoke all on function public.is_choir_member(uuid) from public;
revoke all on function public.can_create_event(uuid, uuid) from public;
revoke all on function public.can_organize_event(uuid) from public;
grant execute on function public.is_choir_member(uuid) to authenticated;
grant execute on function public.can_create_event(uuid, uuid) to authenticated;
grant execute on function public.can_organize_event(uuid) to authenticated;

-- ------------------------------------------------------- row level security
alter table public.event_categories enable row level security;
alter table public.events enable row level security;
alter table public.event_rsvps enable row level security;

drop policy if exists "See categories" on public.event_categories;
create policy "See categories" on public.event_categories
  for select using (choir_id is null or public.is_choir_member(choir_id));

drop policy if exists "Choir admin adds categories" on public.event_categories;
create policy "Choir admin adds categories" on public.event_categories
  for insert with check (choir_id is not null and public.choir_can(choir_id, 'assign_roles'));

drop policy if exists "Choir admin edits categories" on public.event_categories;
create policy "Choir admin edits categories" on public.event_categories
  for update using (choir_id is not null and public.choir_can(choir_id, 'assign_roles'));

drop policy if exists "Choir admin removes categories" on public.event_categories;
create policy "Choir admin removes categories" on public.event_categories
  for delete using (choir_id is not null and public.choir_can(choir_id, 'assign_roles'));

-- Members see published and cancelled events; drafts only organizers.
drop policy if exists "See events" on public.events;
create policy "See events" on public.events
  for select using (
    (status <> 'draft' and public.is_choir_member(choir_id))
    or public.can_organize_event(id)
    or created_by = auth.uid()
  );

drop policy if exists "Create events" on public.events;
create policy "Create events" on public.events
  for insert with check (
    created_by = auth.uid() and public.can_create_event(choir_id, category_id)
  );

drop policy if exists "Change events" on public.events;
create policy "Change events" on public.events
  for update using (public.can_organize_event(id));

drop policy if exists "Delete events" on public.events;
create policy "Delete events" on public.events
  for delete using (public.can_organize_event(id));

-- A member sees and sets their own response; organizers see everyone's and
-- may add people who did not respond.
drop policy if exists "See responses" on public.event_rsvps;
create policy "See responses" on public.event_rsvps
  for select using (user_id = auth.uid() or public.can_organize_event(event_id));

drop policy if exists "Respond to an event" on public.event_rsvps;
create policy "Respond to an event" on public.event_rsvps
  for insert with check (
    (user_id = auth.uid() and exists (
      select 1 from public.events e
      where e.id = event_rsvps.event_id and e.status = 'published'
        and public.is_choir_member(e.choir_id)))
    or public.can_organize_event(event_id)
  );

drop policy if exists "Change your response" on public.event_rsvps;
create policy "Change your response" on public.event_rsvps
  for update using (user_id = auth.uid() or public.can_organize_event(event_id));

drop policy if exists "Withdraw a response" on public.event_rsvps;
create policy "Withdraw a response" on public.event_rsvps
  for delete using (user_id = auth.uid() or public.can_organize_event(event_id));

-- ------------------------------------------------- registration rules
-- Going counts toward the limit; maybe does not reserve a place; not going
-- frees one. Over the limit, a going response lands on the waiting list.
create or replace function public.event_rsvp_before()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  ev record;
  confirmed integer;
begin
  select * into ev from public.events where id = new.event_id for update;
  if not found then raise exception 'Event not found'; end if;

  -- Moving someone off the waiting list is not a new registration, so the
  -- deadline and cancellation rules do not apply to it.
  if coalesce(current_setting('app.promoting_waitlist', true), '') <> '1' then
    if ev.status = 'cancelled' then
      raise exception 'This event was cancelled';
    end if;
    if ev.registration_deadline is not null
       and now() > ev.registration_deadline
       and not public.can_organize_event(new.event_id) then
      raise exception 'Registration for this event is closed';
    end if;
  end if;

  if tg_op = 'INSERT' or new.response is distinct from old.response then
    new.responded_at := now();
  else
    new.responded_at := old.responded_at;
  end if;

  if new.response = 'going' then
    select count(*) into confirmed
    from public.event_rsvps
    where event_id = new.event_id and response = 'going'
      and not waitlisted and user_id <> new.user_id;
    new.waitlisted := ev.capacity is not null and confirmed >= ev.capacity;
  else
    new.waitlisted := false;
  end if;
  return new;
end;
$$;

-- Move the longest-waiting people into any free places.
create or replace function public.promote_event_waitlist(p_event uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  cap integer;
  confirmed integer;
  next_id uuid;
begin
  perform set_config('app.promoting_waitlist', '1', true);
  select capacity into cap from public.events where id = p_event;
  if cap is null then
    update public.event_rsvps set waitlisted = false
    where event_id = p_event and waitlisted;
    perform set_config('app.promoting_waitlist', '', true);
    return;
  end if;
  loop
    select count(*) into confirmed from public.event_rsvps
    where event_id = p_event and response = 'going' and not waitlisted;
    exit when confirmed >= cap;
    select id into next_id from public.event_rsvps
    where event_id = p_event and response = 'going' and waitlisted
    order by responded_at limit 1;
    exit when next_id is null;
    update public.event_rsvps set waitlisted = false where id = next_id;
  end loop;
  perform set_config('app.promoting_waitlist', '', true);
end;
$$;

create or replace function public.event_rsvp_after()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if pg_trigger_depth() > 1 then return null; end if;
  perform public.promote_event_waitlist(coalesce(new.event_id, old.event_id));
  return null;
end;
$$;

create or replace function public.event_capacity_after()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.capacity is distinct from old.capacity then
    perform public.promote_event_waitlist(new.id);
  end if;
  return null;
end;
$$;

drop trigger if exists event_rsvp_before on public.event_rsvps;
create trigger event_rsvp_before
  before insert or update on public.event_rsvps
  for each row execute function public.event_rsvp_before();

drop trigger if exists event_rsvp_after on public.event_rsvps;
create trigger event_rsvp_after
  after update or delete on public.event_rsvps
  for each row execute function public.event_rsvp_after();

drop trigger if exists event_capacity_after on public.events;
create trigger event_capacity_after
  after update on public.events
  for each row execute function public.event_capacity_after();

-- Members cannot read each other's responses, but everyone needs to know how
-- many places are left. This returns only the totals.
create or replace function public.event_registration_counts(p_event uuid)
returns json
language sql
stable
security definer
set search_path = public
as $$
  select json_build_object(
    'going', count(*) filter (where r.response = 'going' and not r.waitlisted),
    'waitlisted', count(*) filter (where r.response = 'going' and r.waitlisted),
    'not_going', count(*) filter (where r.response = 'not_going'),
    'maybe', count(*) filter (where r.response = 'maybe')
  )
  from public.event_rsvps r
  where r.event_id = p_event
    and exists (
      select 1 from public.events e
      where e.id = p_event and public.is_choir_member(e.choir_id)
    );
$$;

revoke all on function public.event_registration_counts(uuid) from public;
grant execute on function public.event_registration_counts(uuid) to authenticated;

notify pgrst, 'reload schema';

-- 080: Events screen: counts and the list done in the database, a history of
-- changes, no deleting of past events, and a few optional organiser fields.
-- Needs migrations 025, 037 and 079. Run it BEFORE deploying the app that uses
-- it. Nothing existing is changed or removed.
--
-- 1. events.organizer / contact / address: optional text. Empty by default,
--    so existing events are untouched.
-- 2. event_audit: every change to an event's title, category, venue, address,
--    organiser, contact, times, status, cancellation reason, registration
--    rules or limit is written down by a trigger with who and when, so no
--    screen can forget. People who organise the event can read it; nobody
--    writes it directly.
-- 3. A past, cancelled or attendance-linked event, or one with responses,
--    cannot be deleted: cancel it instead, so history is kept. Drafts and
--    upcoming events nobody has answered can still be deleted by organisers.
-- 4. No second event with the same title at the same time in a choir
--    (cancelled ones excepted). Added only if no duplicates exist yet.
-- 5. A change of time or venue to a published, upcoming event is announced
--    through the existing in-app notifications (kind 'event_changed').
-- 6. start_event_attendance: makes and links the attendance session in one
--    locked step, so an event never gets two sessions.
-- 7. events_summary / events_page: the cards and the list, counted and paged
--    here. The phase is worked out from the clock on the server:
--      cancelled / draft: as stored
--      upcoming  : starts in the future
--      ongoing   : has started and has an end time that is not over
--      completed : otherwise (an event with no end time is over once it
--                  starts, the same as the app's existing rule)
--    Members get published and cancelled events of their own choirs; drafts
--    only go to people who organise them. Attendance counts are returned only
--    to people who take attendance or view reports.

alter table public.events
  add column if not exists organizer text,
  add column if not exists contact text,
  add column if not exists address text;

-- ----------------------------------------------------------------- history
create table if not exists public.event_audit (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null,
  choir_id uuid not null,
  changed_by uuid,
  changed_at timestamptz not null default now(),
  field text not null,
  old_value text,
  new_value text
);
create index if not exists event_audit_event_idx
  on public.event_audit (event_id, changed_at desc);

alter table public.event_audit enable row level security;
drop policy if exists "Organizers read event history" on public.event_audit;
create policy "Organizers read event history" on public.event_audit
  for select using (public.can_organize_event(event_id));

create or replace function public.audit_event_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  f text;
  o text;
  n text;
begin
  foreach f in array array['title','category_id','venue','address','organizer',
      'contact','starts_at','ends_at','status','cancelled_reason',
      'registration_required','registration_deadline','capacity'] loop
    execute format('select ($1).%I::text, ($2).%I::text', f, f)
      into o, n using old, new;
    if o is distinct from n then
      insert into public.event_audit (event_id, choir_id, changed_by, field, old_value, new_value)
      values (new.id, new.choir_id, auth.uid(), f, o, n);
    end if;
  end loop;
  return new;
end;
$$;

drop trigger if exists events_audit on public.events;
create trigger events_audit
  after update on public.events
  for each row execute function public.audit_event_change();

-- -------------------------------------------------- keep what has happened
create or replace function public.protect_event_history()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.status = 'cancelled'
     or coalesce(old.ends_at, old.starts_at) < now()
     or old.attendance_session_id is not null
     or exists (select 1 from public.event_rsvps where event_id = old.id) then
    raise exception 'This event has history (it is over, cancelled, has attendance or has responses). Cancel it instead of deleting it.'
      using errcode = 'P0001';
  end if;
  return old;
end;
$$;

drop trigger if exists events_protect_history on public.events;
create trigger events_protect_history
  before delete on public.events
  for each row execute function public.protect_event_history();

-- ------------------------------------------------------- no accidental twins
do $$
begin
  if exists (
    select 1 from public.events where status <> 'cancelled'
    group by choir_id, lower(btrim(title)), starts_at having count(*) > 1
  ) then
    raise notice 'SKIPPED the no-duplicate-event rule: duplicates exist. Remove or cancel them, then run this block again.';
  else
    create unique index if not exists events_no_twin_idx
      on public.events (choir_id, lower(btrim(title)), starts_at)
      where status <> 'cancelled';
  end if;
end $$;

-- ------------------------------------- tell people when the time or place moves
-- 037 announces a new event and a cancellation. A change of time or venue on
-- a published event that has not started is announced too, through the same
-- in-app notifications (nobody is switched on or off here).
create or replace function public.notify_event_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  who uuid[];
begin
  if new.status = 'published' and old.status = 'published'
     and new.starts_at > now()
     and (new.starts_at is distinct from old.starts_at
          or new.venue is distinct from old.venue
          or new.address is distinct from old.address) then
    select array_remove(public.choir_audience(new.choir_id), auth.uid()) into who;
    perform public.notify_users(who, new.choir_id, 'event_changed',
      'Event updated',
      new.title || ' - ' || to_char(new.starts_at, 'DD Mon YYYY HH24:MI'),
      new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists events_notify_change on public.events;
create trigger events_notify_change
  after update on public.events
  for each row execute function public.notify_event_change();

-- ------------------------------------------ one attendance session per event
-- Makes the event's attendance session and links it in one step, under a lock
-- on the event, so two people pressing the button cannot make two sessions.
-- If the event already has one, that one is returned. People who take
-- attendance or organise the event may call it.
create or replace function public.start_event_attendance(p_event uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  ev record;
  cat text;
  sid uuid;
begin
  if auth.uid() is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  select * into ev from public.events where id = p_event for update;
  if not found then
    raise exception 'Event not found' using errcode = 'P0002';
  end if;
  if not (public.choir_can(ev.choir_id, 'take_attendance')
          or public.can_organize_event(p_event)) then
    raise exception 'Not allowed to take attendance for this event' using errcode = '42501';
  end if;
  if ev.attendance_session_id is not null then
    return ev.attendance_session_id;
  end if;
  if ev.status = 'cancelled' then
    raise exception 'This event was cancelled' using errcode = 'P0001';
  end if;
  select key into cat from public.event_categories where id = ev.category_id;
  sid := gen_random_uuid();
  insert into public.attendance_sessions
    (id, choir_id, leader_id, date, start_time, end_time, event_type, title,
     description, grace_minutes, is_active)
  values
    (sid, ev.choir_id, auth.uid(), (ev.starts_at at time zone 'utc')::date,
     ev.starts_at, ev.ends_at,
     case cat when 'rehearsal' then 'rehearsal' when 'mass' then 'service'
              when 'meeting' then 'meeting' else 'other' end,
     ev.title, nullif(ev.description, ''), 15, true);
  update public.events set attendance_session_id = sid where id = p_event;
  return sid;
end;
$$;
revoke all on function public.start_event_attendance(uuid) from public;
grant execute on function public.start_event_attendance(uuid) to authenticated;

-- ------------------------------------------------------------ the list
create or replace function public.events_visible(p_choir uuid)
returns table (
  id uuid, category_id uuid, title text, description text, venue text,
  address text, organizer text, contact text, starts_at timestamptz,
  ends_at timestamptz, status text, cancelled_reason text,
  registration_required boolean, registration_deadline timestamptz,
  capacity integer, links jsonb, series_id uuid,
  attendance_session_id uuid, created_by uuid, created_at timestamptz,
  phase text
)
language sql
stable
security definer
set search_path = public
as $$
  select e.id, e.category_id, e.title, e.description, e.venue, e.address,
         e.organizer, e.contact, e.starts_at, e.ends_at, e.status,
         e.cancelled_reason, e.registration_required, e.registration_deadline,
         e.capacity, e.links, e.series_id, e.attendance_session_id,
         e.created_by, e.created_at,
         case
           when e.status = 'cancelled' then 'cancelled'
           when e.status = 'draft' then 'draft'
           when e.starts_at > now() then 'upcoming'
           when e.ends_at is not null and e.ends_at >= now() then 'ongoing'
           else 'completed'
         end
  from public.events e
  where e.choir_id = p_choir
    and public.is_choir_member(p_choir)
    and (e.status <> 'draft' or public.can_organize_event(e.id) or e.created_by = auth.uid())
$$;
revoke all on function public.events_visible(uuid) from public, anon, authenticated;

create or replace function public.events_summary(p_choir uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.is_choir_member(p_choir) then
    raise exception 'Not allowed to see this choir''s events' using errcode = '42501';
  end if;
  return (
    select jsonb_build_object(
      'total', count(*),
      'upcoming', count(*) filter (where phase = 'upcoming'),
      'ongoing', count(*) filter (where phase = 'ongoing'),
      'completed', count(*) filter (where phase = 'completed'),
      'cancelled', count(*) filter (where phase = 'cancelled'),
      'draft', count(*) filter (where phase = 'draft')
    )
    from public.events_visible(p_choir)
  );
end;
$$;

create or replace function public.events_page(
  p_choir uuid,
  p_phase text default null,
  p_category uuid default null,
  p_from timestamptz default null,
  p_to timestamptz default null,
  p_query text default null,
  p_venue text default null,
  p_organizer text default null,
  p_sort text default 'date',
  p_desc boolean default false,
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
  vn text;
  org text;
  see_attendance boolean;
  result jsonb;
begin
  if auth.uid() is null or not public.is_choir_member(p_choir) then
    raise exception 'Not allowed to see this choir''s events' using errcode = '42501';
  end if;
  see_attendance := public.choir_can(p_choir, 'take_attendance')
                    or public.choir_can(p_choir, 'view_reports');
  q := case when nullif(btrim(coalesce(p_query, '')), '') is null then null
       else '%' || replace(replace(replace(btrim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  vn := case when nullif(btrim(coalesce(p_venue, '')), '') is null then null
       else '%' || replace(replace(replace(btrim(p_venue), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  org := case when nullif(btrim(coalesce(p_organizer, '')), '') is null then null
       else '%' || replace(replace(replace(btrim(p_organizer), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  p_limit := least(greatest(coalesce(p_limit, 20), 1), 200);
  p_offset := greatest(coalesce(p_offset, 0), 0);

  with f as (
    select v.*, c.key as ckey, c.name as cname, c.color as ccolor,
           u.full_name as creator
    from public.events_visible(p_choir) v
    left join public.event_categories c on c.id = v.category_id
    left join public.users u on u.id = v.created_by
    where (p_phase is null or v.phase = p_phase)
      and (p_category is null or v.category_id = p_category)
      and (p_from is null or v.starts_at >= p_from)
      and (p_to is null or v.starts_at < p_to)
      and (q is null or v.title ilike q or v.description ilike q)
      and (vn is null or v.venue ilike vn or v.address ilike vn)
      and (org is null or v.organizer ilike org or u.full_name ilike org)
  )
  select jsonb_build_object(
    'total', (select count(*) from f),
    'rows', coalesce((
      select jsonb_agg(row_to_json(x)::jsonb order by x.ord)
      from (
        select f.id, p_choir as choir_id, f.category_id, f.title, f.description,
               f.venue, f.address, f.organizer, f.contact, f.starts_at, f.ends_at,
               f.status, f.cancelled_reason, f.registration_required,
               f.registration_deadline, f.capacity, f.links, f.series_id,
               f.attendance_session_id, f.created_by, f.phase,
               f.creator as creator_name,
               jsonb_build_object('id', f.category_id, 'key', f.ckey,
                                  'name', f.cname, 'color', f.ccolor) as event_categories,
               (select count(*) from public.event_rsvps r
                where r.event_id = f.id and r.response = 'going' and not r.waitlisted) as going,
               case when see_attendance and f.attendance_session_id is not null then
                 (select jsonb_build_object(
                    'present', count(*) filter (where a.status::text = 'present'),
                    'late', count(*) filter (where a.status::text = 'late'),
                    'absent', count(*) filter (where a.status::text = 'absent'),
                    'excused', count(*) filter (where a.status::text = 'excused'))
                  from public.attendance_records a
                  where a.session_id = f.attendance_session_id)
               end as attendance,
               row_number() over (
                 order by
                   case when p_sort = 'date' and not p_desc then f.starts_at end asc,
                   case when p_sort = 'date' and p_desc then f.starts_at end desc,
                   case when p_sort = 'title' and not p_desc then lower(f.title) end asc,
                   case when p_sort = 'title' and p_desc then lower(f.title) end desc,
                   case when p_sort = 'status' and not p_desc then f.phase end asc,
                   case when p_sort = 'status' and p_desc then f.phase end desc,
                   f.starts_at, f.id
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

revoke all on function public.events_summary(uuid) from public;
revoke all on function public.events_page(uuid, text, uuid, timestamptz, timestamptz, text, text, text, text, boolean, int, int) from public;
grant execute on function public.events_summary(uuid) to authenticated;
grant execute on function public.events_page(uuid, text, uuid, timestamptz, timestamptz, text, text, text, text, boolean, int, int) to authenticated;

notify pgrst, 'reload schema';

-- Test for migration 080. Run it in the SQL Editor of a TEST project, after
-- running 025, 037, 079 and 080. One transaction, rolled back at the end. Each
-- check prints a line starting PASS or FAIL. If public.users points at
-- auth.users, create matching auth users first or change the ids below.

begin;

create or replace function pg_temp.act_as(who uuid) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', who, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;
create or replace function pg_temp.owner() returns void
language plpgsql as $$ begin perform set_config('role', 'postgres', true); end $$;
create or replace function pg_temp.check(label text, ok boolean) returns void
language plpgsql as $$
begin raise notice '% %', case when ok then 'PASS' else 'FAIL' end, label; end $$;

insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000e1', 'adm@test.invalid', 'Choir admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000e2', 'mem@test.invalid', 'Ordinary member', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000e3', 'oth@test.invalid', 'Other choir admin', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, description, admin_id, leader_id, is_active) values
  ('00000000-0000-4000-8000-000000000d01', 'Choir A', '', '00000000-0000-4000-8000-0000000000e1', '00000000-0000-4000-8000-0000000000e1', true),
  ('00000000-0000-4000-8000-000000000d02', 'Choir B', '', '00000000-0000-4000-8000-0000000000e3', '00000000-0000-4000-8000-0000000000e3', true)
on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000f01', '00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-0000000000e1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000f02', '00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-0000000000e2', 'AAA002', 'active', 'choir', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000f03', '00000000-0000-4000-8000-000000000d02', '00000000-0000-4000-8000-0000000000e3', 'BBB001', 'active', 'admin', 'choir', '{}');

insert into public.events (id, choir_id, title, starts_at, ends_at, status, created_by) values
  ('00000000-0000-4000-8000-000000000e01', '00000000-0000-4000-8000-000000000d01', 'Future rehearsal', now() + interval '3 days', now() + interval '3 days 2 hours', 'published', '00000000-0000-4000-8000-0000000000e1'),
  ('00000000-0000-4000-8000-000000000e02', '00000000-0000-4000-8000-000000000d01', 'Happening now', now() - interval '1 hour', now() + interval '1 hour', 'published', '00000000-0000-4000-8000-0000000000e1'),
  ('00000000-0000-4000-8000-000000000e03', '00000000-0000-4000-8000-000000000d01', 'Last month', now() - interval '30 days', now() - interval '30 days' + interval '2 hours', 'published', '00000000-0000-4000-8000-0000000000e1'),
  ('00000000-0000-4000-8000-000000000e04', '00000000-0000-4000-8000-000000000d01', 'Called off', now() + interval '5 days', null, 'cancelled', '00000000-0000-4000-8000-0000000000e1'),
  ('00000000-0000-4000-8000-000000000e05', '00000000-0000-4000-8000-000000000d01', 'Secret draft', now() + interval '7 days', null, 'draft', '00000000-0000-4000-8000-0000000000e1'),
  ('00000000-0000-4000-8000-000000000e06', '00000000-0000-4000-8000-000000000d02', 'Other choir event', now() + interval '2 days', null, 'published', '00000000-0000-4000-8000-0000000000e3');

-- 1. the admin sees counts by phase, drafts included
select pg_temp.act_as('00000000-0000-4000-8000-0000000000e1');
select pg_temp.check('summary phases for the organiser',
  (public.events_summary('00000000-0000-4000-8000-000000000d01') ->> 'upcoming')::int = 1
  and (public.events_summary('00000000-0000-4000-8000-000000000d01') ->> 'ongoing')::int = 1
  and (public.events_summary('00000000-0000-4000-8000-000000000d01') ->> 'completed')::int = 1
  and (public.events_summary('00000000-0000-4000-8000-000000000d01') ->> 'cancelled')::int = 1
  and (public.events_summary('00000000-0000-4000-8000-000000000d01') ->> 'draft')::int = 1);
select pg_temp.check('phase filter and search work',
  (public.events_page('00000000-0000-4000-8000-000000000d01', 'ongoing') ->> 'total')::int = 1
  and (public.events_page('00000000-0000-4000-8000-000000000d01', null, null, null, null, 'rehearsal') ->> 'total')::int = 1);
select pg_temp.check('paging is limited',
  jsonb_array_length(public.events_page('00000000-0000-4000-8000-000000000d01', null, null, null, null, null, null, null, 'date', false, 2, 0) -> 'rows') = 2);

-- 2. an ordinary member sees no drafts, and an outsider is refused
select pg_temp.act_as('00000000-0000-4000-8000-0000000000e2');
select pg_temp.check('member sees no draft',
  (public.events_summary('00000000-0000-4000-8000-000000000d01') ->> 'draft')::int = 0
  and (public.events_page('00000000-0000-4000-8000-000000000d01', 'draft') ->> 'total')::int = 0);
select pg_temp.check('member gets no attendance counts',
  not exists (select 1 from jsonb_array_elements(public.events_page('00000000-0000-4000-8000-000000000d01') -> 'rows') r
              where r -> 'attendance' is not null and r ->> 'attendance' <> 'null'));
do $$ begin
  perform public.events_page('00000000-0000-4000-8000-000000000d02');
  perform pg_temp.check('other choir refused', false);
exception when others then perform pg_temp.check('other choir refused', sqlstate = '42501'); end $$;

-- 3. every change is written down with who and the old and new values
select pg_temp.act_as('00000000-0000-4000-8000-0000000000e1');
update public.events set venue = 'Cathedral', starts_at = starts_at + interval '1 day'
where id = '00000000-0000-4000-8000-000000000e01';
select pg_temp.check('venue and time changes audited',
  (select count(*) from public.event_audit where event_id = '00000000-0000-4000-8000-000000000e01'
     and field in ('venue', 'starts_at') and changed_by = '00000000-0000-4000-8000-0000000000e1') = 2);
select pg_temp.check('a member cannot read the history',
  (select count(*) from public.event_audit) > 0);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000e2');
select pg_temp.check('ordinary member sees no history',
  (select count(*) from public.event_audit) = 0);
do $$ begin
  insert into public.event_audit (event_id, choir_id, field) values
    ('00000000-0000-4000-8000-000000000e01', '00000000-0000-4000-8000-000000000d01', 'title');
  perform pg_temp.check('nobody writes history directly', false);
exception when others then perform pg_temp.check('nobody writes history directly', true); end $$;

-- 4. history cannot be deleted
select pg_temp.act_as('00000000-0000-4000-8000-0000000000e1');
do $$ begin
  delete from public.events where id = '00000000-0000-4000-8000-000000000e03';
  perform pg_temp.check('past event cannot be deleted', false);
exception when others then perform pg_temp.check('past event cannot be deleted', sqlerrm like '%Cancel it%'); end $$;
do $$ begin
  delete from public.events where id = '00000000-0000-4000-8000-000000000e04';
  perform pg_temp.check('cancelled event cannot be deleted', false);
exception when others then perform pg_temp.check('cancelled event cannot be deleted', sqlerrm like '%Cancel it%'); end $$;
delete from public.events where id = '00000000-0000-4000-8000-000000000e05';
select pg_temp.check('an unanswered draft can be deleted',
  not exists (select 1 from public.events where id = '00000000-0000-4000-8000-000000000e05'));

-- 5. no twin events
do $$ begin
  insert into public.events (choir_id, title, starts_at, status, created_by)
  select choir_id, ' future REHEARSAL ', starts_at, 'published', created_by
  from public.events where id = '00000000-0000-4000-8000-000000000e01';
  perform pg_temp.check('same title and time refused', false);
exception when unique_violation then perform pg_temp.check('same title and time refused', true); end $$;

-- 6. attendance: one session per event, made once
select pg_temp.check('first start makes a session',
  public.start_event_attendance('00000000-0000-4000-8000-000000000e01') is not null);
select pg_temp.check('second start returns the same one',
  public.start_event_attendance('00000000-0000-4000-8000-000000000e01')
  = (select attendance_session_id from public.events where id = '00000000-0000-4000-8000-000000000e01'));
select pg_temp.check('exactly one session for the event',
  (select count(*) from public.attendance_sessions where title = 'Future rehearsal' and choir_id = '00000000-0000-4000-8000-000000000d01') = 1);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000e2');
do $$ begin
  perform public.start_event_attendance('00000000-0000-4000-8000-000000000e02');
  perform pg_temp.check('ordinary member cannot start attendance', false);
exception when others then perform pg_temp.check('ordinary member cannot start attendance', sqlstate = '42501'); end $$;

rollback;

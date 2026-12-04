-- Test for migration 079. Run it in the SQL Editor of a TEST project, after
-- running 076, 077 and 079. One transaction, rolled back at the end. Each check
-- prints a line starting PASS or FAIL. If public.users points at auth.users,
-- create matching auth users first or change the ids below.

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
  ('00000000-0000-4000-8000-0000000000f1', 'adm@test.invalid', 'Choir admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000f2', 'mem@test.invalid', 'Ordinary member', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000f3', 'oth@test.invalid', 'Other choir admin', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, description, admin_id, leader_id, is_active) values
  ('00000000-0000-4000-8000-000000000a01', 'Choir A', '', '00000000-0000-4000-8000-0000000000f1', '00000000-0000-4000-8000-0000000000f1', true),
  ('00000000-0000-4000-8000-000000000a02', 'Choir B', '', '00000000-0000-4000-8000-0000000000f3', '00000000-0000-4000-8000-0000000000f3', true)
on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-000000000a01', '00000000-0000-4000-8000-0000000000f1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000b02', '00000000-0000-4000-8000-000000000a01', '00000000-0000-4000-8000-0000000000f2', 'AAA002', 'active', 'choir', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000b03', '00000000-0000-4000-8000-000000000a02', '00000000-0000-4000-8000-0000000000f3', 'BBB001', 'active', 'admin', 'choir', '{}');
insert into public.attendance_sessions (id, choir_id, leader_id, date, start_time, event_type, title, is_active) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000a01', '00000000-0000-4000-8000-0000000000f1', '2026-12-01', now(), 'rehearsal', 'Rehearsal one', true),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000a02', '00000000-0000-4000-8000-0000000000f3', '2026-12-01', now(), 'rehearsal', 'Other choir session', true);
insert into public.attendance_records (id, session_id, member_id, status) values
  (gen_random_uuid(), '00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', 'present'),
  (gen_random_uuid(), '00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b02', 'absent'),
  (gen_random_uuid(), '00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b03', 'present');

-- 1. totals are counted for this choir only, with excused apart
select pg_temp.act_as('00000000-0000-4000-8000-0000000000f1');
select pg_temp.check('summary counts own choir only',
  (public.attendance_period_summary('00000000-0000-4000-8000-000000000a01', '2026-12-01', '2026-12-31') ->> 'present')::int = 1
  and (public.attendance_period_summary('00000000-0000-4000-8000-000000000a01', '2026-12-01', '2026-12-31') ->> 'absent')::int = 1
  and (public.attendance_period_summary('00000000-0000-4000-8000-000000000a01', '2026-12-01', '2026-12-31') ->> 'members')::int = 2);
select pg_temp.check('history lists own sessions with recorder',
  (public.attendance_sessions_page('00000000-0000-4000-8000-000000000a01') ->> 'total')::int = 1
  and (public.attendance_sessions_page('00000000-0000-4000-8000-000000000a01') -> 'rows' -> 0 ->> 'recorded_by') = 'Choir admin');
select pg_temp.check('search by title works',
  (public.attendance_sessions_page('00000000-0000-4000-8000-000000000a01', null, null, 'nothing like this') ->> 'total')::int = 0);
select pg_temp.check('analytics lists members',
  jsonb_array_length(public.attendance_analytics('00000000-0000-4000-8000-000000000a01', '2026-12-01', '2026-12-31') -> 'members') = 2);

-- 2. outsiders are refused
select pg_temp.act_as('00000000-0000-4000-8000-0000000000f3');
do $$ begin
  perform public.attendance_period_summary('00000000-0000-4000-8000-000000000a01', '2026-12-01', '2026-12-31');
  perform pg_temp.check('other choir admin refused', false);
exception when others then perform pg_temp.check('other choir admin refused', sqlstate = '42501'); end $$;
select pg_temp.act_as('00000000-0000-4000-8000-0000000000f2');
do $$ begin
  perform public.attendance_sessions_page('00000000-0000-4000-8000-000000000a01');
  perform pg_temp.check('ordinary member refused the history', false);
exception when others then perform pg_temp.check('ordinary member refused the history', sqlstate = '42501'); end $$;
do $$ begin
  perform public.attendance_analytics('00000000-0000-4000-8000-000000000a01', '2026-12-01', '2026-12-31');
  perform pg_temp.check('ordinary member refused analytics', false);
exception when others then perform pg_temp.check('ordinary member refused analytics', sqlstate = '42501'); end $$;

-- 3. a correction is written down with who, old and new values
select pg_temp.act_as('00000000-0000-4000-8000-0000000000f1');
update public.attendance_records set status = 'excused', absence_reason = 'sick'
where session_id = '00000000-0000-4000-8000-000000000c01'
  and member_id = '00000000-0000-4000-8000-000000000b02';
select pg_temp.check('correction audited with who and values',
  exists (select 1 from public.attendance_audit
          where member_id = '00000000-0000-4000-8000-000000000b02'
            and old_status = 'absent' and new_status = 'excused' and new_reason = 'sick'
            and changed_by = '00000000-0000-4000-8000-0000000000f1'));
select pg_temp.check('excused now counted apart from absent',
  (public.attendance_period_summary('00000000-0000-4000-8000-000000000a01', '2026-12-01', '2026-12-31') ->> 'excused')::int = 1
  and (public.attendance_period_summary('00000000-0000-4000-8000-000000000a01', '2026-12-01', '2026-12-31') ->> 'absent')::int = 0);
update public.attendance_records set notes = notes
where session_id = '00000000-0000-4000-8000-000000000c01';
select pg_temp.check('an update that changes nothing writes no audit row',
  (select count(*) from public.attendance_audit where member_id = '00000000-0000-4000-8000-000000000b01') = 0);

-- 4. the audit log: staff of the choir read it; others and writers cannot
select pg_temp.check('staff can read the corrections',
  (select count(*) from public.attendance_audit) >= 1);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000f2');
select pg_temp.check('ordinary member sees no corrections',
  (select count(*) from public.attendance_audit) = 0);
do $$ begin
  insert into public.attendance_audit (choir_id, session_id, member_id)
  values ('00000000-0000-4000-8000-000000000a01', '00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b02');
  perform pg_temp.check('nobody can write the audit log directly', false);
exception when others then perform pg_temp.check('nobody can write the audit log directly', true); end $$;

-- 5. a second record for the same member and session is refused
select pg_temp.owner();
do $$ begin
  insert into public.attendance_records (id, session_id, member_id, status)
  values (gen_random_uuid(), '00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', 'late');
  perform pg_temp.check('duplicate member/session record refused', false);
exception when unique_violation then perform pg_temp.check('duplicate member/session record refused', true); end $$;

rollback;

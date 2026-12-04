-- Test for migration 078. Run it in the SQL Editor of a TEST project, after
-- running 077 and 078. One transaction, rolled back at the end. Each check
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
  ('00000000-0000-4000-8000-0000000000b1', 'adm@test.invalid', 'Choir admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000b2', 'mem@test.invalid', 'Ordinary member', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000b3', 'oth@test.invalid', 'Other choir admin', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, description, admin_id, leader_id, is_active) values
  ('00000000-0000-4000-8000-0000000000d1', 'Choir A', '', '00000000-0000-4000-8000-0000000000b1', '00000000-0000-4000-8000-0000000000b1', true),
  ('00000000-0000-4000-8000-0000000000d2', 'Choir B', '', '00000000-0000-4000-8000-0000000000b3', '00000000-0000-4000-8000-0000000000b3', true)
on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-0000000000e1', '00000000-0000-4000-8000-0000000000d1', '00000000-0000-4000-8000-0000000000b1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-0000000000e2', '00000000-0000-4000-8000-0000000000d1', '00000000-0000-4000-8000-0000000000b2', 'AAA002', 'active', 'choir', 'choir', '{"voice_part":"alto"}'),
  ('00000000-0000-4000-8000-0000000000e3', '00000000-0000-4000-8000-0000000000d2', '00000000-0000-4000-8000-0000000000b3', 'BBB001', 'active', 'admin', 'choir', '{}');

-- 1. the choir admin can list their choir, search by name and member ID
select pg_temp.act_as('00000000-0000-4000-8000-0000000000b1');
select pg_temp.check('admin lists own choir',
  (public.members_page('00000000-0000-4000-8000-0000000000d1') ->> 'total')::int = 2);
select pg_temp.check('search by member id works',
  (public.members_page('00000000-0000-4000-8000-0000000000d1', 'AAA002') ->> 'total')::int = 1);
select pg_temp.check('filter by voice part works',
  (public.members_page('00000000-0000-4000-8000-0000000000d1', null, null, 'alto') ->> 'total')::int = 1);
select pg_temp.check('paging is limited',
  jsonb_array_length(public.members_page('00000000-0000-4000-8000-0000000000d1', null, null, null, null, null, null, 'name', false, 1, 0) -> 'rows') = 1);
select pg_temp.check('summary counts the choir',
  (public.members_summary('00000000-0000-4000-8000-0000000000d1') ->> 'total')::int = 2);

-- 2. another choir's admin and an ordinary member are refused
select pg_temp.act_as('00000000-0000-4000-8000-0000000000b3');
do $$ begin
  perform public.members_page('00000000-0000-4000-8000-0000000000d1');
  perform pg_temp.check('other choir admin refused', false);
exception when others then perform pg_temp.check('other choir admin refused', sqlstate = '42501'); end $$;
select pg_temp.act_as('00000000-0000-4000-8000-0000000000b2');
do $$ begin
  perform public.members_page('00000000-0000-4000-8000-0000000000d1');
  perform pg_temp.check('ordinary member refused', false);
exception when others then perform pg_temp.check('ordinary member refused', sqlstate = '42501'); end $$;
do $$ begin
  perform public.set_members_status(array['00000000-0000-4000-8000-0000000000e2']::uuid[], 'inactive', 'x');
  perform pg_temp.check('ordinary member cannot change status', false);
exception when others then perform pg_temp.check('ordinary member cannot change status', sqlstate = '42501'); end $$;

-- 3. status change: reason needed, own status refused, other choir refused, audit written
select pg_temp.act_as('00000000-0000-4000-8000-0000000000b1');
do $$ begin
  perform public.set_members_status(array['00000000-0000-4000-8000-0000000000e2']::uuid[], 'inactive', null);
  perform pg_temp.check('inactive needs a reason', false);
exception when others then perform pg_temp.check('inactive needs a reason', sqlstate = '22023'); end $$;
do $$ begin
  perform public.set_members_status(array['00000000-0000-4000-8000-0000000000e1']::uuid[], 'inactive', 'x');
  perform pg_temp.check('own status refused', false);
exception when others then perform pg_temp.check('own status refused', sqlstate = '42501'); end $$;
do $$ begin
  perform public.set_members_status(array['00000000-0000-4000-8000-0000000000e2','00000000-0000-4000-8000-0000000000e3']::uuid[], 'inactive', 'x');
  perform pg_temp.check('a member of another choir in the list refuses the whole change', false);
exception when others then perform pg_temp.check('a member of another choir in the list refuses the whole change', sqlstate = '42501'); end $$;
select pg_temp.check('nothing changed after the refusal',
  (select status::text from public.choir_members where id = '00000000-0000-4000-8000-0000000000e2') = 'active');
select public.set_members_status(array['00000000-0000-4000-8000-0000000000e2']::uuid[], 'inactive', 'Moved away');
select pg_temp.check('status changed',
  (select status::text from public.choir_members where id = '00000000-0000-4000-8000-0000000000e2') = 'inactive');
select pg_temp.check('audit has who and why',
  exists (select 1 from public.choir_member_audit
          where member_id = '00000000-0000-4000-8000-0000000000e2' and field = 'status'
            and new_value = 'inactive' and reason = 'Moved away'
            and changed_by = '00000000-0000-4000-8000-0000000000b1'));
select public.set_members_voice_part(array['00000000-0000-4000-8000-0000000000e2']::uuid[], 'tenor');
select pg_temp.check('voice change audited',
  exists (select 1 from public.choir_member_audit
          where member_id = '00000000-0000-4000-8000-0000000000e2' and field = 'voice_part' and new_value = 'tenor'));

-- 4. the audit log cannot be written or read by outsiders
select pg_temp.act_as('00000000-0000-4000-8000-0000000000b2');
select pg_temp.check('ordinary member cannot read the audit log',
  (select count(*) from public.choir_member_audit) = 0);
do $$ begin
  insert into public.choir_member_audit (choir_id, member_id, field) values
    ('00000000-0000-4000-8000-0000000000d1', '00000000-0000-4000-8000-0000000000e2', 'status');
  perform pg_temp.check('nobody can write the audit log directly', false);
exception when others then perform pg_temp.check('nobody can write the audit log directly', true); end $$;

-- 5. a member with attendance records cannot be deleted
select pg_temp.owner();
do $$ begin
  begin
    insert into public.attendance_records (member_id, status)
    values ('00000000-0000-4000-8000-0000000000e2', 'present');
  exception when others then
    raise notice 'SKIP could not make an attendance row here (%): adjust the insert for your schema', sqlerrm;
    return;
  end;
  begin
    delete from public.choir_members where id = '00000000-0000-4000-8000-0000000000e2';
    perform pg_temp.check('member with attendance cannot be deleted', false);
  exception when others then perform pg_temp.check('member with attendance cannot be deleted', sqlerrm like '%Mark them inactive%'); end;
end $$;

rollback;

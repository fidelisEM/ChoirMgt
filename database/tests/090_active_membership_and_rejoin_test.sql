-- Test for migration 090. Run it in the SQL Editor of a TEST project, after
-- running 089 and 090. One transaction, rolled back at the end.
-- The result is a table: every row should start with PASS.
-- People: a1 = choir admin, a2 = member, a5 = global Admin, a6 = outsider.

begin;

-- The SQL Editor does not show notices, so the results are returned as rows.
create temporary table results (
  n int generated always as identity, result text
) on commit drop;
grant insert on results to public;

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
begin
  insert into results (result)
  values (case when ok then 'PASS ' else 'FAIL ' end || label);
end $$;
create or replace function pg_temp.fails(sql text, code text default null) returns boolean
language plpgsql as $$
begin
  execute sql;
  return false;
exception when others then
  return code is null or sqlstate = code;
end $$;

insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000a1', 'adm@test.invalid', 'Choir admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a2', 'm2@test.invalid', 'Member Two', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a5', 'o5@test.invalid', 'Outsider Five', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a6', 'o6@test.invalid', 'Outsider Six', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, acronym, description, admin_id, leader_id, is_active)
values ('00000000-0000-4000-8000-000000000b01', 'Choir A', 'TSTA', '', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000a1', true) on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'AAA002', 'active', 'choir', 'choir', '{}');

update public.users set role = 'admin' where id = '00000000-0000-4000-8000-0000000000a5';

-- 1. creating a choir returns the new row
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a5');
do $$
declare made uuid;
begin
  insert into public.choirs (name, acronym, description, admin_id, leader_id, is_active)
  values ('Choir New', 'TSTN', '', '00000000-0000-4000-8000-0000000000a5', '00000000-0000-4000-8000-0000000000a5', true)
  returning id into made;
  perform pg_temp.check('a global Admin can create a choir and read it back', made is not null);
exception when others then
  perform pg_temp.check('a global Admin can create a choir and read it back: ' || sqlerrm, false);
end $$;

-- 2. suspended members lose their rights
select pg_temp.owner();
update public.choir_members set role = 'leader', metadata = '{"position": "treasurer"}'
where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a2';
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('an active treasurer manages payments', public.choir_can('00000000-0000-4000-8000-000000000b01', 'manage_payments'));
select pg_temp.owner();
update public.choir_members set status = 'suspended' where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a2';
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('a suspended treasurer does not', not public.choir_can('00000000-0000-4000-8000-000000000b01', 'manage_payments'));
select pg_temp.check('nor counts as a member', not public.is_choir_member('00000000-0000-4000-8000-000000000b01'));

-- 3. coming back waits for approval, as an ordinary member
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_join_policy('00000000-0000-4000-8000-000000000b01', true, true, true);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
insert into public.choir_join_requests (choir_id, user_id) values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2');
select pg_temp.owner();
select pg_temp.check('a former member is not let in automatically',
  (select status::text from public.choir_members where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a2') = 'suspended');
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.approve_join_request((select id from public.choir_join_requests where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a2'));
select pg_temp.owner();
select pg_temp.check('approval brings them back without the old role',
  (select status::text = 'active' and role::text = 'choir' and not (metadata::jsonb ? 'position')
   from public.choir_members where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a2'));

-- a newcomer still joins at once
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a6');
insert into public.choir_join_requests (choir_id, user_id) values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a6');
select pg_temp.owner();
select pg_temp.check('a newcomer still joins at once',
  exists (select 1 from public.choir_members where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a6' and status::text = 'active'));

select pg_temp.owner();
select result from results order by n;

rollback;

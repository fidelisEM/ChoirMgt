-- Test for migration 089. Run it in the SQL Editor of a TEST project, after
-- running 018, 037, 077, 088 and 089. One transaction, rolled back at the end.
-- Each check prints a line starting PASS or FAIL.
-- People: a1 = choir admin, a2 = member, a5 and a6 = outsiders.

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
insert into public.choirs (id, name, description, admin_id, leader_id, is_active)
values ('00000000-0000-4000-8000-000000000b01', 'Choir A', '', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000a1', true) on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'AAA002', 'active', 'choir', 'choir', '{}');

select pg_temp.act_as('00000000-0000-4000-8000-0000000000a5');
select pg_temp.check('an outsider sees a listed choir',
  (select count(*) from public.choirs where id = '00000000-0000-4000-8000-000000000b01') = 1);
select pg_temp.check('an outsider cannot change the policy',
  pg_temp.fails($q$select public.save_choir_join_policy('00000000-0000-4000-8000-000000000b01', false, false, false)$q$, '42501'));

-- 1. unlisted
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_join_policy('00000000-0000-4000-8000-000000000b01', false, true, false);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a5');
select pg_temp.check('an unlisted choir is hidden from an outsider',
  (select count(*) from public.choirs where id = '00000000-0000-4000-8000-000000000b01') = 0);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('but not from its member',
  (select count(*) from public.choirs where id = '00000000-0000-4000-8000-000000000b01') = 1);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('nor from its admin',
  (select count(*) from public.choirs where id = '00000000-0000-4000-8000-000000000b01') = 1);

-- 2. closed to requests
select public.save_choir_join_policy('00000000-0000-4000-8000-000000000b01', true, false, true);
select pg_temp.check('closing requests also switches off joining without approval',
  (select auto_approve from public.choirs where id = '00000000-0000-4000-8000-000000000b01') = false);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a5');
select pg_temp.check('a request is refused while the choir takes none',
  pg_temp.fails($q$insert into public.choir_join_requests (choir_id, user_id) values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a5')$q$, 'P0001'));

-- 3. open, with approval: the request waits
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_join_policy('00000000-0000-4000-8000-000000000b01', true, true, false);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a5');
insert into public.choir_join_requests (choir_id, user_id) values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a5');
select pg_temp.owner();
select pg_temp.check('with approval required the request waits',
  (select status::text from public.choir_join_requests where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a5') = 'pending'
  and not exists (select 1 from public.choir_members where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a5'));

-- 4. open, without approval: in at once
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_join_policy('00000000-0000-4000-8000-000000000b01', true, true, true);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a6');
insert into public.choir_join_requests (choir_id, user_id) values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a6');
select pg_temp.owner();
select pg_temp.check('without approval the person joins at once',
  (select status::text from public.choir_join_requests where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a6') = 'approved'
  and exists (select 1 from public.choir_members where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a6' and status::text = 'active'));
select pg_temp.check('with a member number',
  (select registration_number from public.choir_members where choir_id = '00000000-0000-4000-8000-000000000b01' and user_id = '00000000-0000-4000-8000-0000000000a6') is not null);

-- 5. a reviewer still has to be allowed
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('an ordinary member still cannot approve a request',
  pg_temp.fails($q$select public.approve_join_request((select id from public.choir_join_requests where user_id = '00000000-0000-4000-8000-0000000000a5'))$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('the admin still can',
  public.approve_join_request((select id from public.choir_join_requests where user_id = '00000000-0000-4000-8000-0000000000a5')) is not null);

rollback;

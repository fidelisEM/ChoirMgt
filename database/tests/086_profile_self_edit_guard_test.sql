-- Test for migration 086. Run it in the SQL Editor of a TEST project, after
-- running 003, 040 and 086. One transaction, rolled back at the end. Each
-- check prints a line starting PASS or FAIL.
-- People: a2 = ordinary member, a3 = another member. They need matching
-- auth.users rows; the test creates them.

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

insert into auth.users (id, email, instance_id, aud, role)
values ('00000000-0000-4000-8000-0000000000a2', 'm2@test.invalid', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated'),
       ('00000000-0000-4000-8000-0000000000a3', 'm3@test.invalid', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated')
on conflict (id) do nothing;
insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000a2', 'm2@test.invalid', 'Member Two', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a3', 'm3@test.invalid', 'Member Three', 'choirMember', true)
on conflict (id) do nothing;

select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
update public.users set full_name = 'Two Renamed', phone_number = '+255700000000'
where id = '00000000-0000-4000-8000-0000000000a2';
select pg_temp.check('a person can change their own name and phone',
  (select full_name from public.users where id = '00000000-0000-4000-8000-0000000000a2') = 'Two Renamed');
select pg_temp.check('but not switch their own account off',
  pg_temp.fails($q$update public.users set is_active = false where id = '00000000-0000-4000-8000-0000000000a2'$q$, '42501'));
select pg_temp.check('nor write an email the login does not have',
  pg_temp.fails($q$update public.users set email = 'new@test.invalid' where id = '00000000-0000-4000-8000-0000000000a2'$q$, '42501'));
select pg_temp.check('writing the same email is fine',
  not pg_temp.fails($q$update public.users set email = 'M2@test.invalid' where id = '00000000-0000-4000-8000-0000000000a2'$q$));
select pg_temp.check('their role is still protected',
  pg_temp.fails($q$update public.users set role = 'superAdmin' where id = '00000000-0000-4000-8000-0000000000a2'$q$));
update public.users set full_name = 'Hacked' where id = '00000000-0000-4000-8000-0000000000a3';
select pg_temp.owner();
select pg_temp.check('another person\'s profile cannot be changed',
  (select full_name from public.users where id = '00000000-0000-4000-8000-0000000000a3') = 'Member Three');

-- the profile follows a confirmed email change
select pg_temp.owner();
update auth.users set email = 'two.new@test.invalid' where id = '00000000-0000-4000-8000-0000000000a2';
select pg_temp.check('the profile email follows the login after confirmation',
  (select email from public.users where id = '00000000-0000-4000-8000-0000000000a2') = 'two.new@test.invalid');

rollback;

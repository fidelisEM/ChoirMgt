-- Test for migration 094. Run it in the SQL Editor of a TEST project, after
-- running 094. One transaction, rolled back at the end.
-- The result is a table: every row should start with PASS.
-- People: e1 = choir Admin, e2 = global Admin, e3 = member.

begin;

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

-- Runs a change and records whether it was allowed, as expected.
create or replace function pg_temp.try(label text, allowed boolean, sql text)
returns void language plpgsql as $$
declare
  changed int;
begin
  execute sql;
  get diagnostics changed = row_count;
  insert into results (result) values
    (case when allowed and changed > 0 then 'PASS ' else 'FAIL ' end || label);
exception when others then
  insert into results (result) values
    (case when not allowed and sqlstate = '42501' then 'PASS ' || label
          else 'FAIL ' || label || ': ' || sqlerrm end);
end $$;

insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000e1', 'ca@test.invalid', 'Choir Admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000e2', 'ga@test.invalid', 'Global Admin', 'admin', true),
  ('00000000-0000-4000-8000-0000000000e3', 'mm@test.invalid', 'Member', 'choirMember', true);
insert into public.choirs (id, name, acronym, admin_id, leader_id, country, diocese, parish)
values ('00000000-0000-4000-8000-000000000b09', 'ZZ units', 'ZZU',
        '00000000-0000-4000-8000-0000000000e1', '00000000-0000-4000-8000-0000000000e1',
        'Testland', 'Test diocese', 'Test parish');
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000c91', '00000000-0000-4000-8000-000000000b09', '00000000-0000-4000-8000-0000000000e1', 'ZZU1', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c93', '00000000-0000-4000-8000-000000000b09', '00000000-0000-4000-8000-0000000000e3', 'ZZU3', 'active', 'choir', 'choir', '{}');

select pg_temp.act_as('00000000-0000-4000-8000-0000000000e1');
select pg_temp.try('a choir Admin cannot make themselves national treasurer', false, $q$
  update public.choir_members set level = 'national', metadata = '{"position": "Treasurer"}'
  where id = '00000000-0000-4000-8000-000000000c91' $q$);
select pg_temp.try('nor through the member edit function', false, $q$
  select public.update_choir_member('00000000-0000-4000-8000-000000000c93',
    null, null, 'parish', null, '{"position": "treasurer"}'::jsonb) $q$);
select pg_temp.try('a choir Admin still appoints the choir treasurer', true, $q$
  update public.choir_members set role = 'leader', metadata = '{"position": "treasurer"}'
  where id = '00000000-0000-4000-8000-000000000c93' $q$);
select pg_temp.try('but cannot then raise that treasurer to parish', false, $q$
  update public.choir_members set level = 'parish'
  where id = '00000000-0000-4000-8000-000000000c93' $q$);

select pg_temp.act_as('00000000-0000-4000-8000-0000000000e2');
select pg_temp.try('a global Admin can appoint a parish treasurer', true, $q$
  update public.choir_members set level = 'parish'
  where id = '00000000-0000-4000-8000-000000000c93' $q$);

select pg_temp.act_as('00000000-0000-4000-8000-0000000000e1');
select pg_temp.try('their other details can still be saved', true, $q$
  update public.choir_members
  set metadata = '{"position": "treasurer", "voice": "alto"}'
  where id = '00000000-0000-4000-8000-000000000c93' $q$);
select pg_temp.try('a choir Admin can still remove the position', true, $q$
  update public.choir_members set metadata = '{}'
  where id = '00000000-0000-4000-8000-000000000c93' $q$);

reset role;
select result from results order by n;

rollback;

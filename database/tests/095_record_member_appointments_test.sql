-- Test for migration 095. Run it in the SQL Editor of a TEST project, after
-- running 095. One transaction, rolled back at the end.
-- The result is a table: every row should start with PASS.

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

select pg_temp.act_as('00000000-0000-4000-8000-0000000000e2');
update public.choir_members set level = 'parish', metadata = '{"position": "treasurer"}'
where id = '00000000-0000-4000-8000-000000000c93';
delete from public.choir_members where id = '00000000-0000-4000-8000-000000000c93';

reset role;
insert into results (result)
select case when exists (select 1 from public.choir_member_audit
                         where member_id = '00000000-0000-4000-8000-000000000c93' and field = 'added')
       then 'PASS ' else 'FAIL ' end || 'adding a member is recorded';
insert into results (result)
select case when exists (select 1 from public.choir_member_audit
                         where member_id = '00000000-0000-4000-8000-000000000c93' and field = 'level' and old_value = 'choir' and new_value = 'parish'
                           and changed_by = '00000000-0000-4000-8000-0000000000e2')
       then 'PASS ' else 'FAIL ' end || 'a level change records who made it';
insert into results (result)
select case when exists (select 1 from public.choir_member_audit
                         where member_id = '00000000-0000-4000-8000-000000000c93' and field = 'removed')
       then 'PASS ' else 'FAIL ' end || 'removing a member is recorded';

select result from results order by n;

rollback;

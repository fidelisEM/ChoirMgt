-- Test for migration 097. Run it in the SQL Editor of a TEST project, after
-- running 097. One transaction, rolled back at the end.
-- The result is a table: every row should start with PASS.

begin;

create temporary table results (
  n int generated always as identity, result text
) on commit drop;
grant insert on results to public;

-- Runs a change and records whether it was allowed, as expected.
create or replace function pg_temp.try(label text, allowed boolean, sql text)
returns void language plpgsql as $$
begin
  execute sql;
  insert into results (result)
  values (case when allowed then 'PASS ' else 'FAIL ' end || label);
exception when others then
  insert into results (result) values
    (case when not allowed and sqlerrm like '%already closed%' then 'PASS ' || label
          else 'FAIL ' || label || ': ' || sqlerrm end);
end $$;

insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000f1', 'money@test.invalid', 'Money admin', 'admin', true);
select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-4000-8000-0000000000f1', 'role', 'authenticated')::text, true);
set local role authenticated;

do $$
declare
  me uuid := '00000000-0000-4000-8000-0000000000f1';
  c uuid; con uuid; casg uuid;
begin
  insert into public.choirs (name, acronym, admin_id, leader_id, country, diocese, parish)
  values ('ZZ closing choir', 'ZZC', me, me, 'Testland', 'Test diocese', 'Closing parish')
  returning id into c;
  insert into public.choir_members (user_id, choir_id, registration_number, status, role)
  values (null, c, 'ZZ-C-1', 'active', 'choir');
  perform set_config('test.choir', c::text, true);

  insert into public.payments (choir_id, member_id, amount, type, method, description,
      currency, status, payment_date)
    select m.choir_id, m.id, 1000, 'other', 'cash', 'before closing', 'TZS', 'completed', (current_date - 1) + time '12:00'
    from public.choir_members m where m.choir_id = current_setting('test.choir')::uuid;

  con := public.create_contribution(c, 'parish', 'choirs', 'special', 'ZZ closing', '', null,
    current_date + 30, 'TZS', 1000, jsonb_build_array(jsonb_build_object('choir_id', c, 'amount', 1000)));
  select id into casg from public.contribution_choir_assignments where contribution_id = con;
  perform set_config('test.assignment', casg::text, true);

  perform public.close_cash_day(c, 'TZS', current_date - 1, 1000, null, 'choir');
end $$;

create or replace function pg_temp.old_payment() returns uuid language sql as
$$ select id from public.payments
   where choir_id = current_setting('test.choir')::uuid and description = 'before closing' $$;

select pg_temp.try('a payment cannot be dated into a closed day', false, $q$
  insert into public.payments (choir_id, member_id, amount, type, method, description,
      currency, status, payment_date)
    select m.choir_id, m.id, 500, 'other', 'cash', 'backdated', 'TZS', 'completed', (current_date - 1) + time '12:00'
    from public.choir_members m where m.choir_id = current_setting('test.choir')::uuid $q$);
select pg_temp.try('a payment of a closed day cannot be reversed', false,
  $q$ select public.reverse_payment(pg_temp.old_payment(), 'test') $q$);
select pg_temp.try('nor its amount changed', false,
  $q$ select public.correct_payment(pg_temp.old_payment(), 900, null, null, null, null, 'test') $q$);
select pg_temp.try('its method can still be corrected', true,
  $q$ select public.correct_payment(pg_temp.old_payment(), 1000, 'mobilePayment', null, null, null, 'test') $q$);
select pg_temp.try('a payment today is accepted', true, $q$
  insert into public.payments (choir_id, member_id, amount, type, method, description,
      currency, status, payment_date)
    select m.choir_id, m.id, 700, 'other', 'cash', 'today', 'TZS', 'completed', now()
    from public.choir_members m where m.choir_id = current_setting('test.choir')::uuid $q$);
select pg_temp.try('a choir payment cannot be dated into the choir''s closed day', false, $q$
  select public.record_choir_contribution_payment(current_setting('test.assignment')::uuid,
    100, 'cash', null, current_date - 1, null, '88888888-8888-4888-8888-888888888888', null) $q$);
select pg_temp.try('a choir payment today is accepted', true, $q$
  select public.record_choir_contribution_payment(current_setting('test.assignment')::uuid,
    100, 'cash', null, current_date, null, '99999999-9999-4999-8999-999999999999', null) $q$);

reset role;
select result from results order by n;

rollback;

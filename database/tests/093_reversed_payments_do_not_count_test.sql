-- Test for migration 093. Run it in the SQL Editor of a TEST project, after
-- running 093. One transaction, rolled back at the end.
-- The result is a table: every row should start with PASS.

begin;

create temporary table results (
  n int generated always as identity, result text
) on commit drop;
grant insert on results to public;

insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000f1', 'money@test.invalid', 'Money admin', 'admin', true);
select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-4000-8000-0000000000f1', 'role', 'authenticated')::text, true);
set local role authenticated;

do $$
declare
  me uuid := '00000000-0000-4000-8000-0000000000f1';
  c uuid; mem uuid; con uuid; asg uuid; casg uuid; pay uuid; cpay uuid; s numeric;
begin
  insert into public.choirs (name, acronym, admin_id, leader_id, country, diocese, parish)
  values ('ZZ test choir', 'ZZR', me, me, 'Testland', 'Test diocese', 'Test parish')
  returning id into c;
  insert into public.choir_members (user_id, choir_id, registration_number, status, role)
  values (null, c, 'ZZ-R-1', 'active', 'choir') returning id into mem;

  -- a member's payment
  con := public.create_contribution(
    c, 'choir', 'members', 'monthly', 'ZZ monthly', '', null, current_date + 30,
    'TZS', 5000, jsonb_build_array(jsonb_build_object('member_id', mem, 'amount', 5000)));
  select id into asg from public.contribution_assignments where contribution_id = con;
  insert into public.payments (choir_id, member_id, amount, type, method, description,
                               currency, status)
  values (c, mem, 5000, 'monthly', 'cash', 'wrong one', 'TZS', 'completed')
  returning id into pay;
  insert into public.payment_allocations (payment_id, assignment_id, amount, choir_id)
  values (pay, asg, 5000, c);
  perform public.reverse_payment(pay, 'test');

  -- Writing off lowers the amount due. Raising ZZ999 undoes it again.
  begin
    perform public.waive_obligation('member', asg, 1000, 'test');
    raise exception 'undo' using errcode = 'ZZ999';
  exception
    when sqlstate 'ZZ999' then
      insert into results (result) values ('PASS a debt can be written off after a reversal');
    when others then
      insert into results (result) values ('FAIL write-off after a reversal: ' || sqlerrm);
  end;

  begin
    insert into public.payments (choir_id, member_id, amount, type, method, description,
                                 currency, status)
    values (c, mem, 5000, 'monthly', 'cash', 'right one', 'TZS', 'completed')
    returning id into pay;
    insert into public.payment_allocations (payment_id, assignment_id, amount, choir_id)
    values (pay, asg, 5000, c);
    select paid into s from public.contribution_balances where assignment_id = asg;
    insert into results (result) values
      (case when s = 5000 then 'PASS ' else 'FAIL ' end || 'a replacement member payment counts');
  exception when others then
    insert into results (result) values ('FAIL replacement member payment: ' || sqlerrm);
  end;

  begin
    insert into public.payment_allocations (payment_id, assignment_id, amount, choir_id)
    values (pay, asg, 1, c);
    insert into results (result) values ('FAIL more than is owed was accepted');
  exception when numeric_value_out_of_range then
    insert into results (result) values ('PASS more than is owed is still refused');
  end;

  -- a choir's payment
  con := public.create_contribution(
    c, 'parish', 'choirs', 'special', 'ZZ choirs', '', null, current_date + 30,
    'TZS', 100000, jsonb_build_array(jsonb_build_object('choir_id', c, 'amount', 100000)));
  select id into casg from public.contribution_choir_assignments where contribution_id = con;
  perform public.record_choir_contribution_payment(casg, 100000, 'cash', null, current_date,
    null, '55555555-5555-4555-8555-555555555555', null);
  select id into cpay from public.choir_contribution_payments
    where request_id = '55555555-5555-4555-8555-555555555555';
  perform public.void_choir_contribution_payment(cpay, 'test');

  begin
    perform public.record_choir_contribution_payment(casg, 100000, 'cash', null, current_date,
      null, '66666666-6666-4666-8666-666666666666', null);
    select paid into s from public.choir_contribution_balances where assignment_id = casg;
    insert into results (result) values
      (case when s = 100000 then 'PASS ' else 'FAIL ' end || 'a replacement choir payment counts');
  exception when others then
    insert into results (result) values ('FAIL replacement choir payment: ' || sqlerrm);
  end;
end $$;

reset role;
select result from results order by n;

rollback;

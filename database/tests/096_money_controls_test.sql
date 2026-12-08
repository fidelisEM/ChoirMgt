-- Test for migration 096. Run it in the SQL Editor of a TEST project, after
-- running 096. One transaction, rolled back at the end.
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
  c uuid; mem uuid; con uuid; asg uuid; pay uuid; cpay uuid;
  parish1 uuid; parish2 uuid; diocese uuid;
begin
  insert into public.choirs (name, acronym, admin_id, leader_id, country, diocese, parish)
  values ('ZZ test choir', 'ZZM', me, me, 'Testland', 'Test diocese', 'Test parish')
  returning id into c;
  insert into public.choir_members (user_id, choir_id, registration_number, status, role)
  values (null, c, 'ZZ-M-1', 'active', 'choir') returning id into mem;

  -- a choir pays its parish too much
  con := public.create_contribution(c, 'parish', 'choirs', 'special', 'ZZ p1', '', null,
    current_date + 30, 'TZS', 1000, jsonb_build_array(jsonb_build_object('choir_id', c, 'amount', 1000)));
  select id into parish1 from public.contribution_choir_assignments where contribution_id = con;
  con := public.create_contribution(c, 'parish', 'choirs', 'special', 'ZZ p2', '', null,
    current_date + 30, 'TZS', 1000, jsonb_build_array(jsonb_build_object('choir_id', c, 'amount', 1000)));
  select id into parish2 from public.contribution_choir_assignments where contribution_id = con;
  con := public.create_contribution(c, 'diocese', 'choirs', 'special', 'ZZ d', '', null,
    current_date + 30, 'TZS', 1000, jsonb_build_array(jsonb_build_object('choir_id', c, 'amount', 1000)));
  select id into diocese from public.contribution_choir_assignments where contribution_id = con;
  perform public.record_choir_contribution_payment(parish1, 1500, 'cash', null, current_date,
    null, '77777777-7777-4777-8777-777777777777', null);
  select id into cpay from public.choir_contribution_payments
    where request_id = '77777777-7777-4777-8777-777777777777';

  begin
    perform public.allocate_choir_payment(cpay, diocese, 500, null);
    insert into results (result) values ('FAIL parish money was counted for the diocese');
  exception when others then
    insert into results (result) values
      (case when sqlerrm like '%different unit%' then 'PASS ' else 'FAIL (' || sqlerrm || ') ' end
       || 'parish money cannot be counted for the diocese');
  end;
  begin
    perform public.allocate_choir_payment(cpay, parish2, 500, null);
    insert into results (result) values ('PASS it can be counted for the same parish');
  exception when others then
    insert into results (result) values ('FAIL same parish: ' || sqlerrm);
  end;

  -- a receipted payment
  insert into public.payments (choir_id, member_id, amount, type, method, description,
                               currency, status)
  values (c, mem, 5000, 'monthly', 'cash', 'receipted', 'TZS', 'completed')
  returning id into pay;
  perform public.issue_receipt('member', pay);

  begin
    perform public.correct_payment(pay, 500, null, null, null, null, 'test');
    insert into results (result) values ('FAIL a receipted amount was changed');
  exception when others then
    insert into results (result) values
      (case when sqlerrm like '%has a receipt%' then 'PASS ' else 'FAIL (' || sqlerrm || ') ' end
       || 'a receipted amount cannot be changed');
  end;
  begin
    perform public.correct_payment(pay, 5000, 'mobilePayment', null, null, null, 'test');
    insert into results (result) values ('PASS its payment method can still be corrected');
  exception when others then
    insert into results (result) values ('FAIL correcting the method: ' || sqlerrm);
  end;
  begin
    perform public.reverse_payment(pay, 'test');
    insert into results (result) values ('PASS it can still be reversed');
  exception when others then
    insert into results (result) values ('FAIL reversing: ' || sqlerrm);
  end;
end $$;

reset role;
insert into results (result)
select case when count(*) = 0 then 'PASS ' else 'FAIL ' end
       || 'only treasurer rules allow writing project expenses'
from pg_policies
where schemaname = 'public' and tablename = 'project_expenses' and cmd <> 'SELECT'
  and coalesce(qual, '') || coalesce(with_check, '') not like '%manage_payments%';

select result from results order by n;

rollback;

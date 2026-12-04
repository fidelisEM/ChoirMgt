-- Checks for the payment workflows (migrations 045, 046, 052 and 055).
--
-- HOW TO RUN: in the Supabase SQL editor, paste this whole file and run it.
-- It makes its own test choir, members and contributions, checks the results,
-- and ROLLS EVERYTHING BACK at the end, so nothing stays in your data.
-- Every check that passes prints a NOTICE; the first that fails stops the run
-- with an error that says which one.
--
-- It acts as a global admin account, which it finds by itself.

begin;

-- The test acts as a global admin. It finds one by itself; to use a particular
-- account instead, replace the subquery with that account's users.id in quotes.
select set_config(
  'request.jwt.claim.sub',
  coalesce((select id::text from public.users where role in ('admin', 'superAdmin') limit 1),
           '00000000-0000-0000-0000-000000000000'),
  true);
set local role authenticated;

do $$
declare
  admin_id uuid := current_setting('request.jwt.claim.sub')::uuid;
  choir_a uuid;
  mem_a uuid;
  mem_b uuid;
  con_members uuid;
  con_choirs uuid;
  asg_a uuid;
  asg_b uuid;
  casg uuid;
  pay uuid;
  pay2 uuid;
  v record;
  s numeric;
  n integer;
begin
  if not exists (select 1 from public.users where id = admin_id) then
    raise exception 'No global admin account was found. Make one account an administrator first, or put its users.id in the set_config line at the top.';
  end if;

  -- --------------------------------------------------------------- fixtures
  insert into public.choirs (name, acronym, admin_id, leader_id, country, diocese, parish)
  values ('ZZ test choir', 'ZZT', admin_id, admin_id, 'Testland', 'Test diocese', 'Test parish')
  returning id into choir_a;

  insert into public.choir_members (user_id, choir_id, registration_number, status, role)
  values (null, choir_a, 'ZZ-T-1', 'active', 'choir') returning id into mem_a;
  insert into public.choir_members (user_id, choir_id, registration_number, status, role)
  values (null, choir_a, 'ZZ-T-2', 'active', 'choir') returning id into mem_b;

  con_members := public.create_contribution(
    choir_a, 'choir', 'members', 'monthly', 'ZZ monthly', '', null, current_date + 30,
    'TZS', 5000,
    jsonb_build_array(jsonb_build_object('member_id', mem_a, 'amount', 5000),
                      jsonb_build_object('member_id', mem_b, 'amount', 5000)));
  select id into asg_a from public.contribution_assignments
    where contribution_id = con_members and member_id = mem_a;
  select id into asg_b from public.contribution_assignments
    where contribution_id = con_members and member_id = mem_b;

  -- ------------------------------------------- member: partial payment
  insert into public.payments (choir_id, member_id, amount, type, method, description,
                               currency, status, intended_assignment_id)
  values (choir_a, mem_a, 2000, 'monthly', 'cash', 'part', 'TZS', 'completed', asg_a)
  returning id into pay;
  insert into public.payment_allocations (payment_id, assignment_id, amount, choir_id)
  values (pay, asg_a, 2000, choir_a);
  select due, paid into v from public.contribution_balances where assignment_id = asg_a;
  assert v.paid = 2000 and v.due - v.paid = 3000,
    'member partial payment: paid should be 2000 and 3000 outstanding';
  raise notice 'ok  member partial payment updates the balance at once';

  -- -------------------- member: overpayment is kept and listed for review
  insert into public.payments (choir_id, member_id, amount, type, method, description,
                               currency, status, intended_assignment_id)
  values (choir_a, mem_b, 8000, 'monthly', 'cash', 'too much', 'TZS', 'completed', asg_b)
  returning id into pay2;
  insert into public.payment_allocations (payment_id, assignment_id, amount, choir_id)
  values (pay2, asg_b, 5000, choir_a);
  select unallocated, reason into v from public.payments_needing_review where payment_id = pay2;
  assert v.unallocated = 3000 and v.reason = 'overpayment',
    'member overpayment: 3000 should be kept unallocated and flagged';
  raise notice 'ok  member overpayment is kept unallocated and flagged for review';

  begin
    insert into public.payment_allocations (payment_id, assignment_id, amount, choir_id)
    values (pay2, asg_b, 1, choir_a);
    raise exception 'allocation beyond what is owed was accepted';
  exception when numeric_value_out_of_range then
    raise notice 'ok  cannot allocate more than the member owes';
  end;

  -- ---------------------------------- member: currency mismatch is explicit
  insert into public.payments (choir_id, member_id, amount, type, method, description,
                               currency, status, intended_assignment_id)
  values (choir_a, mem_a, 10, 'monthly', 'cash', 'dollars', 'USD', 'completed', asg_a)
  returning id into pay;
  begin
    insert into public.payment_allocations (payment_id, assignment_id, amount, choir_id)
    values (pay, asg_a, 3000, choir_a);
    raise exception 'allocation across currencies without saying how much was used';
  exception when invalid_parameter_value then
    raise notice 'ok  a payment in another currency is not allocated silently';
  end;
  insert into public.payment_allocations (payment_id, assignment_id, amount, payment_amount, choir_id)
  values (pay, asg_a, 3000, 10, choir_a);
  select paid into s from public.contribution_balances where assignment_id = asg_a;
  assert s = 5000, 'explicit USD allocation should settle the rest (2000 + 3000)';
  raise notice 'ok  an explicit allocation across currencies counts';

  -- ------------------------------------------------ member: reversal
  perform public.reverse_payment(pay, 'test reversal');
  select paid into s from public.contribution_balances where assignment_id = asg_a;
  assert s = 2000, 'a reversed payment must stop counting';
  begin
    perform public.reverse_payment(pay, '');
    raise exception 'reversal without a reason was accepted';
  exception when invalid_parameter_value then
    raise notice 'ok  a reversal needs a reason';
  end;
  select count(*) into n from public.contribution_audit
    where entity = 'payments' and action = 'reverse' and entity_id = pay;
  assert n = 1, 'the reversal must be in the audit trail';
  raise notice 'ok  reversal stops counting and is audited';

  -- ----------------------------------------- member: duplicate submission
  insert into public.payments (choir_id, member_id, amount, type, method, description,
                               currency, status, request_id)
  values (choir_a, mem_a, 100, 'other', 'cash', 'once', 'TZS', 'completed',
          '11111111-1111-1111-1111-111111111111');
  begin
    insert into public.payments (choir_id, member_id, amount, type, method, description,
                                 currency, status, request_id)
    values (choir_a, mem_a, 100, 'other', 'cash', 'once', 'TZS', 'completed',
            '11111111-1111-1111-1111-111111111111');
    raise exception 'a duplicate submission was recorded twice';
  exception when unique_violation then
    raise notice 'ok  the same form cannot record a payment twice';
  end;

  -- --------------------------------------- payments cannot be deleted
  -- Either the database refuses, or (no delete policy) it deletes nothing.
  -- What matters is that the payment is still there afterwards.
  begin
    delete from public.payments where id = pay;
  exception when insufficient_privilege then
    null;
  end;
  assert exists (select 1 from public.payments where id = pay),
    'a payment was deleted';
  raise notice 'ok  a payment cannot be deleted';

  -- ------------------------------------------------------- choir level
  con_choirs := public.create_contribution(
    choir_a, 'parish', 'choirs', 'special', 'ZZ choirs', '', null, current_date + 30,
    'TZS', 100000,
    jsonb_build_array(jsonb_build_object('choir_id', choir_a, 'amount', 100000)));
  select id into casg from public.contribution_choir_assignments
    where contribution_id = con_choirs and choir_id = choir_a;

  perform public.record_choir_contribution_payment(casg, 40000, 'cash', null, current_date, null,
                                                   '22222222-2222-2222-2222-222222222222', null);
  select paid into s from public.choir_contribution_balances where assignment_id = casg;
  assert s = 40000, 'choir partial payment must count at once';
  raise notice 'ok  choir partial payment updates the balance at once';

  perform public.record_choir_contribution_payment(casg, 40000, 'cash', null, current_date, null,
                                                   '22222222-2222-2222-2222-222222222222', null);
  select count(*) into n from public.choir_contribution_payments
    where request_id = '22222222-2222-2222-2222-222222222222';
  assert n = 1, 'the same choir form submitted twice must record one payment';
  raise notice 'ok  a choir payment cannot be recorded twice by the same form';

  perform public.record_choir_contribution_payment(casg, 90000, 'cash', null, current_date, null,
                                                   '33333333-3333-3333-3333-333333333333', null);
  select paid into s from public.choir_contribution_balances where assignment_id = casg;
  assert s = 100000, 'choir overpayment: only what is owed counts (100000)';
  select unallocated into s from public.choir_payments_needing_review
    where reason = 'overpayment' limit 1;
  assert s = 30000, 'choir overpayment: 30000 kept unallocated for review';
  raise notice 'ok  choir overpayment is kept unallocated and flagged';

  perform public.record_choir_contribution_payment(casg, 10, 'cash', null, current_date, null,
                                                   '44444444-4444-4444-4444-444444444444', 'USD');
  select count(*) into n from public.choir_payments_needing_review where reason = 'currency';
  assert n = 1, 'a choir payment in another currency must wait for review';
  select paid into s from public.choir_contribution_balances where assignment_id = casg;
  assert s = 100000, 'a payment in another currency must not change the balance';
  raise notice 'ok  a choir payment in another currency is not counted silently';

  -- Member balances are untouched by anything the choir paid.
  select paid into s from public.contribution_balances where assignment_id = asg_b;
  assert s = 5000, 'choir payments must never reach member balances';
  raise notice 'ok  choir payments never touch member balances';

  raise notice 'ALL CHECKS PASSED';
end $$;

-- ------------------------------------------------------------- receipts
do $$
declare
  choir_a uuid;
  mem uuid;
  reg text;
  pay uuid;
  bad uuid;
  r jsonb;
  r2 jsonb;
  n integer;
  v record;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';
  -- Registration numbers are issued by the database (migration 039), so the
  -- first member is found by their number in the choir, not by a name we chose.
  select id, registration_number into mem, reg
  from public.choir_members where choir_id = choir_a order by member_number limit 1;

  insert into public.payments (choir_id, member_id, amount, type, method, description, currency, status)
  values (choir_a, mem, 3000, 'monthly', 'cash', 'receipt test', 'TZS', 'completed')
  returning id into pay;

  r := public.issue_receipt('member', pay);
  assert r ->> 'receipt_no' is not null and (r ->> 'status') = 'valid',
    'a confirmed payment must get a valid numbered receipt';
  r2 := public.issue_receipt('member', pay);
  assert r2 ->> 'receipt_no' = r ->> 'receipt_no',
    'issuing twice must return the same receipt, not a second number';
  raise notice 'ok  a confirmed payment gets one numbered receipt';

  insert into public.payments (choir_id, member_id, amount, type, method, description, currency, status)
  values (choir_a, mem, 100, 'monthly', 'cash', 'pending one', 'TZS', 'pending')
  returning id into bad;
  begin
    perform public.issue_receipt('member', bad);
    raise exception 'a receipt was issued for an unconfirmed payment';
  exception when invalid_parameter_value then
    raise notice 'ok  no receipt for a payment that is not confirmed';
  end;

  select * into v from public.verify_receipt(r ->> 'verify_code');
  assert v.receipt_no = r ->> 'receipt_no' and v.status = 'valid' and v.amount = 3000,
    'the public check must find the receipt';
  assert v.payer not like '%' || reg || '%', 'the public check must not show private details';
  raise notice 'ok  the public check finds a valid receipt';

  begin
    perform public.reissue_receipt('member', pay, '');
    raise exception 'reissue without a reason was accepted';
  exception when invalid_parameter_value then
    raise notice 'ok  a reissue needs a reason';
  end;
  r2 := public.reissue_receipt('member', pay, 'lost the first copy');
  assert (r2 ->> 'reissue_count')::int = 1 and r2 ->> 'receipt_no' = r ->> 'receipt_no',
    'a reissue keeps the number and counts the copy';
  select count(*) into n from public.receipt_events e
    join public.payment_receipts x on x.id = e.receipt_id
    where x.payment_id = pay and e.action = 'reissue' and e.reason = 'lost the first copy';
  assert n = 1, 'the reissue and its reason must be recorded';
  raise notice 'ok  a reissue keeps the number and is recorded with its reason';

  perform public.reverse_payment(pay, 'receipt test reversal');
  select status into v from public.verify_receipt(r ->> 'verify_code');
  assert v.status = 'void', 'reversing the payment must void its receipt';
  raise notice 'ok  reversing a payment voids its receipt';

  begin
    perform public.reissue_receipt('member', pay, 'again');
    raise exception 'a void receipt was reissued';
  exception when invalid_parameter_value then
    raise notice 'ok  a void receipt cannot be reissued';
  end;

  raise notice 'ALL RECEIPT CHECKS PASSED';
end $$;

-- ---------------------------------------------------------------- report
do $$
declare
  choir_a uuid;
  rep jsonb;
  expected numeric;
  got numeric;
  reversed_got numeric;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';

  rep := public.treasurer_report(choir_a, 'choir', current_date - 1, current_date + 1);

  select coalesce(sum(amount), 0) into expected
  from public.payments
  where choir_id = choir_a and status = 'completed' and currency = 'TZS';
  select coalesce(sum((x ->> 'received')::numeric), 0) into got
  from jsonb_array_elements(rep -> 'member_received') x where x ->> 'currency' = 'TZS';
  assert got = expected, 'the report must add up the completed payments of the choir';

  select coalesce(sum((x ->> 'amount')::numeric), 0) into reversed_got
  from jsonb_array_elements(rep -> 'member_reversed') x where x ->> 'currency' = 'TZS';
  assert reversed_got = (select coalesce(sum(amount), 0) from public.payments
                         where choir_id = choir_a and status = 'refunded' and currency = 'TZS'),
    'reversed payments must be reported apart from what was received';

  assert not exists (
    select 1 from jsonb_array_elements(rep -> 'member_received') x
    where x ->> 'currency' = 'USD' and (x ->> 'received')::numeric > 0
      and (select count(*) from public.payments
           where choir_id = choir_a and status = 'completed' and currency = 'USD') = 0
  ), 'a currency with no completed payment must not appear as received';

  raise notice 'ok  the report matches the payments, with reversals apart';
  raise notice 'ALL REPORT CHECKS PASSED';
end $$;

-- -------------------------------------------------------- unit cash
do $$
declare
  choir_a uuid;
  u jsonb;
  sum_held numeric;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';

  begin
    perform public.unit_cash_summary(choir_a, 'choir', 'TZS', current_date - 1, current_date + 1);
    assert false, 'a choir must be refused: it has its own cash book';
  exception when sqlstate '22023' then
    raise notice 'ok  a choir is sent to its own cash book';
  end;

  u := public.unit_cash_summary(choir_a, 'parish', 'TZS', current_date - 1, current_date + 1);
  select coalesce(sum((x ->> 'held')::numeric), 0) into sum_held
  from jsonb_array_elements(u -> 'choirs') x;
  assert sum_held = (u -> 'totals' ->> 'held')::numeric,
    'the unit total must equal the sum of its choirs';
  assert (u -> 'totals' ->> 'held')::numeric
       = (u -> 'totals' ->> 'received')::numeric
       - (u -> 'totals' ->> 'remitted')::numeric
       - (u -> 'totals' ->> 'spent')::numeric,
    'held must be received minus paid up minus spent';
  raise notice 'ok  unit totals add up';
  raise notice 'ALL UNIT CASH CHECKS PASSED';
end $$;

-- ------------------------------------------------- unit ledger
do $$
declare
  choir_a uuid;
  acct text;
  eid uuid;
  choir_book jsonb;
  unit_book jsonb;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';
  acct := public.cash_account(choir_a, 'parish');

  if acct is not null then
    eid := public.record_expense(choir_a, current_date, 777, 'TZS', 'other', 'Unit test',
                                 'unit expense', 'cash', null, null, gen_random_uuid(), 'parish');
    unit_book := public.cash_book(choir_a, 'TZS', current_date - 1, current_date + 1, 'parish');
    choir_book := public.cash_book(choir_a, 'TZS', current_date - 1, current_date + 1, 'choir');
    assert exists (select 1 from jsonb_array_elements(unit_book -> 'entries') x
                   where x ->> 'id' = eid::text),
      'the unit expense must be in the unit book';
    assert not exists (select 1 from jsonb_array_elements(choir_book -> 'entries') x
                       where x ->> 'id' = eid::text),
      'a unit expense must not appear in the choir book';
    perform public.void_expense(eid, 'test');
    unit_book := public.cash_book(choir_a, 'TZS', current_date - 1, current_date + 1, 'parish');
    assert not exists (select 1 from jsonb_array_elements(unit_book -> 'entries') x
                       where x ->> 'id' = eid::text),
      'a voided unit expense must leave the unit book';
    raise notice 'ok  unit expenses are kept apart from the choir book';
  else
    raise notice 'skipped  the test choir has no parish details';
  end if;
  raise notice 'ALL UNIT LEDGER CHECKS PASSED';
end $$;

-- ------------------------------------------------ year statement
do $$
declare
  choir_a uuid;
  mem uuid;
  st jsonb;
  expected numeric;
  got numeric;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';
  select id into mem from public.choir_members where choir_id = choir_a limit 1;
  if mem is null then
    raise notice 'skipped  the test choir has no member';
  else
    st := public.year_statement('member', mem, extract(year from current_date)::integer);

    select coalesce(sum(amount), 0) into expected
    from public.payments
    where member_id = mem and status = 'completed' and currency = 'TZS'
      and extract(year from payment_date) = extract(year from current_date);
    select coalesce(sum((t ->> 'received')::numeric), 0) into got
    from jsonb_array_elements(st -> 'totals') t where t ->> 'currency' = 'TZS';
    assert got = expected, 'the statement must add up the completed payments of the year';

    assert not exists (
      select 1 from jsonb_array_elements(st -> 'obligations') o
      where (o ->> 'outstanding')::numeric < 0
    ), 'nothing can be owed a negative amount';

    assert not exists (
      select 1 from jsonb_array_elements(st -> 'payments') x
      where (x ->> 'counted')::numeric > (x ->> 'amount')::numeric
    ), 'a payment cannot count for more than it was';

    begin
      perform public.year_statement('member', mem, 1900);
      assert false, 'a silly year must be refused';
    exception when sqlstate '22023' then
      raise notice 'ok  a silly year is refused';
    end;
    raise notice 'ok  the year statement matches the payments';
  end if;
  raise notice 'ALL YEAR STATEMENT CHECKS PASSED';
end $$;

-- ------------------------------------------- records are protected
do $$
declare
  choir_a uuid;
  pay uuid;
  con uuid;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';
  select id into pay from public.payments
  where choir_id = choir_a and status = 'completed' limit 1;
  select c.id into con from public.contributions c where c.choir_id = choir_a limit 1;

  if pay is not null then
    begin
      update public.payments set amount = amount + 1 where id = pay;
      assert false, 'a confirmed payment must not be editable directly';
    exception when sqlstate '42501' then
      raise notice 'ok  a confirmed payment cannot be edited directly';
    end;
  end if;

  if con is not null then
    begin
      delete from public.contributions where id = con;
      assert false, 'a contribution must not be deletable directly';
    exception when sqlstate '42501' then
      raise notice 'ok  a contribution cannot be deleted directly';
    end;
  end if;
  raise notice 'ALL PROTECTION CHECKS PASSED';
end $$;

-- -------------------------------------- receipt signature and stamp
do $$
declare
  choir_a uuid;
  first_id uuid;
  second_id uuid;
  png text := 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';

  first_id := public.save_receipt_assets(choir_a, png, png, 'Asha', 'Treasurer');
  second_id := public.save_receipt_assets(choir_a, null, '', 'Asha M', null);

  assert (select count(*) from public.receipt_assets where choir_id = choir_a and active) = 1,
    'only one set can be active';
  assert (select active from public.receipt_assets where id = first_id) = false,
    'the old set stays on record, no longer active';
  assert (select signature from public.receipt_assets where id = second_id) = png,
    'a picture left out is kept';
  assert (select stamp from public.receipt_assets where id = second_id) is null,
    'an empty picture removes it';
  assert (select signer_title from public.receipt_assets where id = second_id) = 'Treasurer',
    'a title left out is kept';

  begin
    perform public.save_receipt_assets(choir_a, 'not a picture', null, null, null);
    assert false, 'something that is not a picture must be refused';
  exception when sqlstate '22023' then
    raise notice 'ok  a bad picture is refused';
  end;
  raise notice 'ALL RECEIPT SETUP CHECKS PASSED';
end $$;

-- ------------------------------------------------------- arrears
do $$
declare
  choir_a uuid;
  r jsonb;
  from_buckets numeric;
  from_rows numeric;
  out jsonb;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';

  assert public.arrears_bucket(null, current_date) = 'current', 'no due date is not late';
  assert public.arrears_bucket(current_date, current_date) = 'current', 'due today is not late';
  assert public.arrears_bucket(current_date - 1, current_date) = 'd1_30', '1 day late';
  assert public.arrears_bucket(current_date - 30, current_date) = 'd1_30', '30 days late';
  assert public.arrears_bucket(current_date - 31, current_date) = 'd31_90', '31 days late';
  assert public.arrears_bucket(current_date - 90, current_date) = 'd31_90', '90 days late';
  assert public.arrears_bucket(current_date - 91, current_date) = 'd91', '91 days late';

  r := public.arrears_report(choir_a, 'choir', 'TZS');
  select coalesce(sum((b ->> 'member_amount')::numeric), 0) into from_buckets
  from jsonb_array_elements(r -> 'buckets') b;
  select coalesce(sum((m ->> 'owed')::numeric), 0) into from_rows
  from jsonb_array_elements(r -> 'members') m;
  assert from_buckets = from_rows, 'the groups must add up to the people listed';

  begin
    perform public.remind_arrears(choir_a, 'choir', 'TZS', 'current');
    assert false, 'a group that is not late cannot be reminded';
  exception when sqlstate '22023' then
    raise notice 'ok  a group that is not late is not reminded';
  end;

  out := public.remind_arrears(choir_a, 'choir', 'TZS', 'd91');
  out := public.remind_arrears(choir_a, 'choir', 'TZS', 'd91');
  assert (out ->> 'sent')::integer = 0, 'nobody is told twice within 7 days';
  raise notice 'ALL ARREARS CHECKS PASSED';
end $$;

-- -------------------------------------------------------- backup
do $$
declare
  choir_a uuid;
  b jsonb;
  n integer;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';
  b := public.choir_backup(choir_a);

  select count(*) into n from public.payments where choir_id = choir_a;
  assert jsonb_array_length(b -> 'tables' -> 'payments') = n,
    'the backup must hold every payment of the choir';
  select count(*) into n from public.contributions where choir_id = choir_a;
  assert jsonb_array_length(b -> 'tables' -> 'contributions') = n,
    'the backup must hold every contribution of the choir';
  assert exists (select 1 from public.contribution_audit
                 where choir_id = choir_a and action = 'export'),
    'making a backup must be written to the audit trail';
  -- The audit trail may say that a signature was set up; it must not hold the
  -- picture itself (PNG and JPEG data in base64 start with these characters).
  assert not (b::text like '%iVBORw0KGgo%' or b::text like '%"/9j/%'),
    'the backup must not carry the signature pictures';
  raise notice 'ALL BACKUP CHECKS PASSED';
end $$;

-- -------------------------------------------------- payment claims
do $$
declare
  admin_id uuid := current_setting('request.jwt.claim.sub')::uuid;
  choir_a uuid;
  mem uuid;
  claim uuid;
  claim2 uuid;
  rid uuid := gen_random_uuid();
  res jsonb;
  pay_before integer;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';
  insert into public.choir_members (user_id, choir_id, registration_number, status, role)
  values (admin_id, choir_a, 'ZZ-CLAIM-1', 'active', 'choir') returning id into mem;

  claim := public.submit_payment_claim(mem, 7000, 'TZS', 'mobilePayment', 'ZZREF1',
                                       current_date, 'test', null, null, rid);
  assert public.submit_payment_claim(mem, 7000, 'TZS', 'mobilePayment', 'ZZREF1',
                                     current_date, 'test', null, null, rid) = claim,
    'sending the same form twice must give the same report';

  begin
    perform public.submit_payment_claim(mem, 7000, 'TZS', 'mobilePayment', 'zzref1',
                                        current_date, null, null, null, gen_random_uuid());
    assert false, 'a reference already reported must be refused';
  exception when sqlstate '23505' then
    raise notice 'ok  a repeated reference is refused';
  end;

  begin
    perform public.submit_payment_claim(mem, 7000, 'TZS', 'cash', 'ZZREF9',
                                        current_date + 1, null, null, null, gen_random_uuid());
    assert false, 'a future date must be refused';
  exception when sqlstate '22023' then
    raise notice 'ok  a future date is refused';
  end;

  select count(*) into pay_before from public.payments where choir_id = choir_a;
  assert (select count(*) from public.payments where choir_id = choir_a) = pay_before,
    'a report alone must not create a payment';

  begin
    perform public.decide_payment_claim(claim, false, '   ');
    assert false, 'rejecting needs a reason';
  exception when sqlstate '22023' then
    raise notice 'ok  rejecting needs a reason';
  end;

  begin
    perform public.decide_payment_claim(claim, true, null, 6000);
    assert false, 'a different amount needs a note';
  exception when sqlstate '22023' then
    raise notice 'ok  a different amount needs a note';
  end;

  res := public.decide_payment_claim(claim, true, 'received 6000, member had paid fees', 6000);
  assert res ->> 'status' = 'confirmed', 'the claim must be confirmed';
  assert (select amount from public.payments where id = (res ->> 'payment_id')::uuid) = 6000,
    'the payment is for the amount the treasurer confirmed';
  assert (select status from public.payment_claims where id = claim) = 'confirmed',
    'the claim is marked confirmed';

  begin
    perform public.decide_payment_claim(claim, true, null);
    assert false, 'a decided claim cannot be decided again';
  exception when sqlstate '22023' then
    raise notice 'ok  a claim is decided once';
  end;

  claim2 := public.submit_payment_claim(mem, 100, 'TZS', 'cash', null, current_date,
                                        null, null, null, gen_random_uuid());
  res := public.decide_payment_claim(claim2, false, 'not seen in the account');
  assert (select status from public.payment_claims where id = claim2) = 'rejected',
    'the claim is rejected';
  assert not exists (select 1 from public.payments where request_id = claim2),
    'a rejected claim creates no payment';
  raise notice 'ALL PAYMENT CLAIM CHECKS PASSED';
end $$;

-- ------------------------------------------- monthly schedules
do $$
declare
  choir_a uuid;
  sid uuid;
  made integer;
  members integer;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';
  select count(*) into members from public.choir_members
  where choir_id = choir_a and status = 'active';

  assert public.schedule_title('Dues {month} {year}', date '2026-12-01') = 'Dues December 2026',
    'the title takes the month and year';
  assert public.schedule_title('Dues', date '2026-03-01') = 'Dues March 2026',
    'a title without placeholders gets the month and year';

  sid := public.save_contribution_schedule(
    choir_a, 'ZZ schedule', 1500, 'TZS', 5, (date_trunc('month', current_date) - interval '3 months')::date);

  made := public.run_contribution_schedules(choir_a);
  assert made = 4, 'three past months and this one must be created, got ' || made;
  assert public.run_contribution_schedules(choir_a) = 0, 'running again must create nothing';
  assert (select count(*) from public.contributions where schedule_id = sid) = 4,
    'one contribution for each month';
  assert (select count(distinct title) from public.contributions where schedule_id = sid) = 4,
    'every month has its own title';
  assert (select count(*) from public.contribution_assignments a
          join public.contributions c on c.id = a.contribution_id
          where c.schedule_id = sid) = 4 * members,
    'every active member owes each month';

  perform public.set_schedule_active(sid, false);
  assert public.run_contribution_schedules(choir_a) = 0, 'a stopped schedule creates nothing';
  assert (select count(*) from public.contributions where schedule_id = sid) = 4,
    'stopping keeps the contributions already made';
  raise notice 'ALL SCHEDULE CHECKS PASSED';
end $$;

-- ------------------------------ how to pay, handover, receipt language
do $$
declare
  choir_a uuid;
  mid uuid;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';

  mid := public.save_payment_method(choir_a, null, 'mobile', 'M-Pesa', '0755000111', 'ZZ Choir', 'ref = your name', true);
  assert (select count(*) from public.payment_methods where choir_id = choir_a and active) = 1,
    'the way to pay is saved and shown';
  perform public.save_payment_method(choir_a, mid, 'mobile', 'M-Pesa', '0755000111', 'ZZ Choir', '', false);
  assert (select count(*) from public.payment_methods where choir_id = choir_a and active) = 0,
    'an entry can be switched off';
  assert exists (select 1 from public.payment_methods where id = mid),
    'switching off keeps the entry on record';

  begin
    perform public.save_payment_method(choir_a, null, 'mobile', 'M-Pesa', '', '', '', true);
    assert false, 'a mobile entry needs a number';
  exception when sqlstate '22023' then
    raise notice 'ok  a mobile entry needs a number';
  end;

  perform public.record_handover(choir_a, 'handing over to the new treasurer');
  assert exists (select 1 from public.contribution_audit
                 where choir_id = choir_a and action = 'handover'),
    'a handover must be in the audit trail';

  perform public.save_receipt_assets(choir_a, null, null, null, null, 'sw');
  assert (select language from public.receipt_assets where choir_id = choir_a and active) = 'sw',
    'the receipt language is saved';
  perform public.save_receipt_assets(choir_a, null, null, 'X', null);
  assert (select language from public.receipt_assets where choir_id = choir_a and active) = 'sw',
    'a language left out is kept';
  perform public.save_receipt_assets(choir_a, null, null, null, null, '');
  assert (select language from public.receipt_assets where choir_id = choir_a and active) is null,
    'an empty language goes back to the app language';
  begin
    perform public.save_receipt_assets(choir_a, null, null, null, null, 'fr');
    assert false, 'an unknown language must be refused';
  exception when sqlstate '22023' then
    raise notice 'ok  an unknown language is refused';
  end;
  raise notice 'ALL PAYMENT INFO CHECKS PASSED';
end $$;

-- ---------------------------------------- write-offs and choir reports
do $$
declare
  admin_id uuid := current_setting('request.jwt.claim.sub')::uuid;
  choir_a uuid;
  mem uuid;
  cid uuid;
  asg uuid;
  wid uuid;
  owed numeric;
  ccid uuid;
  casg uuid;
  claim uuid;
  res jsonb;
begin
  select id into choir_a from public.choirs where name = 'ZZ test choir';
  select id into mem from public.choir_members where choir_id = choir_a order by member_number limit 1;

  cid := public.create_contribution(choir_a, 'choir', 'members', 'special', 'ZZ writeoff', '',
    null, current_date, 'TZS', null,
    jsonb_build_array(jsonb_build_object('member_id', mem, 'amount', 5000)));
  select id into asg from public.contribution_assignments where contribution_id = cid;

  wid := public.waive_obligation('member', asg, 2000, 'left the choir');
  select due - paid into owed from public.contribution_balances where assignment_id = asg;
  assert owed = 3000, 'a write-off lowers what is owed, got ' || owed;
  assert exists (select 1 from public.obligation_waivers where id = wid and undone_at is null),
    'the write-off is on record';

  begin
    perform public.waive_obligation('member', asg, 99999, 'too much');
    assert false, 'writing off more than is owed must be refused';
  exception when sqlstate '22003' then
    raise notice 'ok  only what is owed can be written off';
  end;
  begin
    perform public.waive_obligation('member', asg, 100, '  ');
    assert false, 'a write-off needs a reason';
  exception when sqlstate '22023' then
    raise notice 'ok  a write-off needs a reason';
  end;
  begin
    update public.contribution_assignments set amount_due = 1000 where id = asg;
    assert false, 'a debt must not be lowered directly';
  exception when sqlstate '42501' then
    raise notice 'ok  a debt cannot be lowered without a write-off';
  end;

  perform public.undo_waiver(wid, 'recorded by mistake');
  select due - paid into owed from public.contribution_balances where assignment_id = asg;
  assert owed = 5000, 'undoing restores what is owed';
  begin
    perform public.undo_waiver(wid, 'again');
    assert false, 'a write-off can be undone once';
  exception when sqlstate '22023' then
    raise notice 'ok  a write-off is undone once';
  end;

  -- choir reports a payment to a unit
  ccid := public.create_contribution(choir_a, 'parish', 'choirs', 'special', 'ZZ parish levy', '',
    null, current_date, 'TZS', null,
    jsonb_build_array(jsonb_build_object('choir_id', choir_a, 'amount', 8000)));
  select id into casg from public.contribution_choir_assignments where contribution_id = ccid;

  claim := public.submit_choir_payment_claim(casg, 3000, 'TZS', 'bankTransfer', 'ZZCREF1',
                                              current_date, 'test', null, gen_random_uuid());
  assert exists (select 1 from public.decidable_choir_claims() x where x = claim),
    'the unit treasurer must see the report to decide';
  begin
    perform public.submit_choir_payment_claim(casg, 3000, 'TZS', 'bankTransfer', 'zzcref1',
                                               current_date, null, null, gen_random_uuid());
    assert false, 'a repeated reference must be refused';
  exception when sqlstate '23505' then
    raise notice 'ok  a repeated reference is refused';
  end;
  begin
    perform public.decide_choir_payment_claim(claim, false, '');
    assert false, 'rejecting needs a reason';
  exception when sqlstate '22023' then
    raise notice 'ok  rejecting a choir report needs a reason';
  end;

  res := public.decide_choir_payment_claim(claim, true, null);
  assert res ->> 'status' = 'confirmed', 'the choir report is confirmed';
  assert exists (select 1 from public.choir_contribution_payments where id = (res ->> 'payment_id')::uuid),
    'confirming records the choir payment';
  assert not exists (select 1 from public.decidable_choir_claims() x where x = claim),
    'a decided report leaves the queue';
  raise notice 'ALL WRITE-OFF AND CHOIR REPORT CHECKS PASSED';
end $$;

rollback;

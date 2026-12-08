-- 096: Three money controls.
-- Needs migrations 055, 056, 081 and 093. Safe to run again. No data is changed.
--
-- 1. Only a treasurer records or voids project expenses. 027 also let anyone
--    who manages projects do it, and 081 did not remove that rule. They can
--    still see the spending.
-- 2. A choir's payment to one unit can no longer be counted towards what it
--    owes another.
-- 3. A payment with a valid receipt keeps its amount, currency and date, so the
--    receipt never changes under the same number. To fix one, reverse the
--    payment (the receipt becomes void) and record it again.

-- ------------------------------------------------------ 1. project expenses
drop policy if exists "Managers write expenses" on public.project_expenses;

-- ------------------------------------------------------ 2. own unit's money
create or replace function public.check_choir_payment_allocation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
  asg record;
  con record;
  used numeric;
begin
  select * into pay from public.choir_contribution_payments
    where id = new.payment_id for update;
  select * into asg from public.contribution_choir_assignments
    where id = new.assignment_id for update;
  if pay.id is null or asg.id is null then
    raise exception 'Payment or obligation not found' using errcode = '23503';
  end if;
  select * into con from public.contributions where id = asg.contribution_id;

  if pay.status <> 'completed' then
    raise exception 'Only a completed payment can be allocated' using errcode = '22023';
  end if;
  if pay.choir_id <> asg.choir_id then
    raise exception 'The payment is from a different choir' using errcode = '22023';
  end if;
  if con.status <> 'active' then
    raise exception 'This contribution is cancelled' using errcode = '22023';
  end if;
  -- The money stays with the unit that received it: it cannot be counted
  -- towards what is owed to a different one.
  if exists (
    select 1
    from public.contribution_choir_assignments a
    join public.contributions c on c.id = a.contribution_id
    where a.id = pay.assignment_id and c.scope_key is distinct from con.scope_key
  ) then
    raise exception 'This money was paid to a different unit' using errcode = '22023';
  end if;

  if pay.currency <> con.currency then
    if new.payment_amount is null or new.payment_amount <= 0 then
      raise exception 'The payment is in % and the contribution in %: say how much of the payment is used',
        pay.currency, con.currency using errcode = '22023';
    end if;
  else
    new.payment_amount := new.amount;
  end if;

  select coalesce(sum(payment_amount), 0) into used
  from public.choir_payment_allocations
  where payment_id = new.payment_id and id <> new.id;
  if used + new.payment_amount > pay.amount then
    raise exception 'The payment does not hold that much' using errcode = '22003';
  end if;

  -- A voided payment's allocations stay on record but no longer count.
  select coalesce(sum(al.amount), 0) into used
  from public.choir_payment_allocations al
  join public.choir_contribution_payments p on p.id = al.payment_id
  where al.assignment_id = new.assignment_id and al.id <> new.id
    and p.status = 'completed';
  if used + new.amount > asg.amount_due then
    raise exception 'That is more than the choir owes' using errcode = '22003';
  end if;

  new.choir_id := asg.choir_id;
  new.allocated_by := coalesce(new.allocated_by, auth.uid());
  return new;
end;
$$;

-- ---------------------------------------------------- 3. receipted payments
create or replace function public.guard_receipted_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  o jsonb := to_jsonb(old);
  n jsonb := to_jsonb(new);
  -- The two payment tables name the date differently.
  day text := case when tg_table_name = 'payments' then 'payment_date' else 'paid_on' end;
begin
  if ((o -> 'amount') is distinct from (n -> 'amount')
      or (o -> 'currency') is distinct from (n -> 'currency')
      or left(o ->> day, 10) is distinct from left(n ->> day, 10))
     and exists (
       select 1 from public.payment_receipts r
       where r.status = 'valid'
         and (r.payment_id = old.id or r.choir_payment_id = old.id)
     ) then
    raise exception 'This payment has a receipt. Reverse it and record it again.'
      using errcode = '22023';
  end if;
  return new;
end;
$$;
revoke all on function public.guard_receipted_payment() from public, anon, authenticated;

drop trigger if exists payments_guard_receipted on public.payments;
create trigger payments_guard_receipted
  before update on public.payments
  for each row execute function public.guard_receipted_payment();

drop trigger if exists choir_payments_guard_receipted on public.choir_contribution_payments;
create trigger choir_payments_guard_receipted
  before update on public.choir_contribution_payments
  for each row execute function public.guard_receipted_payment();

notify pgrst, 'reload schema';

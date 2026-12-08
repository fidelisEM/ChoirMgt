-- 093: A reversed or voided payment no longer blocks its replacement.
-- Needs migrations 045 and 055. Safe to run again. No data is changed.
--
-- Balances already ignored reversed payments, but the checks made when money
-- is counted towards an obligation (and when an amount due is lowered) still
-- added up their allocations, so the replacement was refused as "more than is
-- owed".

create or replace function public.check_payment_allocation()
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
  select * into pay from public.payments where id = new.payment_id for update;
  select * into asg from public.contribution_assignments
    where id = new.assignment_id for update;
  if pay.id is null or asg.id is null then
    raise exception 'Payment or contribution not found' using errcode = '23503';
  end if;
  select * into con from public.contributions where id = asg.contribution_id;

  if pay.status is distinct from 'completed' then
    raise exception 'Only a completed payment can be allocated' using errcode = '22023';
  end if;
  if pay.choir_id is distinct from asg.choir_id
     or pay.member_id is distinct from asg.member_id then
    raise exception 'The payment belongs to a different member' using errcode = '22023';
  end if;
  if con.status <> 'active' then
    raise exception 'This contribution is cancelled' using errcode = '22023';
  end if;

  -- Same currency: what counts is what is taken from the payment. Different
  -- currency: never converted silently; the person must say how much of the
  -- payment is used (payment_amount) and what it counts as (amount).
  if pay.currency is distinct from con.currency then
    if new.payment_amount is null or new.payment_amount <= 0 then
      raise exception 'The payment is in % and the contribution in %: say how much of the payment is used',
        pay.currency, con.currency using errcode = '22023';
    end if;
  else
    new.payment_amount := new.amount;
  end if;

  select coalesce(sum(coalesce(payment_amount, amount)), 0) into used
  from public.payment_allocations
  where payment_id = new.payment_id and id <> new.id;
  if used + new.payment_amount > pay.amount then
    raise exception 'The payment does not hold that much' using errcode = '22003';
  end if;

  -- A reversed payment's allocations stay on record but no longer count.
  select coalesce(sum(al.amount), 0) into used
  from public.payment_allocations al
  join public.payments p on p.id = al.payment_id
  where al.assignment_id = new.assignment_id and al.id <> new.id
    and p.status = 'completed';
  if used + new.amount > asg.amount_due then
    raise exception 'That is more than the member owes' using errcode = '22003';
  end if;

  new.choir_id := asg.choir_id;
  new.allocated_by := coalesce(new.allocated_by, auth.uid());
  return new;
end;
$$;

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

create or replace function public.check_assignment_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  paid numeric;
begin
  if new.contribution_id <> old.contribution_id
     or new.member_id <> old.member_id
     or new.choir_id <> old.choir_id then
    raise exception 'An assignment cannot be moved' using errcode = '22023';
  end if;
  select coalesce(sum(al.amount), 0) into paid
  from public.payment_allocations al
  join public.payments p on p.id = al.payment_id
  where al.assignment_id = new.id and p.status = 'completed';
  if new.amount_due < paid then
    raise exception 'The amount due cannot be less than what is already paid'
      using errcode = '22003';
  end if;
  return new;
end;
$$;

notify pgrst, 'reload schema';

-- 055: payment workflows for contributions.
-- Needs migrations 045, 046 and 052.
--
-- Member payments (table `payments`) and choir payments (table
-- `choir_contribution_payments`) stay two separate kinds of transaction. A
-- choir payment is never spread over its members.
--
--   * A payment is money received. An allocation says how much of it counts
--     towards one obligation. Paid = valid allocations; Outstanding = due -
--     paid. Reversed (refunded / voided) payments stop counting at once.
--   * An amount that was not needed (an overpayment) or that was paid in
--     another currency is KEPT, unallocated, and listed for review until
--     someone allocates it or marks it reviewed. Nothing is discarded.
--   * Different currencies are never converted silently: the person
--     allocating says how much of the payment is used and what it counts as.
--   * A payment can be recorded once: a request id makes a second submission
--     of the same form return the first payment.
--   * Payments are never deleted. Reversals, corrections, reallocations and
--     removing an allocation need permission and a reason, and are written to
--     the audit trail.

-- ----------------------------------------------------------------- helpers
create or replace function public.write_contribution_audit(
  p_choir uuid, p_action text, p_entity text, p_entity_id uuid, p_details jsonb
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.contribution_audit (choir_id, actor, action, entity, entity_id, details)
  values (p_choir, auth.uid(), p_action, p_entity, p_entity_id,
          coalesce(p_details, '{}'::jsonb));
$$;

revoke all on function public.write_contribution_audit(uuid, text, text, uuid, jsonb) from public;

-- May the signed-in person manage payments of this choir (their own choir, or
-- a choir inside the unit of a wider Treasurer role)?
create or replace function public.payment_authority(p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null
     and (public.choir_can(p_choir, 'manage_payments')
          or public.treasury_reaches_choir(p_choir));
$$;

revoke all on function public.payment_authority(uuid) from public;
grant execute on function public.payment_authority(uuid) to authenticated;

-- ----------------------------------------------------- member payments table
alter table public.payments
  add column if not exists request_id uuid,
  add column if not exists intended_assignment_id uuid
    references public.contribution_assignments(id) on delete set null,
  add column if not exists reversed_at timestamptz,
  add column if not exists reversed_by uuid references public.users(id) on delete set null,
  add column if not exists reversal_reason text,
  add column if not exists reviewed_at timestamptz,
  add column if not exists reviewed_by uuid references public.users(id) on delete set null,
  add column if not exists review_note text;

create unique index if not exists payments_request_id_key
  on public.payments (request_id) where request_id is not null;

-- Payments are not deleted by anyone through the app; they are reversed.
-- (Deleting a whole choir still removes its payments.)
drop policy if exists "Choir staff can delete payments" on public.payments;
drop policy if exists "Role holders delete payments" on public.payments;

create or replace function public.payments_no_direct_delete()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if pg_trigger_depth() = 1 then
    raise exception 'A payment cannot be deleted. Reverse it instead, with a reason.'
      using errcode = '42501';
  end if;
  return old;
end;
$$;

drop trigger if exists payments_no_direct_delete on public.payments;
create trigger payments_no_direct_delete
  before delete on public.payments
  for each row execute function public.payments_no_direct_delete();

drop trigger if exists payments_audit on public.payments;
create trigger payments_audit
  after insert or update or delete on public.payments
  for each row execute function public.audit_contribution_change();

-- ---------------------------- member allocations: explicit currency handling
alter table public.payment_allocations
  add column if not exists payment_amount numeric(14, 2);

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

  select coalesce(sum(amount), 0) into used
  from public.payment_allocations
  where assignment_id = new.assignment_id and id <> new.id;
  if used + new.amount > asg.amount_due then
    raise exception 'That is more than the member owes' using errcode = '22003';
  end if;

  new.choir_id := asg.choir_id;
  new.allocated_by := coalesce(new.allocated_by, auth.uid());
  return new;
end;
$$;

-- Removing or moving an allocation needs a reason, so the app uses these.
drop policy if exists "allocations remove" on public.payment_allocations;

create or replace function public.unallocate_payment(p_allocation uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  al record;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into al from public.payment_allocations where id = p_allocation;
  if al.id is null then
    raise exception 'Allocation not found' using errcode = 'P0002';
  end if;
  if not public.assignment_authority(al.assignment_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  delete from public.payment_allocations where id = p_allocation;
  perform public.write_contribution_audit(
    al.choir_id, 'unallocate', 'payment_allocations', al.id,
    jsonb_build_object('reason', trim(p_reason), 'amount', al.amount,
                       'payment_id', al.payment_id)
  );
end;
$$;

-- Moves part or all of an allocation to another obligation of the same member.
-- p_payment_amount is how much of the payment moves; p_amount is what it counts
-- as there (the same when the currency is the same).
create or replace function public.reallocate_payment(
  p_allocation uuid, p_to_assignment uuid,
  p_amount numeric, p_payment_amount numeric, p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  al record;
  used_old numeric;
  left_old numeric;
  new_amount_old numeric;
  new_id uuid;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into al from public.payment_allocations where id = p_allocation for update;
  if al.id is null then
    raise exception 'Allocation not found' using errcode = 'P0002';
  end if;
  if not public.assignment_authority(al.assignment_id)
     or not public.assignment_authority(p_to_assignment) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  used_old := coalesce(al.payment_amount, al.amount);
  if p_payment_amount is null or p_payment_amount <= 0 or p_payment_amount > used_old then
    raise exception 'Choose an amount that is part of this allocation' using errcode = '22003';
  end if;

  left_old := used_old - p_payment_amount;
  if left_old <= 0 then
    delete from public.payment_allocations where id = al.id;
  else
    new_amount_old := round(al.amount * left_old / used_old, 2);
    update public.payment_allocations
    set amount = new_amount_old, payment_amount = left_old
    where id = al.id;
  end if;

  insert into public.payment_allocations (payment_id, assignment_id, choir_id, amount, payment_amount)
  values (al.payment_id, p_to_assignment, al.choir_id, p_amount, p_payment_amount)
  returning id into new_id;

  perform public.write_contribution_audit(
    al.choir_id, 'reallocate', 'payment_allocations', new_id,
    jsonb_build_object('reason', trim(p_reason), 'from_assignment', al.assignment_id,
                       'to_assignment', p_to_assignment, 'amount', p_amount,
                       'payment_amount', p_payment_amount, 'payment_id', al.payment_id)
  );
  return new_id;
end;
$$;

-- --------------------------------------------- member payment: reverse, correct
create or replace function public.reverse_payment(p_payment uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into pay from public.payments where id = p_payment for update;
  if pay.id is null then
    raise exception 'Payment not found' using errcode = 'P0002';
  end if;
  if not public.payment_authority(pay.choir_id) then
    raise exception 'Not allowed to reverse payments of this choir' using errcode = '42501';
  end if;
  if pay.status = 'refunded' then
    raise exception 'This payment is already reversed' using errcode = '22023';
  end if;

  -- Its allocations stay on record but stop counting, because balances only
  -- count allocations of completed payments.
  update public.payments
  set status = 'refunded', reversed_at = now(), reversed_by = auth.uid(),
      reversal_reason = trim(p_reason)
  where id = p_payment;

  perform public.write_contribution_audit(
    pay.choir_id, 'reverse', 'payments', pay.id,
    jsonb_build_object('reason', trim(p_reason), 'amount', pay.amount,
                       'currency', pay.currency)
  );
end;
$$;

create or replace function public.correct_payment(
  p_payment uuid, p_amount numeric, p_method text, p_reference text,
  p_paid_on timestamptz, p_notes text, p_reason text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
  used numeric;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into pay from public.payments where id = p_payment for update;
  if pay.id is null then
    raise exception 'Payment not found' using errcode = 'P0002';
  end if;
  if not public.payment_authority(pay.choir_id) then
    raise exception 'Not allowed to correct payments of this choir' using errcode = '42501';
  end if;
  if pay.status <> 'completed' then
    raise exception 'Only a completed payment can be corrected' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount' using errcode = '22023';
  end if;

  select coalesce(sum(coalesce(payment_amount, amount)), 0) into used
  from public.payment_allocations where payment_id = p_payment;
  if p_amount < used then
    raise exception 'Part of this payment (%) is already counted towards contributions: move or remove that first',
      used using errcode = '22003';
  end if;

  update public.payments
  set amount = p_amount,
      method = coalesce(nullif(p_method, ''), method),
      reference = case when p_reference is null then reference else nullif(trim(p_reference), '') end,
      payment_date = coalesce(p_paid_on, payment_date),
      notes = case when p_notes is null then notes else nullif(trim(p_notes), '') end
  where id = p_payment;

  perform public.write_contribution_audit(
    pay.choir_id, 'correct', 'payments', pay.id,
    jsonb_build_object('reason', trim(p_reason), 'old_amount', pay.amount,
                       'new_amount', p_amount)
  );
end;
$$;

-- ------------------------------------------------------- needing review
create or replace function public.resolve_payment_review(p_payment uuid, p_note text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
begin
  if coalesce(trim(p_note), '') = '' then
    raise exception 'Say what was decided' using errcode = '22023';
  end if;
  select * into pay from public.payments where id = p_payment;
  if pay.id is null or not public.payment_authority(pay.choir_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  update public.payments
  set reviewed_at = now(), reviewed_by = auth.uid(), review_note = trim(p_note)
  where id = p_payment;
  perform public.write_contribution_audit(
    pay.choir_id, 'review', 'payments', pay.id,
    jsonb_build_object('note', trim(p_note))
  );
end;
$$;

-- Payments recorded for a contribution that still have money not counted
-- towards anything: an overpayment, or a payment in another currency. A
-- donation or an unrelated payment is not here: those were never meant for a
-- contribution.
create or replace view public.payments_needing_review
with (security_invoker = true) as
select
  p.id as payment_id,
  p.choir_id,
  p.member_id,
  p.amount,
  p.currency,
  p.payment_date,
  p.intended_assignment_id,
  c.title as contribution_title,
  c.currency as contribution_currency,
  p.amount - coalesce((
    select sum(coalesce(pa.payment_amount, pa.amount))
    from public.payment_allocations pa where pa.payment_id = p.id
  ), 0) as unallocated,
  case when p.currency <> c.currency then 'currency' else 'overpayment' end as reason
from public.payments p
join public.contribution_assignments a on a.id = p.intended_assignment_id
join public.contributions c on c.id = a.contribution_id
where p.status = 'completed'
  and p.reviewed_at is null
  and p.amount - coalesce((
    select sum(coalesce(pa.payment_amount, pa.amount))
    from public.payment_allocations pa where pa.payment_id = p.id
  ), 0) > 0;

grant select on public.payments_needing_review to authenticated;

-- ------------------------------------------------------ choir payments
alter table public.choir_contribution_payments
  alter column assignment_id drop not null;

alter table public.choir_contribution_payments
  add column if not exists currency text,
  add column if not exists request_id uuid,
  add column if not exists reversed_at timestamptz,
  add column if not exists reversed_by uuid references public.users(id) on delete set null,
  add column if not exists reversal_reason text,
  add column if not exists reviewed_at timestamptz,
  add column if not exists reviewed_by uuid references public.users(id) on delete set null,
  add column if not exists review_note text;

update public.choir_contribution_payments p
set currency = c.currency
from public.contribution_choir_assignments a
join public.contributions c on c.id = a.contribution_id
where p.assignment_id = a.id and p.currency is null;

update public.choir_contribution_payments set currency = 'TZS' where currency is null;
alter table public.choir_contribution_payments
  alter column currency set default 'TZS',
  alter column currency set not null;

create unique index if not exists choir_payments_request_id_key
  on public.choir_contribution_payments (request_id) where request_id is not null;

create table if not exists public.choir_payment_allocations (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null
    references public.choir_contribution_payments(id) on delete cascade,
  assignment_id uuid not null
    references public.contribution_choir_assignments(id) on delete cascade,
  choir_id uuid not null references public.choirs(id) on delete cascade,
  amount numeric(14, 2) not null check (amount > 0),
  payment_amount numeric(14, 2) not null check (payment_amount > 0),
  allocated_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists choir_payment_allocations_payment_idx
  on public.choir_payment_allocations (payment_id);
create index if not exists choir_payment_allocations_assignment_idx
  on public.choir_payment_allocations (assignment_id);

-- What was recorded before this migration was counted fully towards its
-- obligation; it keeps counting the same.
insert into public.choir_payment_allocations
  (payment_id, assignment_id, choir_id, amount, payment_amount)
select p.id, p.assignment_id, p.choir_id, p.amount, p.amount
from public.choir_contribution_payments p
where p.status = 'completed' and p.assignment_id is not null
  and not exists (
    select 1 from public.choir_payment_allocations x where x.payment_id = p.id
  );

alter table public.choir_payment_allocations enable row level security;

drop policy if exists "choir allocations read" on public.choir_payment_allocations;
create policy "choir allocations read" on public.choir_payment_allocations
  for select using (
    public.choir_can(choir_id, 'manage_payments')
    or exists (
      select 1 from public.contribution_choir_assignments a
      where a.id = choir_payment_allocations.assignment_id
        and public.contribution_authority(a.contribution_id)
    )
  );

drop policy if exists "choir payments read" on public.choir_contribution_payments;
create policy "choir payments read" on public.choir_contribution_payments
  for select using (
    public.choir_can(choir_id, 'manage_payments')
    or exists (
      select 1 from public.contribution_choir_assignments a
      where a.id = choir_contribution_payments.assignment_id
        and public.contribution_authority(a.contribution_id)
    )
  );

grant select on public.choir_payment_allocations to authenticated;

drop trigger if exists choir_payment_allocations_audit on public.choir_payment_allocations;
create trigger choir_payment_allocations_audit
  after insert or update or delete on public.choir_payment_allocations
  for each row execute function public.audit_contribution_change();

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

  select coalesce(sum(amount), 0) into used
  from public.choir_payment_allocations
  where assignment_id = new.assignment_id and id <> new.id;
  if used + new.amount > asg.amount_due then
    raise exception 'That is more than the choir owes' using errcode = '22003';
  end if;

  new.choir_id := asg.choir_id;
  new.allocated_by := coalesce(new.allocated_by, auth.uid());
  return new;
end;
$$;

drop trigger if exists choir_payment_allocations_check on public.choir_payment_allocations;
create trigger choir_payment_allocations_check
  before insert or update on public.choir_payment_allocations
  for each row execute function public.check_choir_payment_allocation();

-- What is owed cannot drop below what has been counted towards it.
create or replace function public.check_choir_assignment_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  paid numeric;
begin
  if new.contribution_id <> old.contribution_id or new.choir_id <> old.choir_id then
    raise exception 'An assignment cannot be moved' using errcode = '22023';
  end if;
  select coalesce(sum(al.amount), 0) into paid
  from public.choir_payment_allocations al
  join public.choir_contribution_payments p on p.id = al.payment_id
  where al.assignment_id = new.id and p.status = 'completed';
  if new.amount_due < paid then
    raise exception 'The amount due cannot be less than what is already paid'
      using errcode = '22003';
  end if;
  return new;
end;
$$;

create or replace view public.choir_contribution_balances
with (security_invoker = true) as
select
  a.id as assignment_id,
  a.contribution_id,
  a.choir_id,
  ch.name as choir_name,
  c.kind,
  c.title,
  c.period_start,
  c.due_date,
  c.currency,
  c.status as contribution_status,
  a.amount_due as due,
  coalesce((
    select sum(al.amount)
    from public.choir_payment_allocations al
    join public.choir_contribution_payments p on p.id = al.payment_id
    where al.assignment_id = a.id and p.status = 'completed'
  ), 0) as paid,
  c.scope_level
from public.contribution_choir_assignments a
join public.contributions c on c.id = a.contribution_id
join public.choirs ch on ch.id = a.choir_id;

grant select on public.choir_contribution_balances to authenticated;

create or replace view public.choir_payments_needing_review
with (security_invoker = true) as
select
  p.id as payment_id,
  p.choir_id,
  ch.name as choir_name,
  p.amount,
  p.currency,
  p.paid_on,
  p.assignment_id as intended_assignment_id,
  c.title as contribution_title,
  c.currency as contribution_currency,
  p.amount - coalesce((
    select sum(al.payment_amount)
    from public.choir_payment_allocations al where al.payment_id = p.id
  ), 0) as unallocated,
  case when p.currency <> c.currency then 'currency' else 'overpayment' end as reason
from public.choir_contribution_payments p
join public.contribution_choir_assignments a on a.id = p.assignment_id
join public.contributions c on c.id = a.contribution_id
join public.choirs ch on ch.id = p.choir_id
where p.status = 'completed'
  and p.reviewed_at is null
  and p.amount - coalesce((
    select sum(al.payment_amount)
    from public.choir_payment_allocations al where al.payment_id = p.id
  ), 0) > 0;

grant select on public.choir_payments_needing_review to authenticated;

-- Records money a choir paid. It is counted towards the obligation it was
-- recorded for, as far as that is still owed and in the same currency. Any
-- rest stays unallocated and shows for review. Sending the same request id
-- again returns the first payment instead of recording a second.
drop function if exists public.record_choir_contribution_payment(uuid, numeric, text, text, date, text);

create or replace function public.record_choir_contribution_payment(
  p_assignment uuid,
  p_amount numeric,
  p_method text,
  p_reference text,
  p_paid_on date,
  p_notes text,
  p_request_id uuid default null,
  p_currency text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  asg record;
  con record;
  existing uuid;
  pid uuid;
  cur text;
  already numeric;
  use_amount numeric;
begin
  if p_request_id is not null then
    select id into existing from public.choir_contribution_payments
    where request_id = p_request_id;
    if existing is not null then
      return existing;
    end if;
  end if;

  select * into asg from public.contribution_choir_assignments
    where id = p_assignment for update;
  if asg.id is null then
    raise exception 'Obligation not found' using errcode = '23503';
  end if;
  select * into con from public.contributions where id = asg.contribution_id;
  if not public.contribution_authority(con.id) then
    raise exception 'Not allowed to record payments for this contribution'
      using errcode = '42501';
  end if;
  if con.status <> 'active' then
    raise exception 'This contribution is cancelled' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount' using errcode = '22023';
  end if;

  cur := coalesce(nullif(trim(p_currency), ''), con.currency);

  insert into public.choir_contribution_payments (
    assignment_id, choir_id, amount, currency, method, reference, notes,
    paid_on, recorded_by, request_id
  ) values (
    asg.id, asg.choir_id, p_amount, cur, coalesce(nullif(p_method, ''), 'cash'),
    nullif(trim(p_reference), ''), nullif(trim(p_notes), ''),
    coalesce(p_paid_on, current_date), auth.uid(), p_request_id
  ) returning id into pid;

  -- Counted straight away, only in the obligation's own currency, only up to
  -- what is still owed. Nothing is converted.
  if cur = con.currency then
    select coalesce(sum(al.amount), 0) into already
    from public.choir_payment_allocations al
    join public.choir_contribution_payments p on p.id = al.payment_id
    where al.assignment_id = asg.id and p.status = 'completed' and p.id <> pid;
    use_amount := least(p_amount, greatest(asg.amount_due - already, 0));
    if use_amount > 0 then
      insert into public.choir_payment_allocations
        (payment_id, assignment_id, choir_id, amount, payment_amount)
      values (pid, asg.id, asg.choir_id, use_amount, use_amount);
    end if;
  end if;
  return pid;
end;
$$;

create or replace function public.allocate_choir_payment(
  p_payment uuid, p_assignment uuid, p_amount numeric, p_payment_amount numeric
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  asg record;
  new_id uuid;
begin
  select * into asg from public.contribution_choir_assignments where id = p_assignment;
  if asg.id is null or not public.contribution_authority(asg.contribution_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  insert into public.choir_payment_allocations
    (payment_id, assignment_id, choir_id, amount, payment_amount)
  values (p_payment, p_assignment, asg.choir_id, p_amount, p_payment_amount)
  returning id into new_id;
  return new_id;
end;
$$;

create or replace function public.unallocate_choir_payment(p_allocation uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  al record;
  asg record;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into al from public.choir_payment_allocations where id = p_allocation;
  if al.id is null then
    raise exception 'Allocation not found' using errcode = 'P0002';
  end if;
  select * into asg from public.contribution_choir_assignments where id = al.assignment_id;
  if not public.contribution_authority(asg.contribution_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  delete from public.choir_payment_allocations where id = p_allocation;
  perform public.write_contribution_audit(
    al.choir_id, 'unallocate', 'choir_payment_allocations', al.id,
    jsonb_build_object('reason', trim(p_reason), 'amount', al.amount,
                       'payment_id', al.payment_id)
  );
end;
$$;

create or replace function public.reallocate_choir_payment(
  p_allocation uuid, p_to_assignment uuid,
  p_amount numeric, p_payment_amount numeric, p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  al record;
  asg_from record;
  asg_to record;
  left_old numeric;
  new_id uuid;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into al from public.choir_payment_allocations where id = p_allocation for update;
  if al.id is null then
    raise exception 'Allocation not found' using errcode = 'P0002';
  end if;
  select * into asg_from from public.contribution_choir_assignments where id = al.assignment_id;
  select * into asg_to from public.contribution_choir_assignments where id = p_to_assignment;
  if asg_to.id is null
     or not public.contribution_authority(asg_from.contribution_id)
     or not public.contribution_authority(asg_to.contribution_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if p_payment_amount is null or p_payment_amount <= 0 or p_payment_amount > al.payment_amount then
    raise exception 'Choose an amount that is part of this allocation' using errcode = '22003';
  end if;

  left_old := al.payment_amount - p_payment_amount;
  if left_old <= 0 then
    delete from public.choir_payment_allocations where id = al.id;
  else
    update public.choir_payment_allocations
    set amount = round(al.amount * left_old / al.payment_amount, 2),
        payment_amount = left_old
    where id = al.id;
  end if;

  insert into public.choir_payment_allocations
    (payment_id, assignment_id, choir_id, amount, payment_amount)
  values (al.payment_id, p_to_assignment, asg_to.choir_id, p_amount, p_payment_amount)
  returning id into new_id;

  perform public.write_contribution_audit(
    al.choir_id, 'reallocate', 'choir_payment_allocations', new_id,
    jsonb_build_object('reason', trim(p_reason), 'from_assignment', al.assignment_id,
                       'to_assignment', p_to_assignment, 'amount', p_amount,
                       'payment_amount', p_payment_amount, 'payment_id', al.payment_id)
  );
  return new_id;
end;
$$;

drop function if exists public.void_choir_contribution_payment(uuid);

create or replace function public.void_choir_contribution_payment(p_payment uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
  asg record;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into pay from public.choir_contribution_payments where id = p_payment for update;
  if pay.id is null then
    raise exception 'Payment not found' using errcode = 'P0002';
  end if;
  select * into asg from public.contribution_choir_assignments where id = pay.assignment_id;
  if not (public.choir_can(pay.choir_id, 'manage_payments')
          or (asg.id is not null and public.contribution_authority(asg.contribution_id))) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if pay.status = 'voided' then
    raise exception 'This payment is already reversed' using errcode = '22023';
  end if;
  update public.choir_contribution_payments
  set status = 'voided', reversed_at = now(), reversed_by = auth.uid(),
      reversal_reason = trim(p_reason)
  where id = p_payment;
  perform public.write_contribution_audit(
    pay.choir_id, 'reverse', 'choir_contribution_payments', pay.id,
    jsonb_build_object('reason', trim(p_reason), 'amount', pay.amount,
                       'currency', pay.currency)
  );
end;
$$;

create or replace function public.correct_choir_payment(
  p_payment uuid, p_amount numeric, p_method text, p_reference text,
  p_paid_on date, p_notes text, p_reason text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
  asg record;
  used numeric;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into pay from public.choir_contribution_payments where id = p_payment for update;
  if pay.id is null then
    raise exception 'Payment not found' using errcode = 'P0002';
  end if;
  select * into asg from public.contribution_choir_assignments where id = pay.assignment_id;
  if not (public.choir_can(pay.choir_id, 'manage_payments')
          or (asg.id is not null and public.contribution_authority(asg.contribution_id))) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if pay.status <> 'completed' then
    raise exception 'Only a completed payment can be corrected' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount' using errcode = '22023';
  end if;
  select coalesce(sum(payment_amount), 0) into used
  from public.choir_payment_allocations where payment_id = p_payment;
  if p_amount < used then
    raise exception 'Part of this payment (%) is already counted: move or remove that first',
      used using errcode = '22003';
  end if;

  update public.choir_contribution_payments
  set amount = p_amount,
      method = coalesce(nullif(p_method, ''), method),
      reference = case when p_reference is null then reference else nullif(trim(p_reference), '') end,
      paid_on = coalesce(p_paid_on, paid_on),
      notes = case when p_notes is null then notes else nullif(trim(p_notes), '') end
  where id = p_payment;

  perform public.write_contribution_audit(
    pay.choir_id, 'correct', 'choir_contribution_payments', pay.id,
    jsonb_build_object('reason', trim(p_reason), 'old_amount', pay.amount,
                       'new_amount', p_amount)
  );
end;
$$;

create or replace function public.resolve_choir_payment_review(p_payment uuid, p_note text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
  asg record;
begin
  if coalesce(trim(p_note), '') = '' then
    raise exception 'Say what was decided' using errcode = '22023';
  end if;
  select * into pay from public.choir_contribution_payments where id = p_payment;
  select * into asg from public.contribution_choir_assignments where id = pay.assignment_id;
  if pay.id is null
     or not (public.choir_can(pay.choir_id, 'manage_payments')
             or (asg.id is not null and public.contribution_authority(asg.contribution_id))) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  update public.choir_contribution_payments
  set reviewed_at = now(), reviewed_by = auth.uid(), review_note = trim(p_note)
  where id = p_payment;
  perform public.write_contribution_audit(
    pay.choir_id, 'review', 'choir_contribution_payments', pay.id,
    jsonb_build_object('note', trim(p_note))
  );
end;
$$;

-- ----------------------------------------------------------------- grants
revoke all on function public.check_choir_payment_allocation() from public;
revoke all on function public.payments_no_direct_delete() from public;
revoke all on function public.unallocate_payment(uuid, text) from public;
revoke all on function public.reallocate_payment(uuid, uuid, numeric, numeric, text) from public;
revoke all on function public.reverse_payment(uuid, text) from public;
revoke all on function public.correct_payment(uuid, numeric, text, text, timestamptz, text, text) from public;
revoke all on function public.resolve_payment_review(uuid, text) from public;
revoke all on function public.record_choir_contribution_payment(uuid, numeric, text, text, date, text, uuid, text) from public;
revoke all on function public.allocate_choir_payment(uuid, uuid, numeric, numeric) from public;
revoke all on function public.unallocate_choir_payment(uuid, text) from public;
revoke all on function public.reallocate_choir_payment(uuid, uuid, numeric, numeric, text) from public;
revoke all on function public.void_choir_contribution_payment(uuid, text) from public;
revoke all on function public.correct_choir_payment(uuid, numeric, text, text, date, text, text) from public;
revoke all on function public.resolve_choir_payment_review(uuid, text) from public;

grant execute on function public.unallocate_payment(uuid, text) to authenticated;
grant execute on function public.reallocate_payment(uuid, uuid, numeric, numeric, text) to authenticated;
grant execute on function public.reverse_payment(uuid, text) to authenticated;
grant execute on function public.correct_payment(uuid, numeric, text, text, timestamptz, text, text) to authenticated;
grant execute on function public.resolve_payment_review(uuid, text) to authenticated;
grant execute on function public.record_choir_contribution_payment(uuid, numeric, text, text, date, text, uuid, text) to authenticated;
grant execute on function public.allocate_choir_payment(uuid, uuid, numeric, numeric) to authenticated;
grant execute on function public.unallocate_choir_payment(uuid, text) to authenticated;
grant execute on function public.reallocate_choir_payment(uuid, uuid, numeric, numeric, text) to authenticated;
grant execute on function public.void_choir_contribution_payment(uuid, text) to authenticated;
grant execute on function public.correct_choir_payment(uuid, numeric, text, text, date, text, text) to authenticated;
grant execute on function public.resolve_choir_payment_review(uuid, text) to authenticated;

-- 072: writing off a debt, and choirs reporting their own payments.
-- Needs migrations 046, 055, 056, 059, 064 and 068.
--
-- 1. WRITE-OFF. A treasurer who collects a contribution can forgive all or
--    part of what a member (or a choir) still owes, with a reason. It is
--    kept in a ledger (who, how much, why, when), the amount due goes down by
--    that much, and it can be undone with another reason. Only what is still
--    outstanding can be written off, never what was paid. Lowering an amount
--    due any other way through the API is now refused, so a debt cannot be
--    reduced without a reason on record.
-- 2. CHOIR PAYMENT REPORTS. A choir's payments manager can report that the
--    choir paid a wider unit (an obligation the unit asked of it). The unit's
--    treasurer sees the report and confirms it, which records the choir
--    payment and issues the receipt exactly as if they had recorded it, or
--    rejects it with a reason. Same protections as member reports.

-- --------------------------------------------- amounts due may reach zero
do $$
declare
  t text;
  c record;
begin
  foreach t in array array['contribution_assignments', 'contribution_choir_assignments'] loop
    for c in
      select conname from pg_constraint
      where conrelid = ('public.' || t)::regclass and contype = 'c'
        and pg_get_constraintdef(oid) like '%amount_due > 0%'
    loop
      execute format('alter table public.%I drop constraint %I', t, c.conname);
    end loop;
    execute format('alter table public.%I drop constraint if exists %I', t, t || '_amount_due_nonneg');
    execute format('alter table public.%I add constraint %I check (amount_due >= 0)', t, t || '_amount_due_nonneg');
  end loop;
end $$;

-- A new obligation must still ask for something.
create or replace function public.assignment_asks_something()
returns trigger
language plpgsql
as $$
begin
  if new.amount_due <= 0 then
    raise exception 'An amount due must be more than zero' using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists assignments_ask_something on public.contribution_assignments;
create trigger assignments_ask_something
  before insert on public.contribution_assignments
  for each row execute function public.assignment_asks_something();
drop trigger if exists choir_assignments_ask_something on public.contribution_choir_assignments;
create trigger choir_assignments_ask_something
  before insert on public.contribution_choir_assignments
  for each row execute function public.assignment_asks_something();

-- A debt is lowered only by a write-off.
create or replace function public.guard_assignment_edit()
returns trigger
language plpgsql
as $$
begin
  if current_user in ('authenticated', 'anon') then
    if new.contribution_id is distinct from old.contribution_id
       or new.member_id is distinct from old.member_id then
      raise exception 'An obligation cannot be moved to another member or contribution.'
        using errcode = '42501';
    end if;
    if new.amount_due < old.amount_due then
      raise exception 'To reduce what someone owes, use Write off, with a reason.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

create or replace function public.guard_choir_assignment_edit()
returns trigger
language plpgsql
as $$
begin
  if current_user in ('authenticated', 'anon') and new.amount_due < old.amount_due then
    raise exception 'To reduce what a choir owes, use Write off, with a reason.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists choir_assignments_guard_edit on public.contribution_choir_assignments;
create trigger choir_assignments_guard_edit
  before update on public.contribution_choir_assignments
  for each row execute function public.guard_choir_assignment_edit();

revoke all on function public.assignment_asks_something() from public;
revoke all on function public.guard_choir_assignment_edit() from public;

-- -------------------------------------------------------------- write-offs
create table if not exists public.obligation_waivers (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('member', 'choir')),
  member_assignment_id uuid references public.contribution_assignments(id) on delete cascade,
  choir_assignment_id uuid references public.contribution_choir_assignments(id) on delete cascade,
  contribution_id uuid not null references public.contributions(id) on delete cascade,
  choir_id uuid not null references public.choirs(id) on delete cascade,
  amount numeric(14, 2) not null check (amount > 0),
  currency text not null,
  due_before numeric(14, 2) not null,
  reason text not null check (length(trim(reason)) > 0),
  created_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now(),
  undone_at timestamptz,
  undone_by uuid references public.users(id) on delete set null,
  undo_reason text,
  check ((kind = 'member' and member_assignment_id is not null and choir_assignment_id is null)
      or (kind = 'choir' and choir_assignment_id is not null and member_assignment_id is null))
);

create index if not exists obligation_waivers_contribution_idx
  on public.obligation_waivers (contribution_id, created_at desc);

alter table public.obligation_waivers enable row level security;

drop policy if exists "waivers read" on public.obligation_waivers;
create policy "waivers read" on public.obligation_waivers
  for select using (
    public.payment_authority(choir_id)
    or public.treasury_reaches_choir(choir_id)
    or public.contribution_authority(contribution_id)
    or exists (
      select 1 from public.contribution_assignments a
      join public.choir_members cm on cm.id = a.member_id
      where a.id = obligation_waivers.member_assignment_id and cm.user_id = auth.uid()
    )
  );

revoke insert, update, delete on public.obligation_waivers from anon, authenticated;
grant select on public.obligation_waivers to authenticated;

drop trigger if exists obligation_waivers_guard_delete on public.obligation_waivers;
create trigger obligation_waivers_guard_delete
  before delete on public.obligation_waivers
  for each row execute function public.guard_record_delete();

create or replace function public.waive_obligation(
  p_kind text, p_assignment uuid, p_amount numeric, p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  asg record;
  con record;
  paid numeric;
  outstanding numeric;
  wid uuid;
  who uuid;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter the amount to write off' using errcode = '22023';
  end if;

  if p_kind = 'member' then
    select * into asg from public.contribution_assignments where id = p_assignment for update;
  elsif p_kind = 'choir' then
    select * into asg from public.contribution_choir_assignments where id = p_assignment for update;
  else
    raise exception 'Unknown kind' using errcode = '22023';
  end if;
  if asg.id is null then
    raise exception 'Not found' using errcode = 'P0002';
  end if;
  select * into con from public.contributions where id = asg.contribution_id;
  if not public.contribution_authority(con.id) then
    raise exception 'Not allowed to write off this debt' using errcode = '42501';
  end if;

  if p_kind = 'member' then
    select coalesce(sum(pa.amount), 0) into paid
    from public.payment_allocations pa
    join public.payments p on p.id = pa.payment_id
    where pa.assignment_id = asg.id and p.status = 'completed';
  else
    select coalesce(sum(al.amount), 0) into paid
    from public.choir_payment_allocations al
    join public.choir_contribution_payments cp on cp.id = al.payment_id
    where al.assignment_id = asg.id and cp.status = 'completed';
  end if;
  outstanding := asg.amount_due - paid;
  if p_amount > outstanding then
    raise exception 'Only what is still owed (%) can be written off', outstanding
      using errcode = '22003';
  end if;

  if p_kind = 'member' then
    update public.contribution_assignments set amount_due = amount_due - p_amount where id = asg.id;
  else
    update public.contribution_choir_assignments set amount_due = amount_due - p_amount where id = asg.id;
  end if;

  insert into public.obligation_waivers (
    kind, member_assignment_id, choir_assignment_id, contribution_id, choir_id,
    amount, currency, due_before, reason, created_by
  ) values (
    p_kind,
    case when p_kind = 'member' then asg.id end,
    case when p_kind = 'choir' then asg.id end,
    con.id, asg.choir_id, p_amount, con.currency, asg.amount_due, trim(p_reason), auth.uid()
  ) returning id into wid;

  perform public.write_contribution_audit(asg.choir_id, 'write_off', 'obligation_waivers', wid,
    jsonb_build_object('contribution', con.title, 'amount', p_amount, 'currency', con.currency,
                       'reason', trim(p_reason), 'due_before', asg.amount_due));

  begin
    if p_kind = 'member' then
      select cm.user_id into who from public.choir_members cm where cm.id = asg.member_id;
      if who is not null and who is distinct from auth.uid() then
        perform public.notify_users(array[who], asg.choir_id, 'contribution',
          'A balance was written off',
          con.title || ': ' || public.money_text(con.currency, p_amount), con.id);
      end if;
    end if;
  exception when others then
    null;
  end;
  return wid;
end;
$$;

create or replace function public.undo_waiver(p_waiver uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  w record;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into w from public.obligation_waivers where id = p_waiver for update;
  if w.id is null then
    raise exception 'Not found' using errcode = 'P0002';
  end if;
  if not public.contribution_authority(w.contribution_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if w.undone_at is not null then
    raise exception 'This write-off was already undone' using errcode = '22023';
  end if;

  if w.kind = 'member' then
    update public.contribution_assignments set amount_due = amount_due + w.amount
    where id = w.member_assignment_id;
  else
    update public.contribution_choir_assignments set amount_due = amount_due + w.amount
    where id = w.choir_assignment_id;
  end if;
  update public.obligation_waivers
  set undone_at = now(), undone_by = auth.uid(), undo_reason = trim(p_reason)
  where id = p_waiver;
  perform public.write_contribution_audit(w.choir_id, 'write_off_undone', 'obligation_waivers', w.id,
    jsonb_build_object('amount', w.amount, 'currency', w.currency, 'reason', trim(p_reason)));
end;
$$;

-- ---------------------------------------------- choir payment reports
create table if not exists public.choir_payment_claims (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  assignment_id uuid not null references public.contribution_choir_assignments(id) on delete cascade,
  amount numeric(14, 2) not null check (amount > 0),
  currency text not null default 'TZS',
  method text not null default 'bankTransfer'
    check (method in ('cash', 'bankTransfer', 'mobilePayment', 'other')),
  reference text,
  paid_on date not null,
  note text,
  proof_path text,
  status text not null default 'pending'
    check (status in ('pending', 'confirmed', 'rejected', 'cancelled')),
  request_id uuid,
  created_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now(),
  decided_by uuid references public.users(id) on delete set null,
  decided_at timestamptz,
  decision_note text,
  payment_id uuid references public.choir_contribution_payments(id) on delete set null
);

create unique index if not exists choir_payment_claims_request_key
  on public.choir_payment_claims (request_id) where request_id is not null;
create index if not exists choir_payment_claims_idx
  on public.choir_payment_claims (assignment_id, status);

alter table public.choir_payment_claims enable row level security;

drop policy if exists "choir claims read" on public.choir_payment_claims;
create policy "choir claims read" on public.choir_payment_claims
  for select using (
    public.payment_authority(choir_id)
    or exists (
      select 1 from public.contribution_choir_assignments a
      where a.id = choir_payment_claims.assignment_id
        and public.contribution_authority(a.contribution_id)
    )
  );

revoke insert, update, delete on public.choir_payment_claims from anon, authenticated;
grant select on public.choir_payment_claims to authenticated;

drop trigger if exists choir_payment_claims_guard_delete on public.choir_payment_claims;
create trigger choir_payment_claims_guard_delete
  before delete on public.choir_payment_claims
  for each row execute function public.guard_record_delete();

create or replace function public.submit_choir_payment_claim(
  p_assignment uuid, p_amount numeric, p_currency text, p_method text,
  p_reference text, p_paid_on date, p_note text, p_proof text,
  p_request_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  a record;
  con record;
  existing uuid;
  new_id uuid;
  ref text := nullif(trim(coalesce(p_reference, '')), '');
  cur text := coalesce(nullif(trim(p_currency), ''), 'TZS');
begin
  select * into a from public.contribution_choir_assignments where id = p_assignment;
  if a.id is null then
    raise exception 'Not found' using errcode = 'P0002';
  end if;
  if not public.payment_authority(a.choir_id) then
    raise exception 'Only a payments manager of the choir can report its payments'
      using errcode = '42501';
  end if;
  select * into con from public.contributions where id = a.contribution_id;
  if con.status <> 'active' then
    raise exception 'This contribution is no longer active' using errcode = '22023';
  end if;
  if p_request_id is not null then
    select id into existing from public.choir_payment_claims where request_id = p_request_id;
    if existing is not null then return existing; end if;
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 1000000000 then
    raise exception 'Enter the amount paid' using errcode = '22023';
  end if;
  if p_method not in ('cash', 'bankTransfer', 'mobilePayment', 'other') then
    raise exception 'Choose how it was paid' using errcode = '22023';
  end if;
  if p_paid_on is null or p_paid_on > current_date or p_paid_on < current_date - 365 then
    raise exception 'The date must be within the last year' using errcode = '22023';
  end if;
  if p_proof is not null and p_proof not like a.choir_id::text || '/%' then
    raise exception 'The picture does not belong to this choir' using errcode = '22023';
  end if;
  if (select count(*) from public.choir_payment_claims
      where choir_id = a.choir_id and status = 'pending') >= 10 then
    raise exception 'This choir already has 10 reports waiting' using errcode = '22023';
  end if;
  if ref is not null and (
       exists (select 1 from public.choir_payment_claims c
               where c.choir_id = a.choir_id and lower(c.reference) = lower(ref)
                 and c.status in ('pending', 'confirmed'))
    or exists (select 1 from public.choir_contribution_payments p
               where p.choir_id = a.choir_id and lower(p.reference) = lower(ref)
                 and p.status = 'completed')) then
    raise exception 'A payment with this reference has already been reported or recorded'
      using errcode = '23505';
  end if;

  insert into public.choir_payment_claims (
    choir_id, assignment_id, amount, currency, method, reference, paid_on,
    note, proof_path, request_id, created_by
  ) values (
    a.choir_id, p_assignment, p_amount, cur, p_method, ref, p_paid_on,
    nullif(trim(coalesce(p_note, '')), ''), nullif(trim(coalesce(p_proof, '')), ''),
    p_request_id, auth.uid()
  ) returning id into new_id;

  begin
    if con.created_by is not null and con.created_by is distinct from auth.uid() then
      perform public.notify_users(array[con.created_by], a.choir_id, 'payment_claim',
        'A choir reported a payment',
        (select name from public.choirs where id = a.choir_id) || ' · '
          || public.money_text(cur, p_amount), new_id);
    end if;
  exception when others then
    null;
  end;
  return new_id;
end;
$$;

create or replace function public.decide_choir_payment_claim(
  p_claim uuid, p_confirm boolean, p_note text, p_amount numeric default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  c record;
  a record;
  amt numeric;
  pid uuid;
  who uuid[];
begin
  select * into c from public.choir_payment_claims where id = p_claim for update;
  if c.id is null then
    raise exception 'Report not found' using errcode = 'P0002';
  end if;
  select * into a from public.contribution_choir_assignments where id = c.assignment_id;
  if not public.contribution_authority(a.contribution_id) then
    raise exception 'Not allowed to decide this report' using errcode = '42501';
  end if;
  if c.status <> 'pending' then
    raise exception 'This report has already been decided' using errcode = '22023';
  end if;

  select array_agg(u) into who
  from unnest(public.choir_audience(c.choir_id)) as u
  where u is distinct from auth.uid() and public.choir_can_for(u, c.choir_id, 'manage_payments');

  if not coalesce(p_confirm, false) then
    if coalesce(trim(p_note), '') = '' then
      raise exception 'Give the choir a reason' using errcode = '22023';
    end if;
    update public.choir_payment_claims
    set status = 'rejected', decided_by = auth.uid(), decided_at = now(),
        decision_note = trim(p_note)
    where id = p_claim;
    perform public.notify_users(who, c.choir_id, 'claim_rejected',
      'Your payment report was not accepted',
      public.money_text(c.currency, c.amount) || ': ' || trim(p_note), c.id);
    perform public.write_contribution_audit(c.choir_id, 'claim_rejected', 'choir_payment_claims', c.id,
      jsonb_build_object('reason', trim(p_note), 'amount', c.amount, 'currency', c.currency));
    return jsonb_build_object('status', 'rejected');
  end if;

  amt := coalesce(p_amount, c.amount);
  if amt <= 0 then
    raise exception 'Enter the amount received' using errcode = '22023';
  end if;
  if amt <> c.amount and coalesce(trim(p_note), '') = '' then
    raise exception 'Say why the amount differs from what was reported' using errcode = '22023';
  end if;

  pid := public.record_choir_contribution_payment(
    c.assignment_id, amt, c.method, c.reference, c.paid_on,
    nullif(trim(coalesce(p_note, c.note, '')), ''), c.id, c.currency);

  begin
    perform public.issue_receipt('choir', pid);
  exception when others then
    null;
  end;

  update public.choir_payment_claims
  set status = 'confirmed', decided_by = auth.uid(), decided_at = now(),
      decision_note = nullif(trim(coalesce(p_note, '')), ''), payment_id = pid
  where id = p_claim;
  perform public.write_contribution_audit(c.choir_id, 'claim_confirmed', 'choir_payment_claims', c.id,
    jsonb_build_object('payment', pid, 'amount', amt, 'reported', c.amount, 'currency', c.currency));
  return jsonb_build_object('status', 'confirmed', 'payment_id', pid);
end;
$$;

create or replace function public.cancel_choir_payment_claim(p_claim uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  c record;
begin
  select * into c from public.choir_payment_claims where id = p_claim for update;
  if c.id is null or c.status <> 'pending' or not public.payment_authority(c.choir_id) then
    raise exception 'This report cannot be cancelled' using errcode = '22023';
  end if;
  update public.choir_payment_claims set status = 'cancelled', decided_at = now() where id = p_claim;
end;
$$;

-- The waiting reports the signed-in person may decide: those for contributions
-- they collect. A choir that sent a report can see it, but not decide it.
create or replace function public.decidable_choir_claims()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select c.id
  from public.choir_payment_claims c
  join public.contribution_choir_assignments a on a.id = c.assignment_id
  where c.status = 'pending' and public.contribution_authority(a.contribution_id)
$$;

revoke all on function public.decidable_choir_claims() from public;
grant execute on function public.decidable_choir_claims() to authenticated;

revoke all on function public.waive_obligation(text, uuid, numeric, text) from public;
revoke all on function public.undo_waiver(uuid, text) from public;
revoke all on function public.submit_choir_payment_claim(uuid, numeric, text, text, text, date, text, text, uuid) from public;
revoke all on function public.decide_choir_payment_claim(uuid, boolean, text, numeric) from public;
revoke all on function public.cancel_choir_payment_claim(uuid) from public;
grant execute on function public.waive_obligation(text, uuid, numeric, text) to authenticated;
grant execute on function public.undo_waiver(uuid, text) to authenticated;
grant execute on function public.submit_choir_payment_claim(uuid, numeric, text, text, text, date, text, text, uuid) to authenticated;
grant execute on function public.decide_choir_payment_claim(uuid, boolean, text, numeric) to authenticated;
grant execute on function public.cancel_choir_payment_claim(uuid) to authenticated;

notify pgrst, 'reload schema';

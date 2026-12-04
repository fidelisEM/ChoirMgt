-- 068: members report a payment; the treasurer checks and confirms it.
-- Needs migrations 037, 045, 055, 056, 059 and 064.
--
-- Most members pay by mobile money or bank transfer and then tell the
-- treasurer. A member can now say, in the app, "I paid 20,000 by M-Pesa,
-- reference XYZ" (optionally with the contribution it is for and a picture of
-- the message), and the treasurer sees it in a queue:
--
--   * CONFIRMING a claim records an ordinary completed payment for that
--     member (the treasurer may correct the amount, with a note), counts it
--     towards the chosen contribution if it was named and the currency
--     matches, and issues the official receipt. The claim keeps a link to the
--     payment.
--   * REJECTING a claim needs a reason, which the member is told.
--   * Nothing is paid or counted until the treasurer confirms.
--
-- A claim cannot be submitted twice (one id per form), cannot repeat the
-- reference of a claim or payment already on record, and a member can have at
-- most 10 waiting. Every decision is in the audit trail.

create table if not exists public.payment_claims (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  member_id uuid not null references public.choir_members(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  amount numeric(14, 2) not null check (amount > 0),
  currency text not null default 'TZS',
  method text not null default 'mobilePayment'
    check (method in ('cash', 'bankTransfer', 'mobilePayment', 'other')),
  reference text,
  paid_on date not null,
  note text,
  proof_path text,
  intended_assignment_id uuid references public.contribution_assignments(id) on delete set null,
  status text not null default 'pending'
    check (status in ('pending', 'confirmed', 'rejected', 'cancelled')),
  request_id uuid,
  created_at timestamptz not null default now(),
  decided_by uuid references public.users(id) on delete set null,
  decided_at timestamptz,
  decision_note text,
  payment_id uuid references public.payments(id) on delete set null
);

create unique index if not exists payment_claims_request_key
  on public.payment_claims (request_id) where request_id is not null;
create index if not exists payment_claims_choir_idx
  on public.payment_claims (choir_id, status, created_at desc);
create index if not exists payment_claims_user_idx
  on public.payment_claims (user_id, created_at desc);

alter table public.payment_claims enable row level security;

drop policy if exists "claims read" on public.payment_claims;
create policy "claims read" on public.payment_claims
  for select using (
    user_id = auth.uid()
    or public.payment_authority(choir_id)
    or public.treasury_reaches_choir(choir_id)
  );

revoke insert, update, delete on public.payment_claims from anon, authenticated;
grant select on public.payment_claims to authenticated;

drop trigger if exists payment_claims_guard_delete on public.payment_claims;
create trigger payment_claims_guard_delete
  before delete on public.payment_claims
  for each row execute function public.guard_record_delete();

-- ------------------------------------------------------------- submitting
create or replace function public.submit_payment_claim(
  p_member uuid, p_amount numeric, p_currency text, p_method text,
  p_reference text, p_paid_on date, p_note text, p_proof text,
  p_assignment uuid, p_request_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  cm record;
  existing uuid;
  new_id uuid;
  ref text := nullif(trim(coalesce(p_reference, '')), '');
  cur text := coalesce(nullif(trim(p_currency), ''), 'TZS');
  managers uuid[];
  who text;
begin
  select * into cm from public.choir_members where id = p_member;
  if cm.id is null or cm.user_id is distinct from auth.uid() then
    raise exception 'You can only report your own payments' using errcode = '42501';
  end if;
  if p_request_id is not null then
    select id into existing from public.payment_claims where request_id = p_request_id;
    if existing is not null then return existing; end if;
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 1000000000 then
    raise exception 'Enter the amount you paid' using errcode = '22023';
  end if;
  if p_method not in ('cash', 'bankTransfer', 'mobilePayment', 'other') then
    raise exception 'Choose how you paid' using errcode = '22023';
  end if;
  if p_paid_on is null or p_paid_on > current_date or p_paid_on < current_date - 365 then
    raise exception 'The date must be within the last year' using errcode = '22023';
  end if;
  if p_proof is not null and p_proof not like cm.choir_id::text || '/%' then
    raise exception 'The picture does not belong to this choir' using errcode = '22023';
  end if;
  if p_assignment is not null and not exists (
       select 1 from public.contribution_assignments a
       join public.contributions c on c.id = a.contribution_id
       where a.id = p_assignment and a.member_id = p_member and c.status = 'active') then
    raise exception 'That contribution is not one of yours' using errcode = '22023';
  end if;
  if (select count(*) from public.payment_claims
      where member_id = p_member and status = 'pending') >= 10 then
    raise exception 'You already have 10 reports waiting. Wait for the treasurer to check them.'
      using errcode = '22023';
  end if;
  if ref is not null then
    if exists (select 1 from public.payment_claims c
               where c.choir_id = cm.choir_id and lower(c.reference) = lower(ref)
                 and c.status in ('pending', 'confirmed'))
       or exists (select 1 from public.payments p
                  where p.choir_id = cm.choir_id and lower(p.reference) = lower(ref)
                    and p.status <> 'failed') then
      raise exception 'A payment with this reference has already been reported or recorded'
        using errcode = '23505';
    end if;
  end if;

  insert into public.payment_claims (
    choir_id, member_id, user_id, amount, currency, method, reference, paid_on,
    note, proof_path, intended_assignment_id, request_id
  ) values (
    cm.choir_id, p_member, auth.uid(), p_amount, cur, p_method, ref, p_paid_on,
    nullif(trim(coalesce(p_note, '')), ''), nullif(trim(coalesce(p_proof, '')), ''),
    p_assignment, p_request_id
  ) returning id into new_id;

  select coalesce(nullif(u.full_name, ''), cm.registration_number, '') into who
  from public.users u where u.id = auth.uid();
  select array_agg(x) into managers
  from unnest(public.choir_audience(cm.choir_id)) as x
  where x is distinct from auth.uid()
    and public.choir_can_for(x, cm.choir_id, 'manage_payments');
  perform public.notify_users(managers, cm.choir_id, 'payment_claim',
    'Payment reported',
    coalesce(who, '') || ' · ' || public.money_text(cur, p_amount), new_id);

  return new_id;
end;
$$;

-- --------------------------------------------------------------- deciding
create or replace function public.decide_payment_claim(
  p_claim uuid, p_confirm boolean, p_note text, p_amount numeric default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  c record;
  amt numeric;
  pid uuid;
  ptype text := 'other';
  con_title text := '';
  left_over numeric;
  counted numeric := 0;
  receipt jsonb;
  who text;
begin
  select * into c from public.payment_claims where id = p_claim for update;
  if c.id is null then
    raise exception 'Report not found' using errcode = 'P0002';
  end if;
  if not public.payment_authority(c.choir_id) then
    raise exception 'Not allowed to decide this report' using errcode = '42501';
  end if;
  if c.status <> 'pending' then
    raise exception 'This report has already been decided' using errcode = '22023';
  end if;

  if not coalesce(p_confirm, false) then
    if coalesce(trim(p_note), '') = '' then
      raise exception 'Give the member a reason' using errcode = '22023';
    end if;
    update public.payment_claims
    set status = 'rejected', decided_by = auth.uid(), decided_at = now(),
        decision_note = trim(p_note)
    where id = p_claim;
    perform public.notify_users(array[c.user_id], c.choir_id, 'claim_rejected',
      'Your payment report was not accepted',
      public.money_text(c.currency, c.amount) || ': ' || trim(p_note), c.id);
    perform public.write_contribution_audit(c.choir_id, 'claim_rejected', 'payment_claims', c.id,
      jsonb_build_object('reason', trim(p_note), 'amount', c.amount, 'currency', c.currency));
    return jsonb_build_object('status', 'rejected');
  end if;

  amt := coalesce(p_amount, c.amount);
  if amt <= 0 then
    raise exception 'Enter the amount received' using errcode = '22023';
  end if;
  if amt <> c.amount and coalesce(trim(p_note), '') = '' then
    raise exception 'Say why the amount differs from what the member reported'
      using errcode = '22023';
  end if;

  if c.intended_assignment_id is not null then
    select case when k.kind in ('registration', 'monthly', 'quarterly', 'annual', 'special')
                then k.kind else 'other' end, k.title
    into ptype, con_title
    from public.contribution_assignments a
    join public.contributions k on k.id = a.contribution_id
    where a.id = c.intended_assignment_id;
  end if;

  select coalesce(nullif(u.full_name, ''), '') into who
  from public.users u where u.id = auth.uid();

  insert into public.payments (
    request_id, intended_assignment_id, choir_id, member_id, user_id, amount, type,
    method, description, reference, received_by, currency, payment_date, notes, status
  ) values (
    c.id, c.intended_assignment_id, c.choir_id, c.member_id, c.user_id, amt,
    coalesce(ptype, 'other'), c.method,
    coalesce(nullif(con_title, ''), 'Payment reported by the member'),
    c.reference, who, c.currency, (c.paid_on + time '12:00')::timestamptz,
    nullif(trim(coalesce(p_note, c.note, '')), ''), 'completed'
  ) returning id into pid;

  if c.intended_assignment_id is not null then
    select b.due - b.paid into left_over
    from public.contribution_balances b
    where b.assignment_id = c.intended_assignment_id and b.currency = c.currency;
    if coalesce(left_over, 0) > 0 then
      counted := least(amt, left_over);
      insert into public.payment_allocations (payment_id, assignment_id, choir_id, amount, allocated_by)
      select pid, c.intended_assignment_id, c.choir_id, counted, auth.uid();
    end if;
  end if;

  begin
    receipt := public.issue_receipt('member', pid);
  exception when others then
    receipt := null;
  end;

  update public.payment_claims
  set status = 'confirmed', decided_by = auth.uid(), decided_at = now(),
      decision_note = nullif(trim(coalesce(p_note, '')), ''), payment_id = pid
  where id = p_claim;
  perform public.write_contribution_audit(c.choir_id, 'claim_confirmed', 'payment_claims', c.id,
    jsonb_build_object('payment', pid, 'amount', amt, 'reported', c.amount,
                       'currency', c.currency, 'counted', counted));
  return jsonb_build_object('status', 'confirmed', 'payment_id', pid, 'counted', counted);
end;
$$;

create or replace function public.cancel_payment_claim(p_claim uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  update public.payment_claims
  set status = 'cancelled', decided_at = now()
  where id = p_claim and user_id = auth.uid() and status = 'pending';
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'This report cannot be cancelled' using errcode = '22023';
  end if;
end;
$$;

-- ------------------------------------------------------ pictures of proof
-- A private bucket. A member may add a picture in the folder of a choir they
-- belong to, and read their own; people who manage the choir's payments read
-- all of that choir's. If storage is not set up, claims still work without a
-- picture.
do $$
begin
  insert into storage.buckets (id, name, public)
  values ('payment-proofs', 'payment-proofs', false)
  on conflict (id) do nothing;

  drop policy if exists "payment proofs add" on storage.objects;
  create policy "payment proofs add" on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'payment-proofs'
      and exists (
        select 1 from public.choir_members cm
        where cm.user_id = auth.uid()
          and cm.choir_id::text = (storage.foldername(name))[1]
      )
    );

  drop policy if exists "payment proofs read" on storage.objects;
  create policy "payment proofs read" on storage.objects
    for select to authenticated
    using (
      bucket_id = 'payment-proofs'
      and (
        exists (
          select 1 from public.payment_claims pc
          where pc.proof_path = name and pc.user_id = auth.uid()
        )
        or public.payment_authority(((storage.foldername(name))[1])::uuid)
        or public.treasury_reaches_choir(((storage.foldername(name))[1])::uuid)
      )
    );
exception when others then
  raise notice 'Could not set up the payment proof storage: %', sqlerrm;
end $$;

revoke all on function public.submit_payment_claim(uuid, numeric, text, text, text, date, text, text, uuid, uuid) from public;
revoke all on function public.decide_payment_claim(uuid, boolean, text, numeric) from public;
revoke all on function public.cancel_payment_claim(uuid) from public;
grant execute on function public.submit_payment_claim(uuid, numeric, text, text, text, date, text, text, uuid, uuid) to authenticated;
grant execute on function public.decide_payment_claim(uuid, boolean, text, numeric) to authenticated;
grant execute on function public.cancel_payment_claim(uuid) to authenticated;

notify pgrst, 'reload schema';

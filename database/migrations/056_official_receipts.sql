-- 056: official receipts.
-- Needs migrations 045, 046, 052 and 055.
--
--   * A receipt is issued for a CONFIRMED payment only (never a failed,
--     pending or reversed one) and gets a unique number the first time it is
--     issued. The number and the payment never change after that.
--   * Receipts are kept for good. Issuing, reissuing (with a reason) and
--     voiding (with a reason) need payment-manager permission and are logged.
--   * A receipt is voided automatically when its payment is reversed.
--   * Anyone can check a receipt from its QR code: the public check says
--     whether it is genuine, valid or void, and shows only the number, choir,
--     date, amount and the payer's first name and initial.
--   * The receipt shows the actual payment: what it counted towards, in the
--     currency it was paid in. Nothing is added that was not paid.

create table if not exists public.receipt_counters (
  choir_id uuid not null references public.choirs(id) on delete cascade,
  year integer not null,
  last_no integer not null default 0,
  primary key (choir_id, year)
);

create table if not exists public.payment_receipts (
  id uuid primary key default gen_random_uuid(),
  receipt_no text not null unique,
  verify_code text not null unique
    default substr(md5(random()::text || clock_timestamp()::text), 1, 12),
  kind text not null check (kind in ('member', 'choir')),
  payment_id uuid references public.payments(id) on delete cascade,
  choir_payment_id uuid references public.choir_contribution_payments(id) on delete cascade,
  choir_id uuid not null references public.choirs(id) on delete cascade,
  status text not null default 'valid' check (status in ('valid', 'void')),
  issued_by uuid references public.users(id) on delete set null,
  issued_at timestamptz not null default now(),
  reissue_count integer not null default 0,
  last_reissued_at timestamptz,
  voided_at timestamptz,
  voided_by uuid references public.users(id) on delete set null,
  void_reason text,
  check (
    (kind = 'member' and payment_id is not null and choir_payment_id is null)
    or (kind = 'choir' and choir_payment_id is not null and payment_id is null)
  )
);

create unique index if not exists payment_receipts_payment_key
  on public.payment_receipts (payment_id) where payment_id is not null;
create unique index if not exists payment_receipts_choir_payment_key
  on public.payment_receipts (choir_payment_id) where choir_payment_id is not null;

create table if not exists public.receipt_events (
  id bigint generated always as identity primary key,
  receipt_id uuid not null references public.payment_receipts(id) on delete cascade,
  action text not null check (action in ('issue', 'reissue', 'void')),
  reason text,
  actor uuid,
  created_at timestamptz not null default now()
);

alter table public.receipt_counters enable row level security;
alter table public.payment_receipts enable row level security;
alter table public.receipt_events enable row level security;

-- Managers read the receipts of their choirs; a member reads their own. Nobody
-- writes directly: the functions below do.
drop policy if exists "receipts read" on public.payment_receipts;
create policy "receipts read" on public.payment_receipts
  for select using (
    public.payment_authority(choir_id)
    or exists (
      select 1 from public.payments p
      join public.choir_members cm on cm.id = p.member_id
      where p.id = payment_receipts.payment_id and cm.user_id = auth.uid()
    )
  );

drop policy if exists "receipt events read" on public.receipt_events;
create policy "receipt events read" on public.receipt_events
  for select using (
    exists (select 1 from public.payment_receipts r
            where r.id = receipt_events.receipt_id
              and public.payment_authority(r.choir_id))
  );

revoke insert, update, delete on public.payment_receipts from anon, authenticated;
revoke insert, update, delete on public.receipt_events from anon, authenticated;
grant select on public.payment_receipts to authenticated;
grant select on public.receipt_events to authenticated;

-- --------------------------------------------------------------- numbering
create or replace function public.next_receipt_no(p_choir uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  y integer := extract(year from now())::integer;
  n integer;
  c record;
  code text;
begin
  insert into public.receipt_counters (choir_id, year, last_no)
  values (p_choir, y, 1)
  on conflict (choir_id, year)
    do update set last_no = public.receipt_counters.last_no + 1
  returning last_no into n;

  select acronym, choir_number into c from public.choirs where id = p_choir;
  code := case
    when c.acronym is not null and c.choir_number is not null
      then c.acronym || '-' || lpad(c.choir_number::text, 3, '0')
    else 'RCT'
  end;
  return code || '-' || y || '-' || lpad(n::text, 5, '0');
end;
$$;

revoke all on function public.next_receipt_no(uuid) from public;

-- Who may issue, reissue or void a receipt for this payment.
create or replace function public.receipt_authority(p_kind text, p_payment uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  cid uuid;
  aid uuid;
begin
  if auth.uid() is null then return false; end if;
  if p_kind = 'member' then
    select choir_id into cid from public.payments where id = p_payment;
    return cid is not null and public.payment_authority(cid);
  end if;
  select choir_id, assignment_id into cid, aid
  from public.choir_contribution_payments where id = p_payment;
  if cid is null then return false; end if;
  return public.choir_can(cid, 'manage_payments')
      or exists (
        select 1 from public.contribution_choir_assignments a
        where a.id = aid and public.contribution_authority(a.contribution_id)
      );
end;
$$;

revoke all on function public.receipt_authority(text, uuid) from public;

-- ---------------------------------------------------------------- the data
-- Everything printed on a receipt, from the actual payment records.
create or replace function public.receipt_payload(p_receipt uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  ch record;
  contact record;
  pay record;
  member record;
  items jsonb;
  used numeric;
begin
  select * into r from public.payment_receipts where id = p_receipt;
  if r.id is null then return null; end if;

  select c.name, c.parish, c.diocese, c.country, c.image_url, c.admin_id
  into ch from public.choirs c where c.id = r.choir_id;
  select u.full_name, u.phone_number, u.email into contact
  from public.users u where u.id = ch.admin_id;

  if r.kind = 'member' then
    select p.* into pay from public.payments p where p.id = r.payment_id;
    select cm.registration_number, cm.member_id, u.full_name, u.phone_number
    into member
    from public.choir_members cm
    left join public.users u on u.id = cm.user_id
    where cm.id = pay.member_id;

    select coalesce(jsonb_agg(jsonb_build_object(
             'title', c.title,
             'amount', coalesce(pa.payment_amount, pa.amount),
             'counted_amount', pa.amount,
             'counted_currency', c.currency
           ) order by pa.created_at), '[]'::jsonb),
           coalesce(sum(coalesce(pa.payment_amount, pa.amount)), 0)
    into items, used
    from public.payment_allocations pa
    join public.contribution_assignments a on a.id = pa.assignment_id
    join public.contributions c on c.id = a.contribution_id
    where pa.payment_id = pay.id;

    return jsonb_build_object(
      'receipt_no', r.receipt_no, 'verify_code', r.verify_code, 'kind', r.kind,
      'status', r.status, 'reissue_count', r.reissue_count,
      'issued_at', r.issued_at, 'void_reason', r.void_reason,
      'payment_id', pay.id, 'amount', pay.amount, 'currency', pay.currency,
      'paid_at', pay.payment_date, 'method', pay.method,
      'reference', pay.reference, 'description', pay.description,
      'payment_type', pay.type, 'received_by', pay.received_by,
      'payment_status', pay.status,
      'payer_name', member.full_name,
      'payer_id', coalesce(member.member_id, member.registration_number),
      'payer_phone', member.phone_number,
      'choir_name', ch.name, 'parish', ch.parish, 'diocese', ch.diocese,
      'country', ch.country, 'logo_url', ch.image_url,
      'contact_phone', contact.phone_number, 'contact_email', contact.email,
      'items', items, 'unallocated', greatest(pay.amount - used, 0)
    );
  end if;

  select cp.* into pay from public.choir_contribution_payments cp
  where cp.id = r.choir_payment_id;
  select coalesce(jsonb_agg(jsonb_build_object(
           'title', c.title,
           'amount', al.payment_amount,
           'counted_amount', al.amount,
           'counted_currency', c.currency
         ) order by al.created_at), '[]'::jsonb),
         coalesce(sum(al.payment_amount), 0)
  into items, used
  from public.choir_payment_allocations al
  join public.contribution_choir_assignments a on a.id = al.assignment_id
  join public.contributions c on c.id = a.contribution_id
  where al.payment_id = pay.id;

  return jsonb_build_object(
    'receipt_no', r.receipt_no, 'verify_code', r.verify_code, 'kind', r.kind,
    'status', r.status, 'reissue_count', r.reissue_count,
    'issued_at', r.issued_at, 'void_reason', r.void_reason,
    'payment_id', pay.id, 'amount', pay.amount, 'currency', pay.currency,
    'paid_at', pay.paid_on, 'method', pay.method, 'reference', pay.reference,
    'description', null, 'payment_type', null,
    'received_by', (select u.full_name from public.users u where u.id = pay.recorded_by),
    'payment_status', pay.status,
    'payer_name', ch.name, 'payer_id', null, 'payer_phone', null,
    'choir_name', ch.name, 'parish', ch.parish, 'diocese', ch.diocese,
    'country', ch.country, 'logo_url', ch.image_url,
    'contact_phone', contact.phone_number, 'contact_email', contact.email,
    'items', items, 'unallocated', greatest(pay.amount - used, 0)
  );
end;
$$;

revoke all on function public.receipt_payload(uuid) from public;

-- ------------------------------------------------------------ the actions
-- Issues the receipt for a confirmed payment, or returns the one already
-- issued. Never for a payment that is not confirmed.
create or replace function public.issue_receipt(p_kind text, p_payment uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  rid uuid;
  cid uuid;
  st text;
begin
  if p_kind not in ('member', 'choir') then
    raise exception 'Unknown receipt kind' using errcode = '22023';
  end if;
  if not public.receipt_authority(p_kind, p_payment) then
    raise exception 'Not allowed to issue receipts' using errcode = '42501';
  end if;

  if p_kind = 'member' then
    select id into rid from public.payment_receipts where payment_id = p_payment;
    select choir_id, status into cid, st from public.payments where id = p_payment;
  else
    select id into rid from public.payment_receipts where choir_payment_id = p_payment;
    select choir_id, status into cid, st
    from public.choir_contribution_payments where id = p_payment;
  end if;
  if cid is null then
    raise exception 'Payment not found' using errcode = 'P0002';
  end if;

  if rid is null then
    -- Only a confirmed payment gets a receipt. (If one was already issued it
    -- is returned above as it stands, void or not.)
    if st <> 'completed' then
      raise exception 'A receipt can only be issued for a confirmed payment'
        using errcode = '22023';
    end if;
    insert into public.payment_receipts
      (receipt_no, kind, payment_id, choir_payment_id, choir_id, issued_by)
    values (
      public.next_receipt_no(cid), p_kind,
      case when p_kind = 'member' then p_payment end,
      case when p_kind = 'choir' then p_payment end,
      cid, auth.uid()
    ) returning id into rid;
    insert into public.receipt_events (receipt_id, action, actor)
    values (rid, 'issue', auth.uid());
    perform public.write_contribution_audit(
      cid, 'issue', 'payment_receipts', rid, jsonb_build_object('payment_id', p_payment)
    );
  end if;
  return public.receipt_payload(rid);
end;
$$;

-- A payer may read a receipt that was issued for their own payment.
create or replace function public.get_receipt(p_kind text, p_payment uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  rid uuid;
  mine boolean;
begin
  if p_kind = 'member' then
    select r.id into rid from public.payment_receipts r where r.payment_id = p_payment;
    select exists (
      select 1 from public.payments p
      join public.choir_members cm on cm.id = p.member_id
      where p.id = p_payment and cm.user_id = auth.uid()
    ) into mine;
  else
    select r.id into rid from public.payment_receipts r where r.choir_payment_id = p_payment;
    mine := false;
  end if;
  if rid is null then return null; end if;
  if not (mine or public.receipt_authority(p_kind, p_payment)) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  return public.receipt_payload(rid);
end;
$$;

create or replace function public.reissue_receipt(p_kind text, p_payment uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  if not public.receipt_authority(p_kind, p_payment) then
    raise exception 'Not allowed to reissue receipts' using errcode = '42501';
  end if;
  select * into r from public.payment_receipts
  where (p_kind = 'member' and payment_id = p_payment)
     or (p_kind = 'choir' and choir_payment_id = p_payment)
  for update;
  if r.id is null then
    raise exception 'No receipt has been issued for this payment' using errcode = 'P0002';
  end if;
  if r.status = 'void' then
    raise exception 'A void receipt cannot be reissued' using errcode = '22023';
  end if;
  update public.payment_receipts
  set reissue_count = reissue_count + 1, last_reissued_at = now()
  where id = r.id;
  insert into public.receipt_events (receipt_id, action, reason, actor)
  values (r.id, 'reissue', trim(p_reason), auth.uid());
  perform public.write_contribution_audit(
    r.choir_id, 'reissue', 'payment_receipts', r.id,
    jsonb_build_object('reason', trim(p_reason), 'receipt_no', r.receipt_no)
  );
  return public.receipt_payload(r.id);
end;
$$;

create or replace function public.void_receipt(p_kind text, p_payment uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  if not public.receipt_authority(p_kind, p_payment) then
    raise exception 'Not allowed to void receipts' using errcode = '42501';
  end if;
  select * into r from public.payment_receipts
  where (p_kind = 'member' and payment_id = p_payment)
     or (p_kind = 'choir' and choir_payment_id = p_payment)
  for update;
  if r.id is null then
    raise exception 'No receipt has been issued for this payment' using errcode = 'P0002';
  end if;
  if r.status = 'void' then
    raise exception 'This receipt is already void' using errcode = '22023';
  end if;
  update public.payment_receipts
  set status = 'void', voided_at = now(), voided_by = auth.uid(),
      void_reason = trim(p_reason)
  where id = r.id;
  insert into public.receipt_events (receipt_id, action, reason, actor)
  values (r.id, 'void', trim(p_reason), auth.uid());
  perform public.write_contribution_audit(
    r.choir_id, 'void', 'payment_receipts', r.id,
    jsonb_build_object('reason', trim(p_reason), 'receipt_no', r.receipt_no)
  );
end;
$$;

-- When a payment is reversed its receipt is voided with it.
create or replace function public.void_receipts_of_reversed_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  rid uuid;
begin
  if tg_table_name = 'payments' then
    if new.status = 'refunded' and old.status is distinct from 'refunded' then
      select id into rid from public.payment_receipts
      where payment_id = new.id and status = 'valid';
    end if;
  elsif new.status = 'voided' and old.status is distinct from 'voided' then
    select id into rid from public.payment_receipts
    where choir_payment_id = new.id and status = 'valid';
  end if;
  if rid is not null then
    update public.payment_receipts
    set status = 'void', voided_at = now(), voided_by = auth.uid(),
        void_reason = 'The payment was reversed'
    where id = rid;
    insert into public.receipt_events (receipt_id, action, reason, actor)
    values (rid, 'void', 'The payment was reversed', auth.uid());
  end if;
  return new;
end;
$$;

drop trigger if exists payments_void_receipts on public.payments;
create trigger payments_void_receipts
  after update of status on public.payments
  for each row execute function public.void_receipts_of_reversed_payment();

drop trigger if exists choir_payments_void_receipts on public.choir_contribution_payments;
create trigger choir_payments_void_receipts
  after update of status on public.choir_contribution_payments
  for each row execute function public.void_receipts_of_reversed_payment();

-- ------------------------------------------------------- public verification
-- What anyone who scans the QR code may learn: whether the receipt is genuine
-- and valid, its number, choir, date and amount, and the payer's first name
-- and initial. Nothing else.
create or replace function public.verify_receipt(p_code text)
returns table (
  receipt_no text,
  choir_name text,
  payer text,
  amount numeric,
  currency text,
  paid_on date,
  status text,
  reissue_count integer
)
language sql
stable
security definer
set search_path = public
as $$
  with src as (
    select r.receipt_no, r.status, r.reissue_count, ch.name as choir_name,
      case when r.kind = 'member' then p.amount else cp.amount end as amount,
      case when r.kind = 'member' then p.currency else cp.currency end as currency,
      case when r.kind = 'member' then p.payment_date::date else cp.paid_on end as paid_on,
      case when r.kind = 'member' then u.full_name else ch.name end as full_name,
      r.kind
    from public.payment_receipts r
    join public.choirs ch on ch.id = r.choir_id
    left join public.payments p on p.id = r.payment_id
    left join public.choir_members cm on cm.id = p.member_id
    left join public.users u on u.id = cm.user_id
    left join public.choir_contribution_payments cp on cp.id = r.choir_payment_id
    where r.verify_code = lower(trim(p_code))
  )
  select receipt_no, choir_name,
         case when kind = 'choir' then full_name
              else split_part(coalesce(full_name, ''), ' ', 1)
                   || coalesce(' ' || nullif(left(split_part(coalesce(full_name, ''), ' ', 2), 1), '') || '.', '')
         end,
         amount, currency, paid_on, status, reissue_count
  from src
  limit 1;
$$;

revoke all on function public.verify_receipt(text) from public;
grant execute on function public.verify_receipt(text) to anon, authenticated;

revoke all on function public.issue_receipt(text, uuid) from public;
revoke all on function public.get_receipt(text, uuid) from public;
revoke all on function public.reissue_receipt(text, uuid, text) from public;
revoke all on function public.void_receipt(text, uuid, text) from public;
revoke all on function public.void_receipts_of_reversed_payment() from public;
grant execute on function public.issue_receipt(text, uuid) to authenticated;
grant execute on function public.get_receipt(text, uuid) to authenticated;
grant execute on function public.reissue_receipt(text, uuid, text) to authenticated;
grant execute on function public.void_receipt(text, uuid, text) to authenticated;

notify pgrst, 'reload schema';

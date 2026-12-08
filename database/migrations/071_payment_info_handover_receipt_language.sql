-- 071: how to pay, treasurer handover, and the language of receipts.
-- Needs migrations 055, 056, 064 and 065.
--
--   * HOW TO PAY: a choir's payments manager lists the ways members can pay
--     (a mobile money number and name, a bank account, cash, anything else).
--     Every member of the choir can read the list, so it can be shown where
--     they report a payment. Entries are switched off, never deleted.
--   * HANDOVER: recording that the treasurer's records were handed over, with a
--     note, in the audit trail.
--   * RECEIPT LANGUAGE: a choir can choose English or Kiswahili as the
--     language its receipts are printed in. It is kept with the signature and
--     stamp, so a receipt keeps the language it was issued with.

-- ---------------------------------------------------------------- how to pay
create table if not exists public.payment_methods (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  kind text not null check (kind in ('mobile', 'bank', 'cash', 'other')),
  provider text not null default '',
  account_number text not null default '',
  account_name text not null default '',
  note text not null default '',
  active boolean not null default true,
  sort integer not null default 0,
  created_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists payment_methods_choir_idx
  on public.payment_methods (choir_id, active, sort);

alter table public.payment_methods enable row level security;

drop policy if exists "payment methods read" on public.payment_methods;
create policy "payment methods read" on public.payment_methods
  for select using (
    public.payment_authority(choir_id)
    or exists (
      select 1 from public.choir_members cm
      where cm.choir_id = payment_methods.choir_id and cm.user_id = auth.uid()
    )
  );

revoke insert, update, delete on public.payment_methods from anon, authenticated;
grant select on public.payment_methods to authenticated;

drop trigger if exists payment_methods_guard_delete on public.payment_methods;
create trigger payment_methods_guard_delete
  before delete on public.payment_methods
  for each row execute function public.guard_record_delete();

create or replace function public.save_payment_method(
  p_choir uuid, p_id uuid, p_kind text, p_provider text, p_number text,
  p_name text, p_note text, p_active boolean default true
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  mid uuid := p_id;
  prov text := left(trim(coalesce(p_provider, '')), 60);
  num text := left(trim(coalesce(p_number, '')), 60);
  nm text := left(trim(coalesce(p_name, '')), 80);
  nt text := left(trim(coalesce(p_note, '')), 300);
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed to change how this choir is paid' using errcode = '42501';
  end if;
  if p_kind not in ('mobile', 'bank', 'cash', 'other') then
    raise exception 'Choose the kind of payment' using errcode = '22023';
  end if;
  if p_kind in ('mobile', 'bank') and num = '' then
    raise exception 'Enter the number or account members should pay to' using errcode = '22023';
  end if;
  if p_kind in ('mobile', 'bank') and prov = '' then
    raise exception 'Enter the name of the network or bank' using errcode = '22023';
  end if;

  if mid is null then
    insert into public.payment_methods
      (choir_id, kind, provider, account_number, account_name, note, active, created_by)
    values (p_choir, p_kind, prov, num, nm, nt, coalesce(p_active, true), auth.uid())
    returning id into mid;
  else
    update public.payment_methods
    set kind = p_kind, provider = prov, account_number = num, account_name = nm,
        note = nt, active = coalesce(p_active, true)
    where id = mid and choir_id = p_choir;
    if not found then
      raise exception 'Payment detail not found' using errcode = 'P0002';
    end if;
  end if;

  perform public.write_contribution_audit(p_choir, 'payment_method', 'payment_methods', mid,
    jsonb_build_object('kind', p_kind, 'provider', prov, 'active', coalesce(p_active, true)));
  return mid;
end;
$$;

-- ----------------------------------------------------------------- handover
create or replace function public.record_handover(p_choir uuid, p_note text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  perform public.write_contribution_audit(p_choir, 'handover', 'choirs', p_choir,
    jsonb_build_object('note', left(trim(coalesce(p_note, '')), 500)));
end;
$$;

-- ---------------------------------------------------------- receipt language
alter table public.receipt_assets
  add column if not exists language text check (language is null or language in ('en', 'sw'));

drop function if exists public.save_receipt_assets(uuid, text, text, text, text);

create or replace function public.save_receipt_assets(
  p_choir uuid, p_signature text, p_stamp text, p_name text, p_title text,
  p_language text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  prior record;
  new_id uuid;
  sig text;
  stp text;
  lang text;
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed to set up receipts for this choir' using errcode = '42501';
  end if;
  if not public.receipt_image_ok(p_signature) or not public.receipt_image_ok(p_stamp) then
    raise exception 'The pictures must be PNG or JPEG files and small' using errcode = '22023';
  end if;
  if p_language is not null and p_language not in ('', 'en', 'sw') then
    raise exception 'Choose English or Kiswahili' using errcode = '22023';
  end if;

  select * into prior from public.receipt_assets where choir_id = p_choir and active;

  sig := case when p_signature is null then prior.signature
              when p_signature = '' then null else p_signature end;
  stp := case when p_stamp is null then prior.stamp
              when p_stamp = '' then null else p_stamp end;
  lang := case when p_language is null then prior.language
               when p_language = '' then null else p_language end;

  update public.receipt_assets set active = false where choir_id = p_choir and active;

  insert into public.receipt_assets
    (choir_id, signature, stamp, signer_name, signer_title, language, created_by)
  values (
    p_choir, sig, stp,
    coalesce(trim(p_name), prior.signer_name, ''),
    coalesce(trim(p_title), prior.signer_title, ''),
    lang, auth.uid()
  ) returning id into new_id;

  perform public.write_contribution_audit(
    p_choir, 'receipt_setup', 'receipt_assets', new_id,
    jsonb_build_object('signature', sig is not null, 'stamp', stp is not null,
                       'signer', coalesce(trim(p_name), prior.signer_name, ''),
                       'language', lang)
  );
  return new_id;
end;
$$;

create or replace function public.get_receipt_assets(p_kind text, p_payment uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  rid uuid;
  aid uuid;
  mine boolean;
  a record;
begin
  if p_kind <> 'member' then return null; end if;
  select r.id, r.assets_id into rid, aid
  from public.payment_receipts r where r.payment_id = p_payment;
  if rid is null or aid is null then return null; end if;

  select exists (
    select 1 from public.payments p
    join public.choir_members cm on cm.id = p.member_id
    where p.id = p_payment and cm.user_id = auth.uid()
  ) into mine;
  if not (mine or public.receipt_authority('member', p_payment)) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;

  select * into a from public.receipt_assets where id = aid;
  if a.id is null then return null; end if;
  return jsonb_build_object(
    'signature', a.signature, 'stamp', a.stamp,
    'signer_name', a.signer_name, 'signer_title', a.signer_title,
    'language', a.language
  );
end;
$$;

revoke all on function public.save_payment_method(uuid, uuid, text, text, text, text, text, boolean) from public;
revoke all on function public.record_handover(uuid, text) from public;
revoke all on function public.save_receipt_assets(uuid, text, text, text, text, text) from public;
revoke all on function public.get_receipt_assets(text, uuid) from public;
grant execute on function public.save_payment_method(uuid, uuid, text, text, text, text, text, boolean) to authenticated;
grant execute on function public.record_handover(uuid, text) to authenticated;
grant execute on function public.save_receipt_assets(uuid, text, text, text, text, text) to authenticated;
grant execute on function public.get_receipt_assets(text, uuid) to authenticated;

notify pgrst, 'reload schema';

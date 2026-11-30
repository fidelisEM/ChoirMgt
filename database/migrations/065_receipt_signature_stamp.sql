-- 065: a signature and a stamp on official receipts.
-- Needs migrations 055 and 056.
--
-- A choir's payments manager uploads the Treasurer's signature and the choir
-- stamp once, with the name and title of the signatory. Every receipt issued
-- afterwards carries the signature and stamp that were current WHEN IT WAS
-- ISSUED: replacing them later never changes receipts already issued, and a
-- reissued copy keeps the same ones. Receipts issued before anything was
-- uploaded stay unsigned, which is what they were.
--
-- Images are kept as small PNG or JPEG pictures (the app shrinks them first)
-- and are only readable by the choir's payments managers and by the payer of
-- a receipt. Choir-to-unit receipts (a choir paying a wider unit) carry no
-- signature or stamp, because they would be the paying choir's, not the
-- receiver's. Every change is in the audit trail.

create table if not exists public.receipt_assets (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  signature text,
  stamp text,
  signer_name text not null default '',
  signer_title text not null default '',
  active boolean not null default true,
  created_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create unique index if not exists receipt_assets_one_active
  on public.receipt_assets (choir_id) where active;

alter table public.receipt_assets enable row level security;

drop policy if exists "receipt assets read" on public.receipt_assets;
create policy "receipt assets read" on public.receipt_assets
  for select using (public.payment_authority(choir_id));

revoke insert, update, delete on public.receipt_assets from anon, authenticated;
grant select on public.receipt_assets to authenticated;

alter table public.payment_receipts
  add column if not exists assets_id uuid references public.receipt_assets(id) on delete set null;

-- A receipt takes the signature and stamp that are current when it is issued.
create or replace function public.receipt_take_assets()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.kind = 'member' and new.assets_id is null then
    select a.id into new.assets_id
    from public.receipt_assets a
    where a.choir_id = new.choir_id and a.active;
  end if;
  return new;
end;
$$;

drop trigger if exists receipts_take_assets on public.payment_receipts;
create trigger receipts_take_assets
  before insert on public.payment_receipts
  for each row execute function public.receipt_take_assets();

-- A picture must be a PNG or a JPEG, as plain base64, and small.
create or replace function public.receipt_image_ok(p_image text)
returns boolean
language sql
immutable
as $$
  select p_image is null or p_image = ''
      or (length(p_image) <= 400000
          and p_image ~ '^[A-Za-z0-9+/]+=*$'
          and (p_image like 'iVBORw0KGgo%' or p_image like '/9j/%'))
$$;

-- Saves a new signature and stamp for a choir. A picture left out (null) is
-- kept as it was; an empty one removes it. The old set stays on record for the
-- receipts that used it.
create or replace function public.save_receipt_assets(
  p_choir uuid, p_signature text, p_stamp text, p_name text, p_title text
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
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed to set up receipts for this choir' using errcode = '42501';
  end if;
  if not public.receipt_image_ok(p_signature) or not public.receipt_image_ok(p_stamp) then
    raise exception 'The pictures must be PNG or JPEG files and small' using errcode = '22023';
  end if;

  select * into prior from public.receipt_assets where choir_id = p_choir and active;

  sig := case when p_signature is null then prior.signature
              when p_signature = '' then null else p_signature end;
  stp := case when p_stamp is null then prior.stamp
              when p_stamp = '' then null else p_stamp end;

  update public.receipt_assets set active = false where choir_id = p_choir and active;

  insert into public.receipt_assets
    (choir_id, signature, stamp, signer_name, signer_title, created_by)
  values (
    p_choir, sig, stp,
    coalesce(trim(p_name), prior.signer_name, ''),
    coalesce(trim(p_title), prior.signer_title, ''),
    auth.uid()
  ) returning id into new_id;

  perform public.write_contribution_audit(
    p_choir, 'receipt_setup', 'receipt_assets', new_id,
    jsonb_build_object('signature', sig is not null, 'stamp', stp is not null,
                       'signer', coalesce(trim(p_name), prior.signer_name, ''))
  );
  return new_id;
end;
$$;

-- The signature and stamp that were on a member receipt when it was issued,
-- for the payer and for people who manage the choir's payments.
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
    'signer_name', a.signer_name, 'signer_title', a.signer_title
  );
end;
$$;

revoke all on function public.receipt_take_assets() from public;
revoke all on function public.receipt_image_ok(text) from public;
revoke all on function public.save_receipt_assets(uuid, text, text, text, text) from public;
revoke all on function public.get_receipt_assets(text, uuid) from public;
grant execute on function public.save_receipt_assets(uuid, text, text, text, text) to authenticated;
grant execute on function public.get_receipt_assets(text, uuid) to authenticated;

notify pgrst, 'reload schema';

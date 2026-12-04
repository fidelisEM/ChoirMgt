-- Requests to register a choir.
--
-- A person whose choir is not in the app yet can ask for it to be registered.
-- Account Admins and Super Admins see the requests, and approve or decline
-- them. On approval the app registers the choir (the database issues its
-- acronym number as usual) with the requester as its admin and leader.
-- Administrators are notified of new requests, and the requester of the answer
-- (this uses the notification functions from migration 037; without them the
-- requests still work, just without the notices).

create table if not exists public.choir_registration_requests (
  id uuid primary key default gen_random_uuid(),
  requested_by uuid not null references public.users(id) on delete cascade,
  choir_name text not null,
  -- What the requester suggests; the approver can change it.
  acronym text,
  country text not null default '',
  diocese text not null default '',
  parish text not null default '',
  contact_phone text not null default '',
  message text not null default '',
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'cancelled')),
  response text not null default '',
  choir_id uuid references public.choirs(id) on delete set null,
  handled_by uuid references public.users(id) on delete set null,
  handled_at timestamptz,
  created_at timestamptz not null default now(),
  constraint choir_registration_requests_acronym_format
    check (acronym is null or acronym ~ '^[A-Z0-9]{2,8}$')
);

create index if not exists choir_registration_requests_status_idx
  on public.choir_registration_requests (status, created_at desc);
create index if not exists choir_registration_requests_user_idx
  on public.choir_registration_requests (requested_by);

-- A person cannot have two open requests for the same choir name.
create unique index if not exists choir_registration_requests_one_open
  on public.choir_registration_requests (requested_by, lower(choir_name))
  where status = 'pending';

-- Keep a suggested acronym tidy: capitals and digits, up to 8, at least 2.
create or replace function public.choir_request_tidy()
returns trigger
language plpgsql
as $$
declare
  cleaned text;
begin
  cleaned := upper(regexp_replace(coalesce(new.acronym, ''), '[^A-Za-z0-9]', '', 'g'));
  cleaned := left(cleaned, 8);
  new.acronym := case when length(cleaned) >= 2 then cleaned else null end;
  new.choir_name := btrim(new.choir_name);
  return new;
end;
$$;

drop trigger if exists choir_registration_requests_tidy
  on public.choir_registration_requests;
create trigger choir_registration_requests_tidy
  before insert or update on public.choir_registration_requests
  for each row execute function public.choir_request_tidy();

alter table public.choir_registration_requests enable row level security;

drop policy if exists "See choir requests" on public.choir_registration_requests;
create policy "See choir requests" on public.choir_registration_requests
  for select to authenticated
  using (requested_by = auth.uid() or public.is_users_table_admin());

drop policy if exists "Ask for a choir" on public.choir_registration_requests;
create policy "Ask for a choir" on public.choir_registration_requests
  for insert to authenticated
  with check (requested_by = auth.uid() and status = 'pending');

drop policy if exists "Administrators answer choir requests"
  on public.choir_registration_requests;
create policy "Administrators answer choir requests"
  on public.choir_registration_requests
  for update to authenticated
  using (public.is_users_table_admin())
  with check (public.is_users_table_admin());

drop policy if exists "Withdraw a choir request" on public.choir_registration_requests;
create policy "Withdraw a choir request" on public.choir_registration_requests
  for update to authenticated
  using (requested_by = auth.uid() and status = 'pending')
  with check (requested_by = auth.uid() and status = 'cancelled');

-- ------------------------------------------------------------ notifications
create or replace function public.notify_choir_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  who uuid[];
  code text := '';
begin
  begin
    if tg_op = 'INSERT' then
      select coalesce(array_agg(id), '{}'::uuid[]) into who
      from public.users
      where role::text in ('admin', 'superAdmin') and id <> new.requested_by;
      perform public.notify_users(
        who, null::uuid, 'choir_request'::text,
        'New choir registration request'::text, new.choir_name, new.id
      );
    elsif new.status is distinct from old.status
          and new.status in ('approved', 'rejected') then
      if new.status = 'approved' and new.choir_id is not null then
        select case
                 when acronym is not null and choir_number is not null
                 then acronym || '-'
                      || repeat('0', greatest(3 - length(choir_number::text), 0))
                      || choir_number::text
                 else ''
               end
        into code
        from public.choirs where id = new.choir_id;
      end if;
      perform public.notify_users(
        array[new.requested_by], null::uuid,
        ('choir_request_' || new.status)::text,
        'Your choir registration request was answered'::text,
        new.choir_name || case when coalesce(code, '') <> ''
                               then ' - ' || code else '' end,
        new.id
      );
    end if;
  exception when undefined_function then
    null;
  end;
  return new;
end;
$$;

drop trigger if exists choir_registration_requests_notify
  on public.choir_registration_requests;
create trigger choir_registration_requests_notify
  after insert or update on public.choir_registration_requests
  for each row execute function public.notify_choir_request();

notify pgrst, 'reload schema';

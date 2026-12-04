-- 075: Delete my account.
-- Needs migrations 018, 037, 041, 052 and 073. Deploy the delete-account
-- function after running this.
--
-- A person's rows are never deleted: choirs, memberships, payments and
-- receipts point at them, and some of those links delete along with the row
-- (a choir goes with its admin, a payment with its membership). Instead the
-- personal details are removed and every right is taken away. The login is
-- then disabled by the delete-account Edge Function (a Supabase "soft" delete,
-- which keeps the auth.users row).
--
-- Everything here happens together or not at all. It is refused while the
-- person is the only Super Admin, or the only Admin of an active choir.
-- Safe to run again for the same person.

alter table public.users add column if not exists deleted_at timestamptz;

create or replace function public.anonymize_account(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
       select 1 from public.users where id = p_user and role::text = 'superAdmin'
     ) and not exists (
       select 1 from public.users
       where id <> p_user and role::text = 'superAdmin'
         and coalesce(is_active, true)
     ) then
    raise exception 'last_super_admin' using errcode = 'P0001';
  end if;

  -- Ending the memberships ends choir, leader and treasurer rights. The guard
  -- from migration 052 passes each Admin seat to another Admin, and refuses
  -- if there is none.
  update public.choir_members
  set status = 'inactive'
  where user_id = p_user and status <> 'inactive';

  -- A choir can name an admin who has no Admin membership.
  if exists (
    select 1 from public.choirs
    where admin_id = p_user and coalesce(is_active, true)
  ) then
    raise exception 'This is the last active Admin of the choir. Appoint another Admin first.'
      using errcode = 'P0001';
  end if;

  update public.choirs set leader_id = null where leader_id = p_user;

  -- Things that only matter to the person themselves.
  delete from public.choir_join_requests
  where user_id = p_user and status = 'pending';
  update public.choir_join_requests set message = null where user_id = p_user;

  -- A waiting request to register a choir must not be approved later: that
  -- would make this person its Admin. Contact details go from every request.
  update public.choir_registration_requests
  set status = 'cancelled'
  where requested_by = p_user and status = 'pending';
  update public.choir_registration_requests
  set contact_phone = '', message = ''
  where requested_by = p_user;

  -- Messages keep a copy of the sender's name. The messaging tables are not
  -- installed everywhere.
  if to_regclass('public.messages') is not null then
    execute 'update public.messages set sender_name = ''Deleted user''
             where sender_id = $1' using p_user;
  end if;
  if to_regclass('public.message_replies') is not null then
    execute 'update public.message_replies set sender_name = ''Deleted user''
             where sender_id = $1' using p_user;
  end if;

  delete from public.music_favorites where user_id = p_user;
  delete from public.notifications where user_id = p_user;

  -- The app finds a profile by email, so the real address must go. That also
  -- lets the person sign up again.
  update public.users
  set full_name = 'Deleted user',
      email = 'deleted-' || p_user::text || '@deleted.invalid',
      phone_number = '',
      profile_image_url = null,
      role = 'choirMember',
      is_active = false,
      deleted_at = coalesce(deleted_at, now())
  where id = p_user;
end;
$$;

-- Only the server may call this: it takes any user id.
revoke all on function public.anonymize_account(uuid) from public, anon, authenticated;
grant execute on function public.anonymize_account(uuid) to service_role;

-- A deleted account can never be given a choir. This also stops an approval
-- from a screen that was loaded before the account was deleted.
create or replace function public.refuse_deleted_choir_owner()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  new_admin uuid := new.admin_id;
  new_leader uuid := new.leader_id;
begin
  -- On an update, only a seat that changes hands is checked.
  if tg_op = 'UPDATE' then
    if new.admin_id is not distinct from old.admin_id then
      new_admin := null;
    end if;
    if new.leader_id is not distinct from old.leader_id then
      new_leader := null;
    end if;
  end if;

  if exists (
    select 1 from public.users
    where id in (new_admin, new_leader) and deleted_at is not null
  ) then
    raise exception 'That account has been deleted' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists choirs_refuse_deleted_owner on public.choirs;
create trigger choirs_refuse_deleted_owner
  before insert or update of admin_id, leader_id on public.choirs
  for each row execute function public.refuse_deleted_choir_owner();

revoke all on function public.refuse_deleted_choir_owner() from public;

notify pgrst, 'reload schema';

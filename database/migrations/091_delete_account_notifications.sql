-- 091: Deleting an account also removes the person's in-app notifications.
-- Needs migrations 037 and 075. Safe to run again. Accounts deleted before this
-- are not touched.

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
  delete from public.app_notifications where user_id = p_user;
  -- The older notifications table is not installed everywhere.
  if to_regclass('public.notifications') is not null then
    execute 'delete from public.notifications where user_id = $1' using p_user;
  end if;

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

notify pgrst, 'reload schema';

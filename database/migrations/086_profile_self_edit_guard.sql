-- 086: A person editing their own profile can no longer switch their own
-- account on or off, and the email on the profile follows the login.
-- Needs migrations 003 and 040. Run it BEFORE deploying the app that uses it.
-- Nobody's data is changed.
--
-- 1. Until now the only column a person could not change on their own
--    profile row was the role. They could also set is_active (the "this
--    account is switched off" flag) and write any email. Now, for a person
--    editing their own row (not a Super Admin, who manages accounts):
--      * is_active, id and created_at cannot change;
--      * email can only be set to the address the login system already holds,
--        so an unconfirmed address can never land on the profile.
-- 2. When the login's email changes (after the person confirms it), the
--    profile row follows automatically.
--
-- To see profiles whose email already differs from the login, run:
--   select u.id, u.email as profile_email, a.email as login_email
--   from public.users u join auth.users a on a.id = u.id
--   where lower(u.email) is distinct from lower(a.email);

create or replace function public.guard_user_self_edit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or auth.uid() <> old.id then
    return new;   -- the system, or an admin managing someone else's account
  end if;
  if exists (select 1 from public.users where id = auth.uid() and role::text = 'superAdmin') then
    return new;
  end if;
  if new.id is distinct from old.id
     or new.is_active is distinct from old.is_active
     or new.created_at is distinct from old.created_at then
    raise exception 'You cannot change that on your own account' using errcode = '42501';
  end if;
  if new.email is distinct from old.email
     and lower(coalesce(new.email, '')) is distinct from
         lower(coalesce((select a.email from auth.users a where a.id = old.id), '')) then
    raise exception 'The email changes only after it is confirmed' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists users_guard_self_edit on public.users;
create trigger users_guard_self_edit
  before update on public.users
  for each row execute function public.guard_user_self_edit();

create or replace function public.sync_profile_email()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.email is distinct from old.email and new.email is not null then
    update public.users set email = new.email where id = new.id;
  end if;
  return new;
end;
$$;

drop trigger if exists auth_users_sync_profile_email on auth.users;
create trigger auth_users_sync_profile_email
  after update of email on auth.users
  for each row execute function public.sync_profile_email();

notify pgrst, 'reload schema';

-- Account roles (Super Admin, Admin, Choir Leader, Member).
--
-- Until now the policy "Admins can manage all users" let any account Admin
-- change anyone's role, including their own to Super Admin. From here only a
-- Super Admin can change an account role, whichever way it is attempted:
--   * a trigger refuses the change for everyone else, and
--   * set_user_role() is the way the app does it, which also stops a Super
--     Admin changing their own role and tells the person it happened.
-- Changes made from the Supabase SQL editor (no signed-in user) still work, so
-- the first Super Admin can always be set there.

create or replace function public.guard_user_role()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.role is distinct from old.role and auth.uid() is not null then
    if not exists (
      select 1 from public.users
      where id = auth.uid() and role::text = 'superAdmin'
    ) then
      raise exception 'Only a Super Admin can change account roles'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists users_guard_role on public.users;
create trigger users_guard_role
  before update on public.users
  for each row execute function public.guard_user_role();

create or replace function public.set_user_role(p_user uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
  old_role text;
begin
  if me is null or not exists (
    select 1 from public.users where id = me and role::text = 'superAdmin'
  ) then
    raise exception 'Only a Super Admin can change account roles'
      using errcode = '42501';
  end if;

  if p_role not in ('superAdmin', 'admin', 'choirLeader', 'choirMember') then
    raise exception 'Unknown role %', p_role using errcode = '22023';
  end if;

  if p_user = me then
    raise exception 'You cannot change your own role' using errcode = '42501';
  end if;

  select role::text into old_role from public.users where id = p_user;
  if not found then
    raise exception 'User not found' using errcode = 'P0002';
  end if;
  if old_role = p_role then
    return;
  end if;

  -- format(%L) so this works whether the column is text or an enum.
  execute format(
    'update public.users set role = %L where id = %L', p_role, p_user
  );

  -- Tell the person. The notification function comes from migration 037; if
  -- that has not been run yet, the role change still goes through.
  begin
    perform public.notify_users(
      array[p_user], null::uuid, 'role_changed'::text,
      'Your account role changed'::text, p_role, null::uuid
    );
  exception when undefined_function then
    null;
  end;
end;
$$;

revoke all on function public.set_user_role(uuid, text) from public;
grant execute on function public.set_user_role(uuid, text) to authenticated;

notify pgrst, 'reload schema';

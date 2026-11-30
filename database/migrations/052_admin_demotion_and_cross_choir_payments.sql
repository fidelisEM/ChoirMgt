-- 052: Admin demotion, and cross-choir payment recording.
-- Needs migrations 022 and 046; the demotion notice uses 037 when installed.
--
-- 1. A choir always keeps an active Admin. A member stops being an Admin when
--    their role is changed away from 'admin' (and 'admin' is not among their
--    extra roles), when they are suspended or made inactive, or when they are
--    removed. If they were the last active Admin of the choir the change is
--    refused until another Admin is appointed. Otherwise, if the choir listed
--    them as its admin, another active Admin takes that place at once, so
--    every right that came from being the choir's admin ends in the same
--    moment. The person's account, memberships and history are not touched.
--    Rights are checked against these tables on every request, so nobody has
--    to sign out for a demotion to apply.
--
-- 2. A payment's member must belong to the payment's choir.
--
-- 3. scope_members also returns the member's user id, so a Treasurer can record
--    a payment for a member of another choir in their unit.

create or replace function public.member_is_admin(p_role text, p_meta jsonb)
returns boolean
language sql
immutable
as $$
  select coalesce(p_role = 'admin', false)
      or coalesce(p_meta -> 'extra_roles' @> '"admin"'::jsonb, false);
$$;

create or replace function public.guard_choir_admin_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  was_admin boolean;
  is_admin boolean;
  successor uuid;
begin
  was_admin := old.status = 'active'
    and public.member_is_admin(old.role::text, old.metadata::jsonb);

  if tg_op = 'DELETE' then
    is_admin := false;
  else
    is_admin := new.status = 'active'
      and public.member_is_admin(new.role::text, new.metadata::jsonb);
  end if;

  if was_admin and not is_admin then
    select m.user_id into successor
    from public.choir_members m
    where m.choir_id = old.choir_id
      and m.id <> old.id
      and m.status = 'active'
      and m.user_id is not null
      and public.member_is_admin(m.role::text, m.metadata::jsonb)
    order by m.join_date, m.id
    limit 1;

    if successor is null then
      raise exception 'This is the last active Admin of the choir. Appoint another Admin first.'
        using errcode = 'P0001';
    end if;

    -- The choir's recorded admin passes to the other Admin straight away.
    update public.choirs
    set admin_id = successor
    where id = old.choir_id and admin_id = old.user_id;

    -- A choir's leader has every right too, and many choirs name the same
    -- person as admin and leader. Unless they are still a Leader by role, that
    -- seat passes on as well, so nothing of the Admin's authority is left.
    if tg_op = 'DELETE'
       or not (new.role = 'leader'
               or coalesce(new.metadata::jsonb -> 'extra_roles' @> '"leader"'::jsonb, false)) then
      update public.choirs
      set leader_id = successor
      where id = old.choir_id and leader_id = old.user_id;
    end if;

    -- Tell the person. Skipped when notifications are not set up.
    begin
      perform public.notify_users(
        array[old.user_id], old.choir_id, 'message'::text,
        'Your Admin role was removed'::text,
        'You are no longer an Admin of this choir. Your account and history are unchanged.'::text,
        null::uuid
      );
    exception when undefined_function or undefined_table then
      null;
    end;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists choir_members_guard_admin on public.choir_members;
create trigger choir_members_guard_admin
  before update or delete on public.choir_members
  for each row execute function public.guard_choir_admin_change();

revoke all on function public.guard_choir_admin_change() from public;
revoke all on function public.member_is_admin(text, jsonb) from public;
grant execute on function public.member_is_admin(text, jsonb) to authenticated;

-- ------------------------------------------------ payments: member in choir
create or replace function public.check_payment_member()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  member_choir uuid;
begin
  if new.member_id is null then
    return new;
  end if;
  select choir_id into member_choir
  from public.choir_members where id = new.member_id;
  if member_choir is distinct from new.choir_id then
    raise exception 'That member does not belong to this choir'
      using errcode = '22023';
  end if;
  return new;
end;
$$;

drop trigger if exists payments_check_member on public.payments;
create trigger payments_check_member
  before insert on public.payments
  for each row execute function public.check_payment_member();

revoke all on function public.check_payment_member() from public;

-- --------------------------------------------------- scope_members: user id
drop function if exists public.scope_members(uuid, text);

create or replace function public.scope_members(p_anchor uuid, p_level text)
returns table (
  member_id uuid, choir_id uuid, choir_name text, full_name text,
  registration_number text, role text, voice_part text, user_id uuid
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed to see this unit' using errcode = '42501';
  end if;
  return query
    select cm.id, cm.choir_id, c.name::text,
           coalesce(nullif(u.full_name, ''), cm.registration_number)::text,
           cm.registration_number::text, cm.role::text,
           (cm.metadata::jsonb ->> 'voice_part')::text, cm.user_id
    from public.choir_members cm
    join public.choirs c on c.id = cm.choir_id
    left join public.users u on u.id = cm.user_id
    where cm.status = 'active'
      and public.unit_key(c.id, p_level) is not null
      and public.unit_key(c.id, p_level) = public.unit_key(p_anchor, p_level)
    order by c.name, 4;
end;
$$;

grant execute on function public.scope_members(uuid, text) to authenticated;

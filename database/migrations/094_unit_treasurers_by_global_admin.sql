-- 094: Only a global Admin can appoint a treasurer above choir level.
-- Needs migrations 012 and 046. Safe to run again. No data is changed.
--
-- A parish, decania, jimbo or taifa treasurer is a member whose level is above
-- 'choir' and whose position is Treasurer or Assistant Treasurer. Anyone who
-- could edit members could set both, on themselves too, and so reach other
-- choirs' money. Giving that authority (adding it, moving it to another person,
-- choir or level, or reactivating someone who has it) now needs a global Admin.
-- Taking it away is still open to whoever manages the choir's members.
-- Changes made without a signed-in user (SQL Editor, scheduled jobs, the
-- server) are not restricted.
--
-- Treasurers appointed BEFORE this keep their authority. List and check them:
--   select u.full_name, u.email, c.name as choir, m.level,
--          m.metadata::jsonb ->> 'position' as position
--   from public.choir_members m
--   join public.choirs c on c.id = m.choir_id
--   left join public.users u on u.id = m.user_id
--   where m.status::text = 'active' and public.level_rank(m.level::text) > 0
--     and lower(trim(coalesce(m.metadata::jsonb ->> 'position', '')))
--         in ('treasurer', 'assistant treasurer');

create or replace function public.guard_unit_treasurer()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  holds boolean;
  held boolean := false;
begin
  holds := new.status::text = 'active'
    and public.level_rank(new.level::text) > 0
    and lower(trim(coalesce(new.metadata::jsonb ->> 'position', '')))
        in ('treasurer', 'assistant treasurer');
  if not coalesce(holds, false) then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    held := old.status::text = 'active'
      and public.level_rank(old.level::text) > 0
      and lower(trim(coalesce(old.metadata::jsonb ->> 'position', '')))
          in ('treasurer', 'assistant treasurer')
      and old.user_id is not distinct from new.user_id
      and old.choir_id = new.choir_id
      and old.level::text = new.level::text;
  end if;

  -- Saving a treasurer's other details changes nothing about their authority.
  if coalesce(held, false) or auth.uid() is null or public.is_users_table_admin() then
    return new;
  end if;

  raise exception 'Only a system Admin can appoint a treasurer above choir level'
    using errcode = '42501';
end;
$$;
revoke all on function public.guard_unit_treasurer() from public, anon, authenticated;

drop trigger if exists choir_members_guard_unit_treasurer on public.choir_members;
create trigger choir_members_guard_unit_treasurer
  before insert or update on public.choir_members
  for each row execute function public.guard_unit_treasurer();

notify pgrst, 'reload schema';

-- People an admin or choir leader can add to a choir: anyone who is not a
-- member of any choir and has no waiting request to join one.
--
-- This runs as SECURITY DEFINER because row level security hides other
-- choirs' members and other people's join requests from the caller, which
-- made the app think everybody was free to add.
-- Only global admins and the admin/leader of some choir get results.
create or replace function public.users_available_to_add(search_term text default '')
returns setof public.users
language sql
stable
security definer
set search_path = public
as $$
  select u.*
  from public.users u
  where (
      public.is_users_table_admin()
      or exists (
        select 1 from public.choirs c
        where c.admin_id = auth.uid() or c.leader_id = auth.uid()
      )
    )
    and not exists (select 1 from public.choir_members m where m.user_id = u.id)
    and not exists (
      select 1 from public.choir_join_requests r
      where r.user_id = u.id and r.status = 'pending'
    )
    and (
      coalesce(trim(search_term), '') = ''
      or u.full_name ilike '%' || trim(search_term) || '%'
      or u.email ilike '%' || trim(search_term) || '%'
    )
  order by u.full_name
  limit 50;
$$;

revoke all on function public.users_available_to_add(text) from public;
grant execute on function public.users_available_to_add(text) to authenticated;

-- Make the API pick the new function up straight away.
notify pgrst, 'reload schema';

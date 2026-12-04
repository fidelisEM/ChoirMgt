-- People an admin or choir leader can add to a choir: anyone who is not a
-- member of any choir and has no waiting request to join one.
--
-- Runs as SECURITY DEFINER because row level security hides other choirs'
-- members and other people's join requests from the caller.
-- Only global admins and the admin/leader of some choir get results.
--
-- A person can have more than one row in public.users (an imported member
-- plus the account they registered with, same email). So "already in a choir"
-- is decided per email, and each email is listed once, preferring the row
-- that can actually sign in.
create or replace function public.users_available_to_add(search_term text default '')
returns setof public.users
language sql
stable
security definer
set search_path = public
as $$
  select s.*
  from (
    select distinct on (lower(coalesce(nullif(trim(u.email), ''), u.id::text))) u.*
    from public.users u
    where (
        public.is_users_table_admin()
        or exists (
          select 1 from public.choirs c
          where c.admin_id = auth.uid() or c.leader_id = auth.uid()
        )
      )
      and not exists (
        select 1
        from public.choir_members m
        join public.users mu on mu.id = m.user_id
        where mu.id = u.id
           or (nullif(trim(u.email), '') is not null
               and lower(mu.email) = lower(u.email))
      )
      and not exists (
        select 1
        from public.choir_join_requests r
        join public.users ru on ru.id = r.user_id
        where r.status = 'pending'
          and (ru.id = u.id
               or (nullif(trim(u.email), '') is not null
                   and lower(ru.email) = lower(u.email)))
      )
      and (
        coalesce(trim(search_term), '') = ''
        or u.full_name ilike '%' || trim(search_term) || '%'
        or u.email ilike '%' || trim(search_term) || '%'
      )
    order by
      lower(coalesce(nullif(trim(u.email), ''), u.id::text)),
      (exists (select 1 from auth.users a where a.id = u.id)) desc,
      u.created_at
  ) s
  order by s.full_name
  limit 50;
$$;

revoke all on function public.users_available_to_add(text) from public;
grant execute on function public.users_available_to_add(text) to authenticated;

-- Make the API pick the new function up straight away.
notify pgrst, 'reload schema';

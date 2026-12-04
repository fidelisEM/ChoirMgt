-- Promoting the test account to the new 'superAdmin' role (see migration
-- 011) revealed that several RLS policies/functions check `role = 'admin'`
-- literally, instead of going through the app's role hierarchy. Since
-- Super Admin is meant to be a superset of Admin everywhere, not just for
-- music, fix this at the function level so every policy built on top of
-- these functions inherits the fix automatically.

create or replace function public.is_admin()
returns boolean
language sql
stable security definer
as $function$
    select exists (
        select 1 from public.user_profiles
        where id = auth.uid() and role in ('admin', 'superAdmin')
    );
$function$;

create or replace function public.is_users_table_admin()
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.users where id = auth.uid() and role in ('admin', 'superAdmin')
  );
$function$;

-- These two policies inline the check instead of calling is_admin()/
-- is_users_table_admin(), so they need the same fix directly.
drop policy if exists "Admins can insert choirs" on public.choirs;
create policy "Admins can insert choirs"
  on public.choirs
  for insert
  to authenticated
  with check (
    admin_id = auth.uid()
    and exists (
      select 1 from users
      where users.id = auth.uid()
        and users.role = any (array['superAdmin', 'admin', 'choirLeader']::text[])
    )
  );

drop policy if exists "Only admins can delete choirs" on public.choirs;
create policy "Only admins can delete choirs"
  on public.choirs
  for delete
  to authenticated
  using (
    admin_id = auth.uid()
    and exists (
      select 1 from users
      where users.id = auth.uid()
        and users.role = any (array['superAdmin', 'admin']::text[])
    )
  );

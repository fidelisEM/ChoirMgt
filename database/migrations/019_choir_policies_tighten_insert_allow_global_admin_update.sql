-- Two gaps found in the choirs policies:
--
-- 1. "Authenticated users can create choirs" allows any signed-in user to insert a
--    choir (with check auth.uid() is not null). Policies are OR-ed, so it also made
--    "Admins can insert choirs" pointless: a brand-new member could create a choir.
--    Dropping it leaves only the stricter policy: admin_id must be the caller and
--    the caller's role must be superAdmin, admin or choirLeader.
--
-- 2. Only a choir's own admin_id / leader_id could update it, so a global admin
--    could not edit other people's choirs. Add the same is_users_table_admin()
--    check the payments and attendance policies use (migration 012 / 015).

drop policy if exists "Authenticated users can create choirs" on public.choirs;

drop policy if exists "Global admins can update choirs" on public.choirs;
create policy "Global admins can update choirs" on public.choirs
  for update using (public.is_users_table_admin());

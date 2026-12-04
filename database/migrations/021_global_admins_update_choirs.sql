-- Lets global admins and super admins edit any choir, which includes handing
-- it to a different choir admin (choirs.admin_id) from the member roles screen.
-- Other update rights (the choir's own admin and leader) are unchanged.
drop policy if exists "Global admins can update choirs" on public.choirs;
create policy "Global admins can update choirs" on public.choirs
  for update to authenticated
  using (public.is_users_table_admin())
  with check (public.is_users_table_admin());

notify pgrst, 'reload schema';

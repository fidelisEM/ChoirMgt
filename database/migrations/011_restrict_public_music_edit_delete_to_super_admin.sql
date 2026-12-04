-- Only Super Admin (users.role = 'superAdmin') may edit or delete public
-- (shared library) music. Previously any user with users.role = 'admin'
-- could, with no UI gating at all - the Music Library screen showed
-- Edit/Delete to every user regardless of role.
--
-- Choir-scoped music (choir_id is set, managed by that choir's own
-- admin/leader via choir_members.role) is untouched - this only tightens
-- the public-library branch of each policy.

drop policy if exists "Music creators and choir admins can update music" on public.music;
create policy "Music creators and choir admins can update music"
  on public.music
  for update
  to authenticated
  using (
    (
      choir_id is not null
      and exists (
        select 1 from choir_members cm
        where cm.choir_id = music.choir_id
          and cm.user_id = auth.uid()
          and cm.role::text = any (array['admin', 'leader']::text[])
      )
    )
    or (
      is_public = true
      and exists (
        select 1 from users u
        where u.id = auth.uid() and u.role = 'superAdmin'
      )
    )
  );

drop policy if exists "Music creators and choir admins can delete music" on public.music;
create policy "Music creators and choir admins can delete music"
  on public.music
  for delete
  to authenticated
  using (
    (
      choir_id is not null
      and exists (
        select 1 from choir_members cm
        where cm.choir_id = music.choir_id
          and cm.user_id = auth.uid()
          and cm.role::text = any (array['admin', 'leader']::text[])
      )
    )
    or (
      is_public = true
      and exists (
        select 1 from users u
        where u.id = auth.uid() and u.role = 'superAdmin'
      )
    )
  );

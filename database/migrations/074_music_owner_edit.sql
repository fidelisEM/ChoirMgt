-- 074: the person who added a public song can fix it.
-- Needs migrations 011 and 073.
--
-- Anyone can add a song to the shared library, but until now only a super
-- admin could change one, so a typo or a wrong file in your own entry could not
-- be corrected without asking a super admin. A song now remembers who added it
-- (from now on), and that person may EDIT it. DELETING stays with a super admin
-- (and a choir's own admin or leader for the choir's songs): whoever added a
-- public song has to contact an administrator to have it removed. Songs added
-- before this change have no owner and are changed only by a super admin.

alter table public.music
  add column if not exists created_by uuid default auth.uid()
    references public.users(id) on delete set null;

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
    or (created_by is not null and created_by = auth.uid())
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

notify pgrst, 'reload schema';

-- 073: favourite songs belong to each person.
-- Needs the music table (migrations 002 to 010).
--
-- Until now a favourite was one yes/no flag on the song itself (music.is_favorite),
-- shared by everybody. Only a super admin may change a public song, so for
-- everyone else the star appeared to work and was then lost the next time the
-- page loaded, and for a super admin it starred the song for the whole app.
-- Each person now keeps their own list. The old flag is left in place and is
-- no longer read or written.

create table if not exists public.music_favorites (
  user_id uuid not null default auth.uid() references public.users(id) on delete cascade,
  music_id uuid not null references public.music(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, music_id)
);

alter table public.music_favorites enable row level security;

drop policy if exists "favourites read own" on public.music_favorites;
create policy "favourites read own" on public.music_favorites
  for select to authenticated using (user_id = auth.uid());

drop policy if exists "favourites add own" on public.music_favorites;
create policy "favourites add own" on public.music_favorites
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists "favourites remove own" on public.music_favorites;
create policy "favourites remove own" on public.music_favorites
  for delete to authenticated using (user_id = auth.uid());

revoke all on public.music_favorites from anon;
revoke update on public.music_favorites from authenticated;
grant select, insert, delete on public.music_favorites to authenticated;

notify pgrst, 'reload schema';

-- Songs attached to an event (for example the songs to practise at a
-- rehearsal). Everyone in the choir can see them; whoever can organise the
-- event can change them. The title, composer, key and rhythm are copied so the
-- list still reads right if the song is later removed from Our List.
create table if not exists public.event_songs (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  position integer not null default 0,
  song_id uuid references public.choir_songs(id) on delete set null,
  title text not null,
  composer text not null default '',
  musical_key text not null default '',
  rhythm text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists event_songs_event_idx
  on public.event_songs (event_id, position);

alter table public.event_songs enable row level security;

drop policy if exists "See event songs" on public.event_songs;
create policy "See event songs" on public.event_songs
  for select to authenticated
  using (exists (
    select 1 from public.events e
    where e.id = event_songs.event_id
      and public.is_choir_member(e.choir_id)
  ));

drop policy if exists "Add event songs" on public.event_songs;
create policy "Add event songs" on public.event_songs
  for insert to authenticated
  with check (public.can_organize_event(event_id));

drop policy if exists "Change event songs" on public.event_songs;
create policy "Change event songs" on public.event_songs
  for update to authenticated
  using (public.can_organize_event(event_id))
  with check (public.can_organize_event(event_id));

drop policy if exists "Remove event songs" on public.event_songs;
create policy "Remove event songs" on public.event_songs
  for delete to authenticated
  using (public.can_organize_event(event_id));

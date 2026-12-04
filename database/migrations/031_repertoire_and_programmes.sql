-- The choir's own song list ("Our List") and the programme for each service:
-- the order of the Mass or service with the song and who leads each part.
--
-- Everyone in the choir can read both. The people who run events and
-- rehearsals (choir admin, Chairperson, Secretary, Music Director, and their
-- assistants) add, change and delete.
create or replace function public.can_manage_music(p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.choir_can(p_choir, 'manage_events')
      or public.choir_can(p_choir, 'manage_rehearsals');
$$;

revoke all on function public.can_manage_music(uuid) from public;
grant execute on function public.can_manage_music(uuid) to authenticated;

create table if not exists public.choir_songs (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  title text not null,
  composer text not null default '',
  -- The part of the Mass the song is for: entrance, kyrie, gloria...
  category text not null default 'other',
  language text not null default '',
  musical_key text not null default '',
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

-- The same title by the same composer is one song.
create unique index if not exists choir_songs_unique
  on public.choir_songs (choir_id, lower(title), lower(composer));

create index if not exists choir_songs_choir_idx
  on public.choir_songs (choir_id, category);

create table if not exists public.service_programmes (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  title text not null,
  service_date date not null,
  service_time time,
  venue text not null default '',
  notes text not null default '',
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

create index if not exists service_programmes_choir_idx
  on public.service_programmes (choir_id, service_date);

create table if not exists public.programme_items (
  id uuid primary key default gen_random_uuid(),
  programme_id uuid not null references public.service_programmes(id) on delete cascade,
  position integer not null,
  part text not null default 'other',
  -- A song from Our List, or just its title typed in.
  song_id uuid references public.choir_songs(id) on delete set null,
  song_title text not null default '',
  leader text not null default '',
  notes text not null default ''
);

create index if not exists programme_items_programme_idx
  on public.programme_items (programme_id, position);

alter table public.choir_songs enable row level security;
alter table public.service_programmes enable row level security;
alter table public.programme_items enable row level security;

drop policy if exists "Read the choir songs" on public.choir_songs;
create policy "Read the choir songs" on public.choir_songs
  for select using (public.is_choir_member(choir_id));

drop policy if exists "Manage the choir songs" on public.choir_songs;
create policy "Manage the choir songs" on public.choir_songs
  for all
  using (public.can_manage_music(choir_id))
  with check (public.can_manage_music(choir_id));

drop policy if exists "Read service programmes" on public.service_programmes;
create policy "Read service programmes" on public.service_programmes
  for select using (public.is_choir_member(choir_id));

drop policy if exists "Manage service programmes" on public.service_programmes;
create policy "Manage service programmes" on public.service_programmes
  for all
  using (public.can_manage_music(choir_id))
  with check (public.can_manage_music(choir_id));

drop policy if exists "Read programme items" on public.programme_items;
create policy "Read programme items" on public.programme_items
  for select using (
    exists (
      select 1 from public.service_programmes p
      where p.id = programme_items.programme_id
        and public.is_choir_member(p.choir_id)
    )
  );

drop policy if exists "Manage programme items" on public.programme_items;
create policy "Manage programme items" on public.programme_items
  for all
  using (
    exists (
      select 1 from public.service_programmes p
      where p.id = programme_items.programme_id
        and public.can_manage_music(p.choir_id)
    )
  )
  with check (
    exists (
      select 1 from public.service_programmes p
      where p.id = programme_items.programme_id
        and public.can_manage_music(p.choir_id)
    )
  );

notify pgrst, 'reload schema';

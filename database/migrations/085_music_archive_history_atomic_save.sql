-- 085: Music: songs and programmes are archived with a reason, never deleted;
-- every change is kept in a history; a programme's parts are saved in one step.
-- Needs migrations 031, 033, 034 and 035. Run it BEFORE deploying the app that
-- uses it. Existing songs, programmes and parts are not changed.
--
-- 1. Deleting a song or a programme is refused by the database (the choir
--    being deleted as a whole still removes them). They are archived instead,
--    with a reason, and can be restored. Songs already used in programmes and
--    events stay readable there.
-- 2. music_history records who added, edited, archived or restored a song or
--    programme, and who replaced a programme's parts. Triggers write it, so
--    nobody can skip it; only people who manage music can read it.
-- 3. save_programme_items replaces a programme's parts in ONE transaction, so
--    a failure half-way can no longer leave a programme empty.
-- 4. set_songs_archived archives or restores several songs all or nothing.

alter table public.choir_songs
  add column if not exists archived_reason text,
  add column if not exists archived_at timestamptz,
  add column if not exists archived_by uuid references public.users(id);

alter table public.service_programmes
  add column if not exists archived boolean not null default false,
  add column if not exists archived_reason text,
  add column if not exists archived_at timestamptz,
  add column if not exists archived_by uuid references public.users(id);

create index if not exists service_programmes_active_idx
  on public.service_programmes (choir_id, service_date desc) where not archived;

create table if not exists public.music_history (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  kind text not null check (kind in ('song', 'programme')),
  ref_id uuid not null,
  title text not null default '',
  action text not null check (action in ('added', 'edited', 'archived', 'restored', 'parts_changed')),
  reason text,
  actor_id uuid,
  created_at timestamptz not null default now()
);
create index if not exists music_history_choir_idx
  on public.music_history (choir_id, created_at desc);
create index if not exists music_history_ref_idx
  on public.music_history (ref_id, created_at desc);

alter table public.music_history enable row level security;
drop policy if exists "Music managers read the history" on public.music_history;
create policy "Music managers read the history" on public.music_history
  for select to authenticated using (public.can_manage_music(choir_id));
revoke insert, update, delete on public.music_history from authenticated, anon;

-- No deleting, unless the whole choir is going.
create or replace function public.music_block_delete()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.choirs where id = old.choir_id) then
    raise exception 'Songs and programmes are archived, not deleted' using errcode = 'P0001';
  end if;
  return old;
end;
$$;
drop trigger if exists choir_songs_no_delete on public.choir_songs;
create trigger choir_songs_no_delete before delete on public.choir_songs
  for each row execute function public.music_block_delete();
drop trigger if exists service_programmes_no_delete on public.service_programmes;
create trigger service_programmes_no_delete before delete on public.service_programmes
  for each row execute function public.music_block_delete();

-- Archiving needs a reason (given by the functions below through a setting
-- that lives for the one transaction); the who and when are filled in here.
create or replace function public.music_archive_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  why text := nullif(trim(coalesce(current_setting('app.music_reason', true), '')), '');
begin
  if new.archived and not old.archived then
    if why is null then
      raise exception 'Say why it is being archived' using errcode = 'P0001';
    end if;
    new.archived_reason := why;
    new.archived_at := now();
    new.archived_by := auth.uid();
  elsif old.archived and not new.archived then
    new.archived_reason := null;
    new.archived_at := null;
    new.archived_by := null;
  end if;
  return new;
end;
$$;
drop trigger if exists choir_songs_archive_guard on public.choir_songs;
create trigger choir_songs_archive_guard before update on public.choir_songs
  for each row execute function public.music_archive_guard();
drop trigger if exists service_programmes_archive_guard on public.service_programmes;
create trigger service_programmes_archive_guard before update on public.service_programmes
  for each row execute function public.music_archive_guard();

-- The history, from the rows themselves.
create or replace function public.music_log()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  k text := case tg_table_name when 'choir_songs' then 'song' else 'programme' end;
  a text;
  why text := nullif(trim(coalesce(current_setting('app.music_reason', true), '')), '');
begin
  if tg_op = 'INSERT' then
    a := 'added';
  elsif new.archived and not old.archived then
    a := 'archived';
  elsif old.archived and not new.archived then
    a := 'restored';
  elsif to_jsonb(new) - 'archived_reason' - 'archived_at' - 'archived_by'
        is distinct from to_jsonb(old) - 'archived_reason' - 'archived_at' - 'archived_by' then
    a := 'edited';
  else
    return new;
  end if;
  insert into public.music_history (choir_id, kind, ref_id, title, action, reason, actor_id)
  values (new.choir_id, k, new.id, new.title, a, case when a in ('archived', 'restored') then why end, auth.uid());
  return new;
end;
$$;
drop trigger if exists choir_songs_log on public.choir_songs;
create trigger choir_songs_log after insert or update on public.choir_songs
  for each row execute function public.music_log();
drop trigger if exists service_programmes_log on public.service_programmes;
create trigger service_programmes_log after insert or update on public.service_programmes
  for each row execute function public.music_log();

-- Several songs archived or restored together, all or nothing.
create or replace function public.set_songs_archived(p_ids uuid[], p_archived boolean, p_reason text default null)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  if auth.uid() is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.choir_songs s
    where s.id = any (p_ids) and not public.can_manage_music(s.choir_id)
  ) then
    raise exception 'You cannot manage this music' using errcode = '42501';
  end if;
  if p_archived and nullif(trim(coalesce(p_reason, '')), '') is null then
    raise exception 'Say why it is being archived' using errcode = 'P0001';
  end if;
  perform set_config('app.music_reason', coalesce(p_reason, ''), true);
  update public.choir_songs set archived = p_archived
  where id = any (p_ids) and archived is distinct from p_archived;
  get diagnostics n = row_count;
  perform set_config('app.music_reason', '', true);
  return n;
end;
$$;

create or replace function public.set_programme_archived(p_id uuid, p_archived boolean, p_reason text default null)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  c uuid;
begin
  select choir_id into c from public.service_programmes where id = p_id;
  if c is null or auth.uid() is null or not public.can_manage_music(c) then
    raise exception 'You cannot manage this music' using errcode = '42501';
  end if;
  if p_archived and nullif(trim(coalesce(p_reason, '')), '') is null then
    raise exception 'Say why it is being archived' using errcode = 'P0001';
  end if;
  perform set_config('app.music_reason', coalesce(p_reason, ''), true);
  update public.service_programmes set archived = p_archived where id = p_id;
  perform set_config('app.music_reason', '', true);
  return true;
end;
$$;

-- A programme's parts, replaced in one go. p_items is a JSON list in the
-- order wanted; each has part, song_id, song_title, composer, musical_key,
-- songs, leader and notes.
create or replace function public.save_programme_items(p_programme uuid, p_items jsonb)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  c uuid;
  t text;
  n integer := 0;
begin
  select choir_id, title into c, t from public.service_programmes where id = p_programme;
  if c is null or auth.uid() is null or not public.can_manage_music(c) then
    raise exception 'You cannot manage this music' using errcode = '42501';
  end if;
  if jsonb_typeof(coalesce(p_items, '[]'::jsonb)) <> 'array' then
    raise exception 'The parts must be a list' using errcode = 'P0001';
  end if;
  delete from public.programme_items where programme_id = p_programme;
  insert into public.programme_items
    (programme_id, position, part, song_id, song_title, composer, musical_key, songs, leader, notes)
  select p_programme, (o.ord - 1)::int,
         coalesce(nullif(o.item ->> 'part', ''), 'other'),
         nullif(o.item ->> 'song_id', '')::uuid,
         coalesce(o.item ->> 'song_title', ''),
         coalesce(o.item ->> 'composer', ''),
         coalesce(o.item ->> 'musical_key', ''),
         coalesce(o.item -> 'songs', '[]'::jsonb),
         coalesce(o.item ->> 'leader', ''),
         coalesce(o.item ->> 'notes', '')
  from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) with ordinality as o(item, ord);
  get diagnostics n = row_count;
  insert into public.music_history (choir_id, kind, ref_id, title, action, actor_id)
  values (c, 'programme', p_programme, t, 'parts_changed', auth.uid());
  return n;
end;
$$;

revoke all on function public.set_songs_archived(uuid[], boolean, text) from public, anon;
revoke all on function public.set_programme_archived(uuid, boolean, text) from public, anon;
revoke all on function public.save_programme_items(uuid, jsonb) from public, anon;
grant execute on function public.set_songs_archived(uuid[], boolean, text) to authenticated;
grant execute on function public.set_programme_archived(uuid, boolean, text) to authenticated;
grant execute on function public.save_programme_items(uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';

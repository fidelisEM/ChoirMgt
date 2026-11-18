-- Phase 6: choir community. A member directory that shows only basic details
-- and only for people who agree to be listed, a photo and video gallery where
-- a leader approves what members submit, and certificates.

-- ----------------------------------------------------------- directory
-- Members decide whether they appear. The directory returns a name, a photo
-- and the voice part and nothing else (no email, phone or payments).
alter table public.choir_members
  add column if not exists show_in_directory boolean not null default true;

create or replace function public.choir_directory(p_choir uuid)
returns table (
  user_id uuid,
  full_name text,
  profile_image_url text,
  voice_part text
)
language sql
stable
security definer
set search_path = public
as $$
  select u.id, u.full_name, u.profile_image_url,
         (m.metadata::jsonb) ->> 'voice_part'
  from public.choir_members m
  join public.users u on u.id = m.user_id
  where m.choir_id = p_choir
    and m.show_in_directory
    and m.status = 'active'
    and public.is_choir_member(p_choir)
  order by u.full_name;
$$;

create or replace function public.set_directory_visibility(
  p_choir uuid,
  p_visible boolean
)
returns void
language sql
security definer
set search_path = public
as $$
  update public.choir_members
  set show_in_directory = p_visible
  where choir_id = p_choir and user_id = auth.uid();
$$;

revoke all on function public.choir_directory(uuid) from public;
revoke all on function public.set_directory_visibility(uuid, boolean) from public;
grant execute on function public.choir_directory(uuid) to authenticated;
grant execute on function public.set_directory_visibility(uuid, boolean) to authenticated;

-- ------------------------------------------------------------- gallery
-- Whoever runs events or committee activities moderates the gallery.
create or replace function public.can_moderate_gallery(p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.choir_can(p_choir, 'manage_events')
      or public.choir_can(p_choir, 'manage_committee_events');
$$;

revoke all on function public.can_moderate_gallery(uuid) from public;
grant execute on function public.can_moderate_gallery(uuid) to authenticated;

create table if not exists public.gallery_items (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  album text not null default 'General',
  caption text not null default '',
  kind text not null check (kind in ('photo', 'video')),
  -- A photo is a file in the private choir-gallery bucket; a video is a link.
  file_path text,
  video_url text,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  uploaded_by uuid not null references public.users(id),
  created_at timestamptz not null default now()
);

create index if not exists gallery_items_choir_idx
  on public.gallery_items (choir_id, status, created_at desc);

alter table public.gallery_items enable row level security;

-- Members see what has been approved, and their own submissions.
drop policy if exists "See the gallery" on public.gallery_items;
create policy "See the gallery" on public.gallery_items
  for select using (
    (status = 'approved' and public.is_choir_member(choir_id))
    or uploaded_by = auth.uid()
    or public.can_moderate_gallery(choir_id)
  );

drop policy if exists "Add to the gallery" on public.gallery_items;
create policy "Add to the gallery" on public.gallery_items
  for insert with check (
    uploaded_by = auth.uid()
    and public.is_choir_member(choir_id)
    and (status = 'pending' or public.can_moderate_gallery(choir_id))
  );

drop policy if exists "Moderate the gallery" on public.gallery_items;
create policy "Moderate the gallery" on public.gallery_items
  for update using (public.can_moderate_gallery(choir_id));

drop policy if exists "Remove from the gallery" on public.gallery_items;
create policy "Remove from the gallery" on public.gallery_items
  for delete using (
    public.can_moderate_gallery(choir_id) or uploaded_by = auth.uid()
  );

-- Photo files live in a private bucket, in a folder named after the choir.
-- CASE keeps the choir check from running on files in other buckets.
insert into storage.buckets (id, name, public)
values ('choir-gallery', 'choir-gallery', false)
on conflict (id) do nothing;

drop policy if exists "Choir members read gallery files" on storage.objects;
create policy "Choir members read gallery files" on storage.objects
  for select using (
    case when bucket_id = 'choir-gallery'
      then public.is_choir_member(((storage.foldername(name))[1])::uuid)
      else false end
  );

drop policy if exists "Choir members add gallery files" on storage.objects;
create policy "Choir members add gallery files" on storage.objects
  for insert with check (
    case when bucket_id = 'choir-gallery'
      then public.is_choir_member(((storage.foldername(name))[1])::uuid)
      else false end
  );

drop policy if exists "Remove gallery files" on storage.objects;
create policy "Remove gallery files" on storage.objects
  for delete using (
    case when bucket_id = 'choir-gallery'
      then (owner = auth.uid()
            or public.can_moderate_gallery(((storage.foldername(name))[1])::uuid))
      else false end
  );

-- -------------------------------------------------------- certificates
create sequence if not exists public.certificate_number_seq;

create table if not exists public.certificates (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  kind text not null default 'appreciation'
    check (kind in ('membership', 'attendance', 'appreciation', 'completion', 'other')),
  title text not null,
  note text not null default '',
  issued_on date not null default current_date,
  certificate_no text not null unique default (
    'CERT-' || to_char(now(), 'YYYY') || '-'
    || lpad(nextval('public.certificate_number_seq')::text, 5, '0')
  ),
  issued_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

create index if not exists certificates_user_idx on public.certificates (user_id);
create index if not exists certificates_choir_idx on public.certificates (choir_id);

alter table public.certificates enable row level security;

-- A member sees their own certificates; the people who manage members see and
-- issue them for the choir.
drop policy if exists "See certificates" on public.certificates;
create policy "See certificates" on public.certificates
  for select using (
    user_id = auth.uid() or public.choir_can(choir_id, 'manage_members')
  );

drop policy if exists "Issue certificates" on public.certificates;
create policy "Issue certificates" on public.certificates
  for insert with check (
    issued_by = auth.uid() and public.choir_can(choir_id, 'manage_members')
  );

drop policy if exists "Withdraw certificates" on public.certificates;
create policy "Withdraw certificates" on public.certificates
  for delete using (public.choir_can(choir_id, 'manage_members'));

notify pgrst, 'reload schema';

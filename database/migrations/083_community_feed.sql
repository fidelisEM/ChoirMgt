-- 083: Community: a feed of posts with reactions and comments, official
-- announcements with pinning and expiry, prayer and welfare posts that are not
-- public by default, small groups, reports and moderation, guidelines, and
-- private storage for pictures and documents.
-- Needs migrations 001 (messages), 029 and 037. Run it BEFORE deploying the
-- app that uses it. Existing messages, gallery, directory and certificates are
-- kept as they are, with the two tightenings listed below.
--
-- What it reuses: official announcements stay in the existing messages table
-- (announcement, reminder and urgent types), which gains pinning and an
-- expiry. Notifications use the existing in-app system. The member directory
-- and the gallery are not touched.
--
-- Two tightenings of the existing messages rules (they matched what the app
-- already did, but the database allowed more):
--   * only people who may send messages can write an announcement, reminder
--     or urgent notice; anyone may still start a discussion;
--   * a message addressed to chosen people is read by those people, its
--     sender and message managers only, not by every member of the choir.
--
-- Who is who (from the existing permission table, nothing new):
--   leader     send_messages or manage_governance   official posts, leadership
--                                                    posts, groups, announcements
--   moderator  manage_members or manage_governance  reports and hiding content
--   welfare    manage_members                       prayer and welfare requests
--                                                    shared with welfare leaders
--
-- Content is never erased by moderation: it is hidden or removed (a status),
-- with who and why in community_log, and earlier versions of edited posts and
-- comments are kept.

-- ----------------------------------------------------------- permissions
create or replace function public.community_is_leader(p_user uuid, p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.choir_can_for(p_user, p_choir, 'send_messages')
      or public.choir_can_for(p_user, p_choir, 'manage_governance');
$$;
create or replace function public.community_is_moderator(p_user uuid, p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.choir_can_for(p_user, p_choir, 'manage_members')
      or public.choir_can_for(p_user, p_choir, 'manage_governance');
$$;
create or replace function public.community_is_welfare(p_user uuid, p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.choir_can_for(p_user, p_choir, 'manage_members');
$$;
create or replace function public.community_is_member(p_user uuid, p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.choir_members m
                 where m.choir_id = p_choir and m.user_id = p_user and m.status::text = 'active')
      or exists (select 1 from public.choirs c
                 where c.id = p_choir and (c.admin_id = p_user or c.leader_id = p_user));
$$;
revoke all on function public.community_is_leader(uuid, uuid) from public, anon, authenticated;
revoke all on function public.community_is_moderator(uuid, uuid) from public, anon, authenticated;
revoke all on function public.community_is_welfare(uuid, uuid) from public, anon, authenticated;
revoke all on function public.community_is_member(uuid, uuid) from public, anon, authenticated;

-- The same questions about the signed-in person only. These are the ones
-- policies call, so they are granted; the versions that take any user are not
-- (nobody can probe what another person may do).
create or replace function public.community_member(p_choir uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select public.community_member(p_choir); $$;
create or replace function public.community_leader(p_choir uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select public.community_leader(p_choir); $$;
create or replace function public.community_moderator(p_choir uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select public.community_moderator(p_choir); $$;
create or replace function public.community_restricted_me(p_choir uuid)
returns boolean language plpgsql stable security definer set search_path = public
as $$ begin return public.community_restricted(auth.uid(), p_choir); end; $$;
revoke all on function public.community_restricted_me(uuid) from public, anon;
grant execute on function public.community_restricted_me(uuid) to authenticated;
revoke all on function public.community_member(uuid) from public, anon;
revoke all on function public.community_leader(uuid) from public, anon;
revoke all on function public.community_moderator(uuid) from public, anon;
grant execute on function public.community_member(uuid) to authenticated;
grant execute on function public.community_leader(uuid) to authenticated;
grant execute on function public.community_moderator(uuid) to authenticated;

-- A member may allow or refuse being named in recognition posts.
alter table public.choir_members
  add column if not exists allow_recognition boolean not null default true;

create or replace function public.set_recognition_allowed(p_choir uuid, p_allowed boolean)
returns void
language sql
security definer
set search_path = public
as $$
  update public.choir_members set allow_recognition = p_allowed
  where choir_id = p_choir and user_id = auth.uid();
$$;
revoke all on function public.set_recognition_allowed(uuid, boolean) from public;
grant execute on function public.set_recognition_allowed(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------- tables
create table if not exists public.community_groups (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  name text not null,
  description text not null default '',
  is_active boolean not null default true,
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);
create unique index if not exists community_groups_name_idx
  on public.community_groups (choir_id, lower(btrim(name)));

create table if not exists public.community_group_members (
  group_id uuid not null references public.community_groups(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  role text not null default 'member' check (role in ('admin', 'member')),
  added_by uuid references public.users(id),
  created_at timestamptz not null default now(),
  primary key (group_id, user_id)
);

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  author_id uuid not null references public.users(id),
  kind text not null check (kind in ('update', 'celebration', 'achievement', 'discussion',
    'event_highlight', 'media', 'prayer', 'welfare', 'thanksgiving', 'encouragement')),
  title text not null default '',
  body text not null default '',
  visibility text not null default 'choir'
    check (visibility in ('choir', 'leadership', 'group', 'welfare', 'private')),
  group_id uuid references public.community_groups(id),
  about_user_id uuid references public.users(id),
  comments_enabled boolean not null default true,
  media_path text,
  media_name text,
  media_kind text check (media_kind is null or media_kind in ('image', 'document')),
  status text not null default 'published'
    check (status in ('draft', 'published', 'hidden', 'removed')),
  status_reason text,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  constraint community_posts_content check (btrim(title) <> '' or btrim(body) <> '' or media_path is not null),
  constraint community_posts_group check ((visibility = 'group') = (group_id is not null))
);
create index if not exists community_posts_feed_idx
  on public.community_posts (choir_id, status, created_at desc);
create index if not exists community_posts_author_idx on public.community_posts (author_id);

create table if not exists public.community_post_edits (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.community_posts(id),
  old_title text,
  old_body text,
  edited_by uuid,
  edited_at timestamptz not null default now()
);

create table if not exists public.community_reactions (
  post_id uuid not null references public.community_posts(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  reaction text not null check (reaction in ('like', 'love', 'celebrate', 'support', 'pray')),
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create table if not exists public.community_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.community_posts(id),
  parent_id uuid references public.community_comments(id),
  author_id uuid not null references public.users(id),
  body text not null,
  status text not null default 'published' check (status in ('published', 'hidden', 'removed')),
  status_reason text,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  constraint community_comments_body check (btrim(body) <> '')
);
create index if not exists community_comments_post_idx
  on public.community_comments (post_id, created_at);

create table if not exists public.community_comment_edits (
  id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.community_comments(id),
  old_body text,
  edited_at timestamptz not null default now()
);

create table if not exists public.community_reports (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  post_id uuid references public.community_posts(id),
  comment_id uuid references public.community_comments(id),
  reporter_id uuid not null references public.users(id),
  reason text not null check (reason in ('inappropriate', 'harassment', 'spam',
                                         'misleading', 'privacy', 'other')),
  details text,
  status text not null default 'open' check (status in ('open', 'resolved', 'dismissed')),
  resolution_note text,
  resolved_by uuid references public.users(id),
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  constraint community_reports_target check ((post_id is null) <> (comment_id is null))
);
create unique index if not exists community_reports_once_post
  on public.community_reports (reporter_id, post_id) where post_id is not null;
create unique index if not exists community_reports_once_comment
  on public.community_reports (reporter_id, comment_id) where comment_id is not null;
create index if not exists community_reports_choir_idx
  on public.community_reports (choir_id, status, created_at desc);

create table if not exists public.community_restrictions (
  choir_id uuid not null references public.choirs(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  until timestamptz not null,
  reason text not null,
  set_by uuid references public.users(id),
  created_at timestamptz not null default now(),
  primary key (choir_id, user_id)
);

create table if not exists public.community_log (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null,
  kind text not null,
  target_id uuid,
  action text not null,
  note text,
  actor_id uuid,
  created_at timestamptz not null default now()
);
create index if not exists community_log_choir_idx on public.community_log (choir_id, created_at desc);

create table if not exists public.community_guidelines (
  choir_id uuid primary key references public.choirs(id) on delete cascade,
  body text not null,
  updated_by uuid references public.users(id),
  updated_at timestamptz not null default now()
);

alter table public.messages
  add column if not exists pinned_at timestamptz,
  add column if not exists expires_at timestamptz;

create or replace function public.community_log_add(
  p_choir uuid, p_kind text, p_target uuid, p_action text, p_note text default null
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.community_log (choir_id, kind, target_id, action, note, actor_id)
  values (p_choir, p_kind, p_target, p_action, p_note, auth.uid());
$$;
revoke all on function public.community_log_add(uuid, text, uuid, text, text) from public, anon, authenticated;

-- ------------------------------------------------------------ who may read
-- One rule for reading a post, used by the policies, the feed and storage.
create or replace function public.community_can_read_for(p_user uuid, p_post uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.community_posts p
    where p.id = p_post
      and (
        p.author_id = p_user
        or (
          p.status = 'published'
          and public.community_is_member(p_user, p.choir_id)
          and (
            p.visibility = 'choir'
            or (p.visibility = 'leadership' and public.community_is_leader(p_user, p.choir_id))
            or (p.visibility = 'welfare' and public.community_is_welfare(p_user, p.choir_id))
            or (p.visibility = 'group' and (
                  exists (select 1 from public.community_group_members g
                          where g.group_id = p.group_id and g.user_id = p_user)
                  or public.community_is_leader(p_user, p.choir_id)))
          )
        )
        -- Moderators can review what was hidden or removed, never a private note.
        or (
          p.status in ('hidden', 'removed')
          and p.visibility <> 'private'
          and public.community_is_moderator(p_user, p.choir_id)
        )
      )
  );
$$;
create or replace function public.community_can_read(p_post uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.community_can_read_for(auth.uid(), p_post);
$$;
revoke all on function public.community_can_read_for(uuid, uuid) from public, anon, authenticated;
revoke all on function public.community_can_read(uuid) from public, anon;
grant execute on function public.community_can_read(uuid) to authenticated;

create or replace function public.community_restricted(p_user uuid, p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.community_restrictions r
                 where r.choir_id = p_choir and r.user_id = p_user and r.until > now());
$$;
revoke all on function public.community_restricted(uuid, uuid) from public, anon, authenticated;

-- --------------------------------------------------------- rules on writes
create or replace function public.community_posts_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  consent boolean;
  g record;
  mod boolean := coalesce(current_setting('app.community_mod', true), '') = 'on';
begin
  if tg_op = 'DELETE' then
    raise exception 'Posts are kept. They can be withdrawn or hidden, not erased.' using errcode = 'P0001';
  end if;
  if tg_op = 'INSERT' then
    if new.author_id <> auth.uid() then
      raise exception 'You can only post as yourself' using errcode = '42501';
    end if;
    if not public.community_member(new.choir_id) then
      raise exception 'Only members of this choir can post' using errcode = '42501';
    end if;
    if public.community_restricted(auth.uid(), new.choir_id) then
      raise exception 'You are not able to post right now' using errcode = '42501';
    end if;
    if new.status not in ('draft', 'published') then
      raise exception 'A new post is a draft or published' using errcode = 'P0001';
    end if;
  else
    if new.choir_id <> old.choir_id or new.author_id <> old.author_id or new.kind <> old.kind then
      raise exception 'Who wrote a post, and for which choir, cannot change' using errcode = 'P0001';
    end if;
    if not mod then
      if old.author_id <> auth.uid() then
        raise exception 'Only the author can change a post' using errcode = '42501';
      end if;
      if old.status in ('hidden') or (old.status = 'removed' and new.status <> 'removed') then
        raise exception 'This post was moderated' using errcode = 'P0001';
      end if;
      if new.status not in ('draft', 'published', 'removed') then
        raise exception 'You can publish or withdraw a post' using errcode = 'P0001';
      end if;
    end if;
  end if;

  if new.visibility = 'leadership' and not public.community_is_leader(new.author_id, new.choir_id) then
    raise exception 'Only leaders can post for leadership only' using errcode = '42501';
  end if;
  if new.visibility in ('welfare', 'private') and new.kind not in ('prayer', 'welfare', 'thanksgiving', 'encouragement') then
    raise exception 'Only prayer and welfare posts can be limited this way' using errcode = 'P0001';
  end if;
  if new.visibility = 'group' then
    select * into g from public.community_groups where id = new.group_id;
    if not found or g.choir_id <> new.choir_id or not g.is_active then
      raise exception 'That group is not available' using errcode = '22023';
    end if;
    if not (exists (select 1 from public.community_group_members m
                    where m.group_id = new.group_id and m.user_id = new.author_id)
            or public.community_is_leader(new.author_id, new.choir_id)) then
      raise exception 'You are not in that group' using errcode = '42501';
    end if;
  end if;
  if new.kind in ('celebration', 'achievement') and new.about_user_id is not null
     and new.about_user_id <> new.author_id and (tg_op = 'INSERT' or new.about_user_id is distinct from old.about_user_id) then
    if not public.community_is_leader(new.author_id, new.choir_id) then
      raise exception 'Only leaders can celebrate another member' using errcode = '42501';
    end if;
    select m.allow_recognition into consent from public.choir_members m
      where m.choir_id = new.choir_id and m.user_id = new.about_user_id;
    if consent is distinct from true then
      raise exception 'This member has asked not to be named in recognition posts' using errcode = 'P0001';
    end if;
  end if;
  if new.about_user_id is not null and new.kind not in ('celebration', 'achievement') then
    new.about_user_id := null;
  end if;

  if tg_op = 'UPDATE' and (new.title is distinct from old.title or new.body is distinct from old.body) then
    insert into public.community_post_edits (post_id, old_title, old_body, edited_by)
    values (old.id, old.title, old.body, auth.uid());
    new.edited_at := now();
  end if;
  return new;
end;
$$;
drop trigger if exists community_posts_guard on public.community_posts;
create trigger community_posts_guard before insert or update or delete on public.community_posts
  for each row execute function public.community_posts_guard();

create or replace function public.community_comments_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  p record;
  par record;
  mod boolean := coalesce(current_setting('app.community_mod', true), '') = 'on';
begin
  if tg_op = 'DELETE' then
    raise exception 'Comments are kept. They can be withdrawn or hidden, not erased.' using errcode = 'P0001';
  end if;
  select * into p from public.community_posts where id = new.post_id;
  if tg_op = 'INSERT' then
    if new.author_id <> auth.uid() then
      raise exception 'You can only comment as yourself' using errcode = '42501';
    end if;
    if not found or p.status <> 'published' or not public.community_can_read_for(auth.uid(), new.post_id) then
      raise exception 'You cannot comment on this post' using errcode = '42501';
    end if;
    if not p.comments_enabled then
      raise exception 'Comments are switched off for this post' using errcode = 'P0001';
    end if;
    if public.community_restricted(auth.uid(), p.choir_id) then
      raise exception 'You are not able to comment right now' using errcode = '42501';
    end if;
    if new.parent_id is not null then
      select * into par from public.community_comments where id = new.parent_id;
      if not found or par.post_id <> new.post_id or par.parent_id is not null then
        raise exception 'You can reply to a comment, not to a reply' using errcode = '22023';
      end if;
    end if;
    new.status := 'published';
  else
    if new.post_id <> old.post_id or new.author_id <> old.author_id or new.parent_id is distinct from old.parent_id then
      raise exception 'A comment cannot move' using errcode = 'P0001';
    end if;
    if not mod then
      if old.author_id <> auth.uid() then
        raise exception 'Only the author can change a comment' using errcode = '42501';
      end if;
      if old.status <> 'published' then
        raise exception 'This comment was moderated or withdrawn' using errcode = 'P0001';
      end if;
      if new.status not in ('published', 'removed') then
        raise exception 'You can edit or withdraw a comment' using errcode = 'P0001';
      end if;
    end if;
    if new.body is distinct from old.body then
      insert into public.community_comment_edits (comment_id, old_body) values (old.id, old.body);
      new.edited_at := now();
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists community_comments_guard on public.community_comments;
create trigger community_comments_guard before insert or update or delete on public.community_comments
  for each row execute function public.community_comments_guard();

create or replace function public.community_reaction_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.user_id <> auth.uid() or not public.community_can_read_for(auth.uid(), new.post_id) then
    raise exception 'You cannot react to this post' using errcode = '42501';
  end if;
  if not exists (select 1 from public.community_posts p
                 where p.id = new.post_id and p.status = 'published') then
    raise exception 'You cannot react to this post' using errcode = '42501';
  end if;
  if public.community_restricted(auth.uid(), (select choir_id from public.community_posts where id = new.post_id)) then
    raise exception 'You are not able to react right now' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists community_reaction_guard on public.community_reactions;
create trigger community_reaction_guard before insert or update on public.community_reactions
  for each row execute function public.community_reaction_guard();

create or replace function public.community_group_members_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  g record;
begin
  select * into g from public.community_groups where id = new.group_id;
  if not public.community_is_member(new.user_id, g.choir_id) then
    raise exception 'Only members of the choir can join its groups' using errcode = '22023';
  end if;
  return new;
end;
$$;
drop trigger if exists community_group_members_guard on public.community_group_members;
create trigger community_group_members_guard before insert on public.community_group_members
  for each row execute function public.community_group_members_guard();

-- Reports always carry the choir of what they report.
create or replace function public.community_reports_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  cid uuid;
  pid uuid;
begin
  if new.reporter_id <> auth.uid() then
    raise exception 'You can only report as yourself' using errcode = '42501';
  end if;
  if new.post_id is not null then
    pid := new.post_id;
  else
    select post_id into pid from public.community_comments where id = new.comment_id;
  end if;
  select choir_id into cid from public.community_posts where id = pid;
  if cid is null or not public.community_can_read_for(auth.uid(), pid) then
    raise exception 'You cannot report this' using errcode = '42501';
  end if;
  new.choir_id := cid;
  new.status := 'open';
  return new;
end;
$$;
drop trigger if exists community_reports_guard on public.community_reports;
create trigger community_reports_guard before insert on public.community_reports
  for each row execute function public.community_reports_guard();

-- ------------------------------------------------------------ notifications
create or replace function public.notify_community_comment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  p record;
  par record;
  name text;
begin
  select * into p from public.community_posts where id = new.post_id;
  select full_name into name from public.users where id = new.author_id;
  if p.author_id <> new.author_id and public.community_can_read_for(p.author_id, p.id) then
    perform public.notify_users(array[p.author_id], p.choir_id, 'community_comment',
      'New comment', coalesce(name, '') || ': ' || left(new.body, 120), p.id);
  end if;
  if new.parent_id is not null then
    select * into par from public.community_comments where id = new.parent_id;
    if par.author_id <> new.author_id and par.author_id <> p.author_id
       and public.community_can_read_for(par.author_id, p.id) then
      perform public.notify_users(array[par.author_id], p.choir_id, 'community_reply',
        'New reply', coalesce(name, '') || ': ' || left(new.body, 120), p.id);
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists community_comments_notify on public.community_comments;
create trigger community_comments_notify after insert on public.community_comments
  for each row execute function public.notify_community_comment();

-- To avoid a flood, the author hears about reactions when the first one
-- arrives and again at 5, 10, 25 and 50.
create or replace function public.notify_community_reaction()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  p record;
  n int;
begin
  select * into p from public.community_posts where id = new.post_id;
  if p.author_id = new.user_id then return new; end if;
  select count(*) into n from public.community_reactions where post_id = new.post_id;
  if n in (1, 5, 10, 25, 50) then
    perform public.notify_users(array[p.author_id], p.choir_id, 'community_reaction',
      'Reactions to your post', n || ' reaction(s): ' || left(coalesce(nullif(p.title, ''), p.body), 80), p.id);
  end if;
  return new;
end;
$$;
drop trigger if exists community_reactions_notify on public.community_reactions;
create trigger community_reactions_notify after insert on public.community_reactions
  for each row execute function public.notify_community_reaction();

-- ---------------------------------------------------------- row level security
alter table public.community_groups enable row level security;
alter table public.community_group_members enable row level security;
alter table public.community_posts enable row level security;
alter table public.community_post_edits enable row level security;
alter table public.community_reactions enable row level security;
alter table public.community_comments enable row level security;
alter table public.community_comment_edits enable row level security;
alter table public.community_reports enable row level security;
alter table public.community_restrictions enable row level security;
alter table public.community_log enable row level security;
alter table public.community_guidelines enable row level security;

-- Posts: read what you may read; write only your own (the trigger checks the
-- rest). The feed function is the way the app reads them with author names.
drop policy if exists "Read posts" on public.community_posts;
create policy "Read posts" on public.community_posts
  for select using (public.community_can_read(id));
drop policy if exists "Write posts" on public.community_posts;
create policy "Write posts" on public.community_posts
  for insert with check (author_id = auth.uid());
drop policy if exists "Change own posts" on public.community_posts;
create policy "Change own posts" on public.community_posts
  for update using (author_id = auth.uid());

drop policy if exists "Authors read their edits" on public.community_post_edits;
create policy "Authors read their edits" on public.community_post_edits
  for select using (exists (select 1 from public.community_posts p
                            where p.id = post_id and (p.author_id = auth.uid()
                              or public.community_moderator(p.choir_id))));

drop policy if exists "Read reactions" on public.community_reactions;
create policy "Read reactions" on public.community_reactions
  for select using (public.community_can_read(post_id));
drop policy if exists "React" on public.community_reactions;
create policy "React" on public.community_reactions
  for insert with check (user_id = auth.uid());
drop policy if exists "Change your reaction" on public.community_reactions;
create policy "Change your reaction" on public.community_reactions
  for update using (user_id = auth.uid());
drop policy if exists "Remove your reaction" on public.community_reactions;
create policy "Remove your reaction" on public.community_reactions
  for delete using (user_id = auth.uid());

drop policy if exists "Read comments" on public.community_comments;
create policy "Read comments" on public.community_comments
  for select using (public.community_can_read(post_id));
drop policy if exists "Write comments" on public.community_comments;
create policy "Write comments" on public.community_comments
  for insert with check (author_id = auth.uid());
drop policy if exists "Change own comments" on public.community_comments;
create policy "Change own comments" on public.community_comments
  for update using (author_id = auth.uid());

drop policy if exists "Moderators read comment edits" on public.community_comment_edits;
create policy "Moderators read comment edits" on public.community_comment_edits
  for select using (exists (select 1 from public.community_comments c
                            join public.community_posts p on p.id = c.post_id
                            where c.id = comment_id and (c.author_id = auth.uid()
                              or public.community_moderator(p.choir_id))));

drop policy if exists "Read your reports" on public.community_reports;
create policy "Read your reports" on public.community_reports
  for select using (reporter_id = auth.uid() or public.community_moderator(choir_id));
drop policy if exists "Report content" on public.community_reports;
create policy "Report content" on public.community_reports
  for insert with check (reporter_id = auth.uid());

drop policy if exists "Moderators read restrictions" on public.community_restrictions;
create policy "Moderators read restrictions" on public.community_restrictions
  for select using (public.community_moderator(choir_id));
drop policy if exists "Moderators read the log" on public.community_log;
create policy "Moderators read the log" on public.community_log
  for select using (public.community_moderator(choir_id)
                    or public.community_leader(choir_id));

drop policy if exists "Members read guidelines" on public.community_guidelines;
create policy "Members read guidelines" on public.community_guidelines
  for select using (public.community_member(choir_id));

drop policy if exists "Members read groups" on public.community_groups;
create policy "Members read groups" on public.community_groups
  for select using (public.community_member(choir_id));
drop policy if exists "Group members read members" on public.community_group_members;
create policy "Group members read members" on public.community_group_members
  for select using (
    user_id = auth.uid()
    or exists (select 1 from public.community_group_members me
               where me.group_id = community_group_members.group_id and me.user_id = auth.uid())
    or exists (select 1 from public.community_groups g
               where g.id = community_group_members.group_id
                 and public.community_leader(g.choir_id))
  );
drop policy if exists "Group admins add members" on public.community_group_members;
create policy "Group admins add members" on public.community_group_members
  for insert with check (
    exists (select 1 from public.community_group_members me
            where me.group_id = community_group_members.group_id and me.user_id = auth.uid() and me.role = 'admin')
    or exists (select 1 from public.community_groups g
               where g.id = community_group_members.group_id
                 and public.community_leader(g.choir_id))
  );
drop policy if exists "Leave or remove from a group" on public.community_group_members;
create policy "Leave or remove from a group" on public.community_group_members
  for delete using (
    user_id = auth.uid()
    or exists (select 1 from public.community_group_members me
               where me.group_id = community_group_members.group_id and me.user_id = auth.uid() and me.role = 'admin')
    or exists (select 1 from public.community_groups g
               where g.id = community_group_members.group_id
                 and public.community_leader(g.choir_id))
  );

-- --------------------------------------------------------- the two tightenings
drop policy if exists "Users can view choir messages" on public.messages;
create policy "Users can view choir messages" on public.messages
  for select using (
    public.community_member(choir_id)
    and (
      recipients is null
      or cardinality(recipients) = 0
      or auth.uid() = any (recipients)
      or sender_id = auth.uid()
      or public.choir_can(choir_id, 'send_messages')
    )
  );
drop policy if exists "Users can create messages in their choir" on public.messages;
create policy "Users can create messages in their choir" on public.messages
  for insert with check (
    auth.uid() = sender_id
    and public.community_member(choir_id)
    and (type::text = 'discussion' or public.choir_can(choir_id, 'send_messages'))
  );

-- ------------------------------------------------------------ announcements
create or replace function public.publish_community_announcement(
  p_choir uuid, p_subject text, p_content text,
  p_priority text default 'normal', p_expires timestamptz default null, p_pin boolean default false
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
  name text;
  new_id uuid;
begin
  if me is null or not public.community_is_leader(me, p_choir) then
    raise exception 'Only leaders can publish announcements' using errcode = '42501';
  end if;
  if nullif(btrim(coalesce(p_subject, '')), '') is null or nullif(btrim(coalesce(p_content, '')), '') is null then
    raise exception 'An announcement needs a title and a message' using errcode = '22023';
  end if;
  if p_priority not in ('normal', 'important', 'urgent') then
    raise exception 'Unknown priority' using errcode = '22023';
  end if;
  if p_expires is not null and p_expires <= now() then
    raise exception 'The expiry must be in the future' using errcode = '22023';
  end if;
  select coalesce(nullif(u.full_name, ''), u.email) into name from public.users u where u.id = me;
  insert into public.messages (choir_id, sender_id, sender_name, subject, content, type, recipients, expires_at, pinned_at)
  values (p_choir, me, coalesce(name, ''), btrim(p_subject), btrim(p_content),
          (case p_priority when 'urgent' then 'urgent' when 'important' then 'reminder' else 'announcement' end)::message_type,
          '{}', p_expires, case when p_pin then now() end)
  returning messages.id into new_id;
  perform public.community_log_add(p_choir, 'announcement', new_id, 'published', btrim(p_subject));
  perform public.notify_users(
    array(select cm.user_id from public.choir_members cm
          where cm.choir_id = p_choir and cm.status::text = 'active' and cm.user_id is not null and cm.user_id <> me),
    p_choir, 'community_announcement', btrim(p_subject), left(btrim(p_content), 160), new_id);
  return new_id;
end;
$$;

create or replace function public.update_community_announcement(
  p_id uuid, p_subject text, p_content text, p_priority text, p_expires timestamptz
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.messages;
begin
  select * into m from public.messages where id = p_id for update;
  if not found or m.type::text not in ('announcement', 'reminder', 'urgent') then
    raise exception 'Announcement not found' using errcode = 'P0002';
  end if;
  if not public.community_leader(m.choir_id) then
    raise exception 'Only leaders can change announcements' using errcode = '42501';
  end if;
  if p_priority not in ('normal', 'important', 'urgent') then
    raise exception 'Unknown priority' using errcode = '22023';
  end if;
  if nullif(btrim(coalesce(p_subject, '')), '') is null or nullif(btrim(coalesce(p_content, '')), '') is null then
    raise exception 'An announcement needs a title and a message' using errcode = '22023';
  end if;
  perform public.community_log_add(m.choir_id, 'announcement', p_id, 'edited',
    'Was: ' || left(m.subject, 100) || ' / ' || left(m.content, 200));
  update public.messages
  set subject = btrim(p_subject), content = btrim(p_content),
      type = (case p_priority when 'urgent' then 'urgent' when 'important' then 'reminder' else 'announcement' end)::message_type,
      expires_at = p_expires, updated_at = now()
  where id = p_id;
end;
$$;

create or replace function public.pin_community_announcement(p_id uuid, p_pin boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.messages;
begin
  select * into m from public.messages where id = p_id;
  if not found or m.type::text not in ('announcement', 'reminder', 'urgent')
     or not public.community_leader(m.choir_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  update public.messages set pinned_at = case when p_pin then now() end where id = p_id;
  perform public.community_log_add(m.choir_id, 'announcement', p_id, case when p_pin then 'pinned' else 'unpinned' end, m.subject);
end;
$$;

create or replace function public.archive_community_announcement(p_id uuid, p_archive boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.messages;
begin
  select * into m from public.messages where id = p_id;
  if not found or m.type::text not in ('announcement', 'reminder', 'urgent')
     or not public.community_leader(m.choir_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  update public.messages set is_active = not p_archive,
    pinned_at = case when p_archive then null else pinned_at end where id = p_id;
  perform public.community_log_add(m.choir_id, 'announcement', p_id, case when p_archive then 'archived' else 'restored' end, m.subject);
end;
$$;

-- Official announcements for the choir, pinned first. Archived means switched
-- off by a leader or past its expiry.
create or replace function public.community_announcements(
  p_choir uuid, p_archived boolean default false, p_limit int default 20, p_offset int default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  if auth.uid() is null or not public.community_member(p_choir) then
    raise exception 'Not allowed to see this choir''s community' using errcode = '42501';
  end if;
  p_limit := least(greatest(coalesce(p_limit, 20), 1), 100);
  p_offset := greatest(coalesce(p_offset, 0), 0);
  with f as (
    select m.*, (m.is_active and (m.expires_at is null or m.expires_at > now())) as live
    from public.messages m
    where m.choir_id = p_choir
      and m.type::text in ('announcement', 'reminder', 'urgent')
      and (m.recipients is null or cardinality(m.recipients) = 0)
  ), g as (
    select * from f where (live and not p_archived) or (not live and p_archived)
  )
  select jsonb_build_object(
    'total', (select count(*) from g),
    'leader', public.community_leader(p_choir),
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', x.id, 'subject', x.subject, 'content', x.content, 'type', x.type::text,
        'sender_name', x.sender_name, 'created_at', x.created_at, 'updated_at', x.updated_at,
        'pinned_at', x.pinned_at, 'expires_at', x.expires_at, 'is_active', x.is_active)
        order by x.pinned_at desc nulls last, x.created_at desc)
      from (select * from g order by pinned_at desc nulls last, created_at desc
            limit p_limit offset p_offset) x
    ), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

-- --------------------------------------------------------------------- feed
-- The feed, one page at a time, with author names and photos, counts of
-- reactions and comments, and the reader's own reaction. Only posts the
-- reader may read are returned; their own drafts only when asked.
create or replace function public.community_feed(
  p_choir uuid,
  p_kinds text[] default null,
  p_group uuid default null,
  p_query text default null,
  p_sort text default 'newest',
  p_drafts boolean default false,
  p_limit int default 15,
  p_offset int default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
  q text;
  result jsonb;
begin
  if me is null or not public.community_is_member(me, p_choir) then
    raise exception 'Not allowed to see this choir''s community' using errcode = '42501';
  end if;
  q := case when nullif(btrim(coalesce(p_query, '')), '') is null then null
       else '%' || replace(replace(replace(btrim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  p_limit := least(greatest(coalesce(p_limit, 15), 1), 50);
  p_offset := greatest(coalesce(p_offset, 0), 0);

  with f as (
    select p.*, u.full_name as author_name, u.profile_image_url as author_photo,
           au.full_name as about_name, gr.name as group_name,
           (select count(*) from public.community_reactions r where r.post_id = p.id) as reaction_total,
           (select count(*) from public.community_comments c
             where c.post_id = p.id and c.status = 'published') as comment_count
    from public.community_posts p
    join public.users u on u.id = p.author_id
    left join public.users au on au.id = p.about_user_id
    left join public.community_groups gr on gr.id = p.group_id
    where p.choir_id = p_choir
      and public.community_can_read_for(me, p.id)
      and ((not p_drafts and p.status = 'published')
           or (p_drafts and p.status = 'draft' and p.author_id = me))
      and (p_kinds is null or p.kind = any (p_kinds))
      and (p_group is null or p.group_id = p_group)
      and (q is null or p.title ilike q or p.body ilike q or u.full_name ilike q)
  )
  select jsonb_build_object(
    'total', (select count(*) from f),
    'rows', coalesce((
      select jsonb_agg(to_jsonb(x) - 'ord' order by x.ord)
      from (
        select f.id, f.choir_id, f.author_id, f.kind, f.title, f.body, f.visibility,
               f.group_id, f.group_name, f.about_user_id, f.about_name, f.comments_enabled,
               f.media_path, f.media_name, f.media_kind, f.status, f.created_at, f.edited_at,
               f.author_name, f.author_photo, f.reaction_total, f.comment_count,
               coalesce((select jsonb_object_agg(r.reaction, r.n)
                         from (select reaction, count(*) as n from public.community_reactions
                               where post_id = f.id group by reaction) r), '{}'::jsonb) as reactions,
               (select reaction from public.community_reactions
                 where post_id = f.id and user_id = me) as my_reaction,
               exists (select 1 from public.community_reports rp
                       where rp.post_id = f.id and rp.reporter_id = me) as i_reported,
               row_number() over (order by
                 case when p_sort = 'oldest' then f.created_at end asc,
                 case when p_sort = 'reacted' then f.reaction_total end desc,
                 case when p_sort = 'commented' then f.comment_count end desc,
                 f.created_at desc, f.id) as ord
        from f
        order by ord
        limit p_limit offset p_offset
      ) x
    ), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

create or replace function public.community_post_comments(p_post uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
  cid uuid;
  mod boolean;
begin
  if me is null or not public.community_can_read_for(me, p_post) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  select choir_id into cid from public.community_posts where id = p_post;
  mod := public.community_is_moderator(me, cid);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', c.id, 'parent_id', c.parent_id, 'author_id', c.author_id,
      'author_name', u.full_name, 'author_photo', u.profile_image_url,
      'body', case when c.status = 'published' or mod or c.author_id = me then c.body end,
      'status', c.status, 'created_at', c.created_at, 'edited_at', c.edited_at,
      'i_reported', exists (select 1 from public.community_reports r
                            where r.comment_id = c.id and r.reporter_id = me))
      order by c.created_at)
    from public.community_comments c
    join public.users u on u.id = c.author_id
    where c.post_id = p_post and (c.status = 'published' or mod or c.author_id = me or c.status = 'removed')
  ), '[]'::jsonb);
end;
$$;

-- ----------------------------------------------------------------- moderation
create or replace function public.moderate_community_content(
  p_kind text, p_id uuid, p_action text, p_note text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  cid uuid;
  why text := nullif(btrim(coalesce(p_note, '')), '');
  new_status text;
begin
  if p_kind not in ('post', 'comment') or p_action not in ('hide', 'restore', 'remove') then
    raise exception 'Unknown action' using errcode = '22023';
  end if;
  if p_kind = 'post' then
    select choir_id into cid from public.community_posts where id = p_id;
  else
    select p.choir_id into cid from public.community_comments c
      join public.community_posts p on p.id = c.post_id where c.id = p_id;
  end if;
  if cid is null or not public.community_is_moderator(auth.uid(), cid) then
    raise exception 'Only moderators can do this' using errcode = '42501';
  end if;
  if p_action <> 'restore' and why is null then
    raise exception 'A reason is needed' using errcode = '22023';
  end if;
  new_status := case p_action when 'hide' then 'hidden' when 'remove' then 'removed' else 'published' end;
  perform set_config('app.community_mod', 'on', true);
  if p_kind = 'post' then
    update public.community_posts set status = new_status, status_reason = case when p_action = 'restore' then null else left(why, 300) end
    where id = p_id and visibility <> 'private';
  else
    update public.community_comments set status = new_status, status_reason = case when p_action = 'restore' then null else left(why, 300) end
    where id = p_id;
  end if;
  perform set_config('app.community_mod', '', true);
  perform public.community_log_add(cid, p_kind, p_id, p_action, why);
end;
$$;

create or replace function public.resolve_community_report(
  p_report uuid, p_status text, p_note text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.community_reports;
begin
  select * into r from public.community_reports where id = p_report for update;
  if not found or not public.community_is_moderator(auth.uid(), r.choir_id) then
    raise exception 'Only moderators can do this' using errcode = '42501';
  end if;
  if p_status not in ('resolved', 'dismissed', 'open') then
    raise exception 'Unknown status' using errcode = '22023';
  end if;
  update public.community_reports
  set status = p_status, resolution_note = nullif(btrim(coalesce(p_note, '')), ''),
      resolved_by = case when p_status = 'open' then null else auth.uid() end,
      resolved_at = case when p_status = 'open' then null else now() end
  where id = p_report;
  perform public.community_log_add(r.choir_id, 'report', p_report, p_status, p_note);
end;
$$;

create or replace function public.restrict_community_member(
  p_choir uuid, p_user uuid, p_days int, p_reason text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.community_is_moderator(auth.uid(), p_choir) then
    raise exception 'Only moderators can do this' using errcode = '42501';
  end if;
  if p_user = auth.uid() then
    raise exception 'You cannot restrict yourself' using errcode = '42501';
  end if;
  if public.community_is_moderator(p_user, p_choir) then
    raise exception 'A moderator cannot be restricted here' using errcode = '42501';
  end if;
  if nullif(btrim(coalesce(p_reason, '')), '') is null or coalesce(p_days, 0) < 1 or p_days > 365 then
    raise exception 'A reason and 1 to 365 days are needed' using errcode = '22023';
  end if;
  insert into public.community_restrictions (choir_id, user_id, until, reason, set_by)
  values (p_choir, p_user, now() + make_interval(days => p_days), btrim(p_reason), auth.uid())
  on conflict (choir_id, user_id) do update
    set until = excluded.until, reason = excluded.reason, set_by = excluded.set_by, created_at = now();
  perform public.community_log_add(p_choir, 'member', p_user, 'restricted', p_days || ' days: ' || btrim(p_reason));
end;
$$;

create or replace function public.lift_community_restriction(p_choir uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.community_is_moderator(auth.uid(), p_choir) then
    raise exception 'Only moderators can do this' using errcode = '42501';
  end if;
  delete from public.community_restrictions where choir_id = p_choir and user_id = p_user;
  perform public.community_log_add(p_choir, 'member', p_user, 'restriction_lifted');
end;
$$;

-- Reports with what they are about, for moderators.
create or replace function public.community_moderation_queue(
  p_choir uuid, p_status text default 'open', p_limit int default 30, p_offset int default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.community_is_moderator(auth.uid(), p_choir) then
    raise exception 'Only moderators can do this' using errcode = '42501';
  end if;
  p_limit := least(greatest(coalesce(p_limit, 30), 1), 100);
  return jsonb_build_object(
    'total', (select count(*) from public.community_reports where choir_id = p_choir and status = p_status),
    'rows', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select r.id, r.reason, r.details, r.status, r.resolution_note, r.created_at, r.resolved_at,
               r.post_id, r.comment_id,
               ru.full_name as reporter_name,
               case when r.post_id is not null then 'post' else 'comment' end as target_kind,
               coalesce(cp.id, pp.id) as post_ref,
               coalesce(cu.full_name, pu.full_name) as author_name,
               coalesce(cu.id, pu.id) as author_id,
               coalesce(c.body, nullif(cp.title, '') || ' ' || cp.body) as content,
               coalesce(c.status, cp.status) as content_status,
               (select count(*) from public.community_reports o
                 where o.choir_id = r.choir_id and o.status = 'open'
                   and ((o.post_id is not null and o.post_id = r.post_id)
                     or (o.comment_id is not null and o.comment_id = r.comment_id))) as open_reports
        from public.community_reports r
        join public.users ru on ru.id = r.reporter_id
        left join public.community_posts cp on cp.id = r.post_id
        left join public.users pu on pu.id = cp.author_id
        left join public.community_comments c on c.id = r.comment_id
        left join public.community_posts pp on pp.id = c.post_id
        left join public.users cu on cu.id = c.author_id
        where r.choir_id = p_choir and r.status = p_status
        order by r.created_at desc limit p_limit offset greatest(coalesce(p_offset, 0), 0)
      ) x), '[]'::jsonb),
    'restrictions', coalesce((
      select jsonb_agg(jsonb_build_object('user_id', rs.user_id, 'name', u.full_name,
                                          'until', rs.until, 'reason', rs.reason))
      from public.community_restrictions rs join public.users u on u.id = rs.user_id
      where rs.choir_id = p_choir and rs.until > now()), '[]'::jsonb),
    'log', coalesce((
      select jsonb_agg(to_jsonb(l)) from (
        select g.kind, g.action, g.note, g.created_at, u.full_name as actor
        from public.community_log g left join public.users u on u.id = g.actor_id
        where g.choir_id = p_choir order by g.created_at desc limit 40) l), '[]'::jsonb)
  );
end;
$$;

-- ---------------------------------------------------------------- groups
create or replace function public.create_community_group(
  p_choir uuid, p_name text, p_description text, p_admin uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  gid uuid;
begin
  if not public.community_is_leader(auth.uid(), p_choir) then
    raise exception 'Only leaders can create groups' using errcode = '42501';
  end if;
  if nullif(btrim(coalesce(p_name, '')), '') is null then
    raise exception 'A group needs a name' using errcode = '22023';
  end if;
  if not public.community_is_member(p_admin, p_choir) then
    raise exception 'The group administrator must be a member of the choir' using errcode = '22023';
  end if;
  insert into public.community_groups (choir_id, name, description, created_by)
  values (p_choir, btrim(p_name), btrim(coalesce(p_description, '')), auth.uid())
  returning community_groups.id into gid;
  insert into public.community_group_members (group_id, user_id, role, added_by)
  values (gid, p_admin, 'admin', auth.uid());
  perform public.community_log_add(p_choir, 'group', gid, 'created', btrim(p_name));
  return gid;
end;
$$;

create or replace function public.community_groups_list(p_choir uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
begin
  if me is null or not public.community_is_member(me, p_choir) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', g.id, 'name', g.name, 'description', g.description, 'is_active', g.is_active,
      'members', (select count(*) from public.community_group_members m where m.group_id = g.id),
      'mine', exists (select 1 from public.community_group_members m where m.group_id = g.id and m.user_id = me),
      'i_admin', exists (select 1 from public.community_group_members m where m.group_id = g.id and m.user_id = me and m.role = 'admin')
                 or public.community_is_leader(me, p_choir)) order by g.name)
    from public.community_groups g where g.choir_id = p_choir and g.is_active), '[]'::jsonb);
end;
$$;

create or replace function public.community_group_people(p_group uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  g public.community_groups;
begin
  select * into g from public.community_groups where id = p_group;
  if not found or not (
       exists (select 1 from public.community_group_members m where m.group_id = p_group and m.user_id = auth.uid())
       or public.community_is_leader(auth.uid(), g.choir_id)) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('user_id', m.user_id, 'name', u.full_name,
                                        'photo', u.profile_image_url, 'role', m.role) order by m.role, u.full_name)
    from public.community_group_members m join public.users u on u.id = m.user_id
    where m.group_id = p_group), '[]'::jsonb);
end;
$$;

-- ----------------------------------------------------------- guidelines, insight
create or replace function public.set_community_guidelines(p_choir uuid, p_body text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.community_is_moderator(auth.uid(), p_choir) then
    raise exception 'Only moderators can change the guidelines' using errcode = '42501';
  end if;
  if nullif(btrim(coalesce(p_body, '')), '') is null then
    raise exception 'The guidelines cannot be empty' using errcode = '22023';
  end if;
  insert into public.community_guidelines (choir_id, body, updated_by)
  values (p_choir, btrim(p_body), auth.uid())
  on conflict (choir_id) do update set body = excluded.body, updated_by = excluded.updated_by, updated_at = now();
  perform public.community_log_add(p_choir, 'guidelines', null, 'updated');
end;
$$;

-- Counts of activity for leaders: totals only, never who did what.
create or replace function public.community_summary(p_choir uuid, p_from date, p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  a timestamptz := p_from::timestamptz;
  b timestamptz := (p_to + 1)::timestamptz;
begin
  if not public.community_is_leader(auth.uid(), p_choir) then
    raise exception 'Only leaders can see this' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'posts', (select count(*) from public.community_posts
              where choir_id = p_choir and status <> 'draft' and visibility in ('choir', 'leadership', 'group')
                and created_at >= a and created_at < b),
    'announcements', (select count(*) from public.messages
                      where choir_id = p_choir and type::text in ('announcement', 'reminder', 'urgent')
                        and created_at >= a and created_at < b),
    'contributors', (select count(distinct author_id) from public.community_posts
                     where choir_id = p_choir and status <> 'draft' and visibility in ('choir', 'leadership', 'group')
                       and created_at >= a and created_at < b),
    'comments', (select count(*) from public.community_comments c join public.community_posts p on p.id = c.post_id
                 where p.choir_id = p_choir and p.visibility in ('choir', 'leadership', 'group')
                   and c.created_at >= a and c.created_at < b),
    'reports', (select count(*) from public.community_reports
                where choir_id = p_choir and created_at >= a and created_at < b),
    'moderation', (select count(*) from public.community_log
                   where choir_id = p_choir and kind in ('post', 'comment', 'report', 'member')
                     and created_at >= a and created_at < b)
  );
end;
$$;

-- ----------------------------------------------------- private media storage
do $$
begin
  begin
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('community-media', 'community-media', false, 10485760,
            array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'application/pdf',
                  'application/msword',
                  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                  'application/vnd.ms-excel',
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
    on conflict (id) do update
      set file_size_limit = excluded.file_size_limit,
          allowed_mime_types = excluded.allowed_mime_types, public = false;
  exception when undefined_column then
    insert into storage.buckets (id, name, public)
    values ('community-media', 'community-media', false)
    on conflict (id) do nothing;
  end;

  drop policy if exists "community media add" on storage.objects;
  create policy "community media add" on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'community-media'
      and public.community_member(((storage.foldername(name))[1])::uuid)
      and not public.community_restricted_me(((storage.foldername(name))[1])::uuid)
    );

  drop policy if exists "community media read" on storage.objects;
  create policy "community media read" on storage.objects
    for select to authenticated
    using (
      bucket_id = 'community-media'
      and (
        owner = auth.uid()
        or exists (select 1 from public.community_posts p
                   where p.media_path = name and public.community_can_read(p.id))
      )
    );

  drop policy if exists "community media remove" on storage.objects;
  create policy "community media remove" on storage.objects
    for delete to authenticated
    using (bucket_id = 'community-media' and owner = auth.uid()
           and not exists (select 1 from public.community_posts p where p.media_path = name));
exception when others then
  raise notice 'Could not set up the community media storage: %', sqlerrm;
end $$;

-- ----------------------------------------------------------------- grants
revoke all on function public.publish_community_announcement(uuid, text, text, text, timestamptz, boolean) from public;
revoke all on function public.update_community_announcement(uuid, text, text, text, timestamptz) from public;
revoke all on function public.pin_community_announcement(uuid, boolean) from public;
revoke all on function public.archive_community_announcement(uuid, boolean) from public;
revoke all on function public.community_announcements(uuid, boolean, int, int) from public;
revoke all on function public.community_feed(uuid, text[], uuid, text, text, boolean, int, int) from public;
revoke all on function public.community_post_comments(uuid) from public;
revoke all on function public.moderate_community_content(text, uuid, text, text) from public;
revoke all on function public.resolve_community_report(uuid, text, text) from public;
revoke all on function public.restrict_community_member(uuid, uuid, int, text) from public;
revoke all on function public.lift_community_restriction(uuid, uuid) from public;
revoke all on function public.community_moderation_queue(uuid, text, int, int) from public;
revoke all on function public.create_community_group(uuid, text, text, uuid) from public;
revoke all on function public.community_groups_list(uuid) from public;
revoke all on function public.community_group_people(uuid) from public;
revoke all on function public.set_community_guidelines(uuid, text) from public;
revoke all on function public.community_summary(uuid, date, date) from public;
grant execute on function public.publish_community_announcement(uuid, text, text, text, timestamptz, boolean) to authenticated;
grant execute on function public.update_community_announcement(uuid, text, text, text, timestamptz) to authenticated;
grant execute on function public.pin_community_announcement(uuid, boolean) to authenticated;
grant execute on function public.archive_community_announcement(uuid, boolean) to authenticated;
grant execute on function public.community_announcements(uuid, boolean, int, int) to authenticated;
grant execute on function public.community_feed(uuid, text[], uuid, text, text, boolean, int, int) to authenticated;
grant execute on function public.community_post_comments(uuid) to authenticated;
grant execute on function public.moderate_community_content(text, uuid, text, text) to authenticated;
grant execute on function public.resolve_community_report(uuid, text, text) to authenticated;
grant execute on function public.restrict_community_member(uuid, uuid, int, text) to authenticated;
grant execute on function public.lift_community_restriction(uuid, uuid) to authenticated;
grant execute on function public.community_moderation_queue(uuid, text, int, int) to authenticated;
grant execute on function public.create_community_group(uuid, text, text, uuid) to authenticated;
grant execute on function public.community_groups_list(uuid) to authenticated;
grant execute on function public.community_group_people(uuid) to authenticated;
grant execute on function public.set_community_guidelines(uuid, text) to authenticated;
grant execute on function public.community_summary(uuid, date, date) to authenticated;

notify pgrst, 'reload schema';

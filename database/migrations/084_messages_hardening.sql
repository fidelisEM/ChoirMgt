-- 084: Messages: read receipts only for yourself, a notification when a
-- message arrives, and no way to turn a discussion into an announcement.
-- Needs migrations 001, 037 and 083. Run it BEFORE deploying the app that uses
-- it. Messages, replies and their data are not changed.
--
-- 1. mark_message_as_read, mark_reply_as_read and get_unread_message_count
--    took a user id as a parameter, ran with elevated rights and were open to
--    every signed-in user, so anyone could mark any message read for anyone,
--    or read another person's unread count. They now accept only the caller's
--    own id and only for a message the caller may read.
-- 2. A message now notifies people when it is sent:
--      * addressed to chosen people: those people (kind 'message');
--      * an announcement, reminder or urgent notice for the whole choir: every
--        active member (kind 'community_announcement');
--      * an open discussion: nobody, so a busy board does not flood anyone.
--    A reply notifies the person who wrote the message.
-- 3. Changing a message to an announcement, reminder or urgent notice needs
--    the same permission as writing one, and a message can never move to
--    another choir or another sender.

-- Who may read a message: the rule of the messages policy, as a function the
-- elevated functions below can use.
create or replace function public.message_visible_to(p_user uuid, p_message uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.messages m
    where m.id = p_message
      and public.community_is_member(p_user, m.choir_id)
      and (
        m.recipients is null
        or cardinality(m.recipients) = 0
        or p_user = any (m.recipients)
        or m.sender_id = p_user
        or public.choir_can_for(p_user, m.choir_id, 'send_messages')
      )
  );
$$;
revoke all on function public.message_visible_to(uuid, uuid) from public, anon, authenticated;

create or replace function public.mark_message_as_read(message_uuid uuid, user_uuid uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or user_uuid is distinct from auth.uid() then
    raise exception 'You can only mark your own reading' using errcode = '42501';
  end if;
  if not public.message_visible_to(auth.uid(), message_uuid) then
    raise exception 'You cannot read this message' using errcode = '42501';
  end if;
  update public.messages
  set read_by = array_append(coalesce(read_by, '{}'::uuid[]), user_uuid)
  where id = message_uuid
    and not (user_uuid = any (coalesce(read_by, '{}'::uuid[])))
    and is_active = true;
  return found;
end;
$$;

create or replace function public.mark_reply_as_read(reply_uuid uuid, user_uuid uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  mid uuid;
begin
  if auth.uid() is null or user_uuid is distinct from auth.uid() then
    raise exception 'You can only mark your own reading' using errcode = '42501';
  end if;
  select message_id into mid from public.message_replies where id = reply_uuid;
  if mid is null or not public.message_visible_to(auth.uid(), mid) then
    raise exception 'You cannot read this reply' using errcode = '42501';
  end if;
  update public.message_replies
  set read_by = array_append(coalesce(read_by, '{}'::uuid[]), user_uuid)
  where id = reply_uuid
    and not (user_uuid = any (coalesce(read_by, '{}'::uuid[])))
    and is_active = true;
  return found;
end;
$$;

create or replace function public.get_unread_message_count(choir_uuid uuid, user_uuid uuid)
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or user_uuid is distinct from auth.uid() then
    raise exception 'You can only ask about your own messages' using errcode = '42501';
  end if;
  return (
    select count(*)::int
    from public.messages m
    where m.choir_id = choir_uuid
      and m.is_active = true
      and m.sender_id <> user_uuid
      and not (user_uuid = any (coalesce(m.read_by, '{}'::uuid[])))
      and public.message_visible_to(user_uuid, m.id)
  );
end;
$$;

-- A message keeps its choir and its sender, and a promotion to an official
-- notice needs the right to send one.
create or replace function public.messages_guard_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.choir_id is distinct from old.choir_id or new.sender_id is distinct from old.sender_id then
    raise exception 'A message cannot move to another choir or sender' using errcode = 'P0001';
  end if;
  if auth.uid() is not null
     and new.type is distinct from old.type
     and new.type::text in ('announcement', 'reminder', 'urgent')
     and not public.choir_can(new.choir_id, 'send_messages') then
    raise exception 'Only people who may send messages can make an official notice' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists messages_guard_update on public.messages;
create trigger messages_guard_update before update on public.messages
  for each row execute function public.messages_guard_update();

-- Notify on arrival.
create or replace function public.notify_message_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  who uuid[];
begin
  if coalesce(current_setting('app.skip_message_notify', true), '') = 'on' or not new.is_active then
    return new;
  end if;
  if new.recipients is not null and cardinality(new.recipients) > 0 then
    select coalesce(array_agg(distinct cm.user_id), '{}'::uuid[]) into who
    from public.choir_members cm
    where cm.choir_id = new.choir_id and cm.user_id = any (new.recipients)
      and cm.status::text = 'active' and cm.user_id <> new.sender_id;
    perform public.notify_users(who, new.choir_id, 'message', new.subject, left(new.content, 160), new.id);
  elsif new.type::text in ('announcement', 'reminder', 'urgent') then
    select coalesce(array_agg(distinct cm.user_id), '{}'::uuid[]) into who
    from public.choir_members cm
    where cm.choir_id = new.choir_id and cm.status::text = 'active'
      and cm.user_id is not null and cm.user_id <> new.sender_id;
    perform public.notify_users(who, new.choir_id, 'community_announcement', new.subject, left(new.content, 160), new.id);
  end if;
  return new;
end;
$$;
drop trigger if exists messages_notify_insert on public.messages;
create trigger messages_notify_insert after insert on public.messages
  for each row execute function public.notify_message_insert();

create or replace function public.notify_message_reply()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  m record;
begin
  select choir_id, sender_id, subject into m from public.messages where id = new.message_id;
  if m.sender_id is not null and m.sender_id <> new.sender_id then
    perform public.notify_users(array[m.sender_id], m.choir_id, 'message',
      'New reply: ' || m.subject, left(new.content, 160), new.message_id);
  end if;
  return new;
end;
$$;
drop trigger if exists message_replies_notify on public.message_replies;
create trigger message_replies_notify after insert on public.message_replies
  for each row execute function public.notify_message_reply();

-- Loading a board and its replies at a time uses these.
create index if not exists messages_choir_created_idx
  on public.messages (choir_id, created_at desc) where is_active;
create index if not exists message_replies_message_idx
  on public.message_replies (message_id, created_at);

-- The official-announcement function from 083, with the trigger above told to
-- stay quiet for its own insert (it notifies the choir itself).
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
  -- The message trigger would notify the choir too; this function does it
  -- itself below, so the trigger is told to stay quiet for this insert.
  perform set_config('app.skip_message_notify', 'on', true);
  insert into public.messages (choir_id, sender_id, sender_name, subject, content, type, recipients, expires_at, pinned_at)
  values (p_choir, me, coalesce(name, ''), btrim(p_subject), btrim(p_content),
          (case p_priority when 'urgent' then 'urgent' when 'important' then 'reminder' else 'announcement' end)::message_type,
          '{}', p_expires, case when p_pin then now() end)
  returning messages.id into new_id;
  perform set_config('app.skip_message_notify', '', true);
  perform public.community_log_add(p_choir, 'announcement', new_id, 'published', btrim(p_subject));
  perform public.notify_users(
    array(select cm.user_id from public.choir_members cm
          where cm.choir_id = p_choir and cm.status::text = 'active' and cm.user_id is not null and cm.user_id <> me),
    p_choir, 'community_announcement', btrim(p_subject), left(btrim(p_content), 160), new_id);
  return new_id;
end;
$$;

revoke all on function public.mark_message_as_read(uuid, uuid) from public, anon;
revoke all on function public.mark_reply_as_read(uuid, uuid) from public, anon;
revoke all on function public.get_unread_message_count(uuid, uuid) from public, anon;
grant execute on function public.mark_message_as_read(uuid, uuid) to authenticated;
grant execute on function public.mark_reply_as_read(uuid, uuid) to authenticated;
grant execute on function public.get_unread_message_count(uuid, uuid) to authenticated;

notify pgrst, 'reload schema';

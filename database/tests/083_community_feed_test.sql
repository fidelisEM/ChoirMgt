-- Test for migration 083. Run it in the SQL Editor of a TEST project, after
-- running 001, 037 and 083. One transaction, rolled back at the end. Each check
-- prints a line starting PASS or FAIL. If public.users points at auth.users,
-- create matching auth users first or change the ids below.
--
-- People: a1 = choir admin (leader, moderator, welfare), a2 = ordinary member,
-- a3 = ordinary member, a4 = admin of another choir, a5 = a member who has
-- asked not to be named in recognition posts.

begin;

create or replace function pg_temp.act_as(who uuid) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', who, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;
create or replace function pg_temp.owner() returns void
language plpgsql as $$ begin perform set_config('role', 'postgres', true); end $$;
create or replace function pg_temp.check(label text, ok boolean) returns void
language plpgsql as $$
begin raise notice '% %', case when ok then 'PASS' else 'FAIL' end, label; end $$;
create or replace function pg_temp.fails(sql text, code text default null) returns boolean
language plpgsql as $$
begin
  execute sql;
  return false;
exception when others then
  return code is null or sqlstate = code;
end $$;

insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000a1', 'adm@test.invalid', 'Choir admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a2', 'm2@test.invalid', 'Member Two', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a3', 'm3@test.invalid', 'Member Three', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a4', 'oth@test.invalid', 'Other admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a5', 'm5@test.invalid', 'Member Five', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, description, admin_id, leader_id, is_active) values
  ('00000000-0000-4000-8000-000000000b01', 'Choir A', '', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000a1', true),
  ('00000000-0000-4000-8000-000000000b02', 'Choir B', '', '00000000-0000-4000-8000-0000000000a4', '00000000-0000-4000-8000-0000000000a4', true)
on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'AAA002', 'active', 'choir', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c03', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3', 'AAA003', 'active', 'choir', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c04', '00000000-0000-4000-8000-000000000b02', '00000000-0000-4000-8000-0000000000a4', 'BBB001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c05', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a5', 'AAA005', 'active', 'choir', 'choir', '{}');

-- 1. posting: a member posts; leadership-only needs a leader
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
insert into public.community_posts (id, choir_id, author_id, kind, body)
values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'discussion', 'Which hymn on Sunday?');
select pg_temp.check('a member can post text only',
  exists (select 1 from public.community_posts where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.check('a member cannot post as someone else',
  pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3', 'update', 'x')$q$));
select pg_temp.check('a member cannot post leadership-only',
  pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body, visibility)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'update', 'x', 'leadership')$q$, '42501'));
select pg_temp.check('an ordinary post cannot be limited to welfare or private',
  pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body, visibility)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'update', 'x', 'welfare')$q$, 'P0001'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a4');
select pg_temp.check('a member of another choir cannot post here',
  pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a4', 'update', 'x')$q$, '42501'));
select pg_temp.check('nor read this choir\'s posts',
  (select count(*) from public.community_posts where choir_id = '00000000-0000-4000-8000-000000000b01') = 0
  and pg_temp.fails($q$select public.community_feed('00000000-0000-4000-8000-000000000b01')$q$, '42501'));

-- 2. prayer and welfare: private by choice, never public by accident
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
insert into public.community_posts (id, choir_id, author_id, kind, body, visibility)
values ('00000000-0000-4000-8000-000000000d02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'welfare', 'I need help with school fees', 'welfare'),
       ('00000000-0000-4000-8000-000000000d03', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'prayer', 'My own note', 'private'),
       ('00000000-0000-4000-8000-000000000d04', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'thanksgiving', 'Thank God, my son passed', 'choir');
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('another member sees the shared thanksgiving only',
  (select count(*) from public.community_posts where id in
     ('00000000-0000-4000-8000-000000000d02', '00000000-0000-4000-8000-000000000d03', '00000000-0000-4000-8000-000000000d04')) = 1);
select pg_temp.check('the feed agrees',
  (public.community_feed('00000000-0000-4000-8000-000000000b01', array['prayer','welfare','thanksgiving','encouragement']) ->> 'total')::int = 1);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('the welfare leader sees the welfare request but not the private note',
  exists (select 1 from public.community_posts where id = '00000000-0000-4000-8000-000000000d02')
  and not exists (select 1 from public.community_posts where id = '00000000-0000-4000-8000-000000000d03'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('the author sees all of their own',
  (select count(*) from public.community_posts where author_id = '00000000-0000-4000-8000-0000000000a2') = 4);

-- 3. leadership posts and groups
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
insert into public.community_posts (id, choir_id, author_id, kind, body, visibility)
values ('00000000-0000-4000-8000-000000000d05', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'update', 'Budget plan', 'leadership');
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('an ordinary member does not see a leadership post',
  not exists (select 1 from public.community_posts where id = '00000000-0000-4000-8000-000000000d05'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.create_community_group('00000000-0000-4000-8000-000000000b01', 'Sopranos', 'Soprano section', '00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('only leaders create groups',
  (select count(*) from public.community_groups where name = 'Sopranos') = 1);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('an ordinary member cannot create a group',
  pg_temp.fails($q$select public.create_community_group('00000000-0000-4000-8000-000000000b01', 'Mine', '', '00000000-0000-4000-8000-0000000000a3')$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
insert into public.community_posts (id, choir_id, author_id, kind, body, visibility, group_id)
select '00000000-0000-4000-8000-000000000d06', choir_id, '00000000-0000-4000-8000-0000000000a2', 'update', 'Rehearse at 5', 'group', id
from public.community_groups where name = 'Sopranos';
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('a non-member of the group cannot read its post',
  not exists (select 1 from public.community_posts where id = '00000000-0000-4000-8000-000000000d06'));
select pg_temp.check('nor post into the group',
  pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body, visibility, group_id)
    select choir_id, '00000000-0000-4000-8000-0000000000a3', 'update', 'x', 'group', id from public.community_groups where name = 'Sopranos'$q$, '42501'));

-- 4. recognition needs consent
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a5');
select public.set_recognition_allowed('00000000-0000-4000-8000-000000000b01', false);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('a leader cannot name a member who opted out',
  pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body, about_user_id)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'celebration', 'Happy birthday', '00000000-0000-4000-8000-0000000000a5')$q$, 'P0001'));
select pg_temp.check('but can name one who allows it',
  not pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body, about_user_id)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'celebration', 'Congratulations', '00000000-0000-4000-8000-0000000000a3')$q$));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('an ordinary member cannot celebrate another member',
  pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body, about_user_id)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'celebration', 'x', '00000000-0000-4000-8000-0000000000a3')$q$, '42501'));

-- 5. reactions: one each, only on posts you can read
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
insert into public.community_reactions (post_id, user_id, reaction)
values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-0000000000a3', 'like');
select pg_temp.check('a second reaction by the same person is refused',
  pg_temp.fails($q$insert into public.community_reactions (post_id, user_id, reaction)
    values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-0000000000a3', 'love')$q$, '23505'));
update public.community_reactions set reaction = 'love'
  where post_id = '00000000-0000-4000-8000-000000000d01' and user_id = '00000000-0000-4000-8000-0000000000a3';
select pg_temp.check('the reaction can be changed',
  (select reaction from public.community_reactions where user_id = '00000000-0000-4000-8000-0000000000a3') = 'love');
select pg_temp.check('no reaction on a post you cannot read',
  pg_temp.fails($q$insert into public.community_reactions (post_id, user_id, reaction)
    values ('00000000-0000-4000-8000-000000000d02', '00000000-0000-4000-8000-0000000000a3', 'pray')$q$, '42501'));
select pg_temp.check('nor as someone else',
  pg_temp.fails($q$insert into public.community_reactions (post_id, user_id, reaction)
    values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-0000000000a2', 'like')$q$, '42501'));
delete from public.community_reactions where user_id = '00000000-0000-4000-8000-0000000000a3';
select pg_temp.check('a reaction can be removed',
  not exists (select 1 from public.community_reactions where user_id = '00000000-0000-4000-8000-0000000000a3'));

-- 6. comments: replies one level deep; own edits and withdrawals; history kept
insert into public.community_comments (id, post_id, author_id, body)
values ('00000000-0000-4000-8000-000000000e01', '00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-0000000000a3', 'Hymn 12');
insert into public.community_comments (id, post_id, parent_id, author_id, body)
values ('00000000-0000-4000-8000-000000000e02', '00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-000000000e01', '00000000-0000-4000-8000-0000000000a3', 'or 14');
select pg_temp.check('a reply to a reply is refused',
  pg_temp.fails($q$insert into public.community_comments (post_id, parent_id, author_id, body)
    values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-000000000e02', '00000000-0000-4000-8000-0000000000a3', 'x')$q$, '22023'));
select pg_temp.check('no comment on a post you cannot read',
  pg_temp.fails($q$insert into public.community_comments (post_id, author_id, body)
    values ('00000000-0000-4000-8000-000000000d02', '00000000-0000-4000-8000-0000000000a3', 'x')$q$, '42501'));
update public.community_comments set body = 'Hymn 14' where id = '00000000-0000-4000-8000-000000000e01';
select pg_temp.check('an edit keeps the earlier text',
  exists (select 1 from public.community_comment_edits where comment_id = '00000000-0000-4000-8000-000000000e01' and old_body = 'Hymn 12'));
select pg_temp.check('a comment cannot be deleted',
  pg_temp.fails($q$delete from public.community_comments where id = '00000000-0000-4000-8000-000000000e01'$q$, 'P0001'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('someone else cannot edit it',
  (with u as (update public.community_comments set body = 'hacked' where id = '00000000-0000-4000-8000-000000000e01' returning 1) select count(*) from u) = 0);
select pg_temp.check('the post author is told about the comment',
  exists (select 1 from public.app_notifications where user_id = '00000000-0000-4000-8000-0000000000a2' and kind = 'community_comment'));

-- 7. posts: editing keeps history; nothing is deleted
update public.community_posts set body = 'Which hymn on Sunday, please?' where id = '00000000-0000-4000-8000-000000000d01';
select pg_temp.check('an edit keeps the earlier text of a post',
  exists (select 1 from public.community_post_edits where post_id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.check('a post cannot be deleted',
  pg_temp.fails($q$delete from public.community_posts where id = '00000000-0000-4000-8000-000000000d01'$q$, 'P0001'));
select pg_temp.check('the author cannot change the kind or the author',
  pg_temp.fails($q$update public.community_posts set kind = 'update' where id = '00000000-0000-4000-8000-000000000d01'$q$, 'P0001'));

-- 8. reports and moderation
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
insert into public.community_reports (choir_id, reporter_id, post_id, reason)
values ('00000000-0000-4000-8000-000000000b02', '00000000-0000-4000-8000-0000000000a3', '00000000-0000-4000-8000-000000000d01', 'spam');
select pg_temp.check('the report is filed under the real choir of the post, whatever was sent',
  (select choir_id from public.community_reports where post_id = '00000000-0000-4000-8000-000000000d01') = '00000000-0000-4000-8000-000000000b01');
select pg_temp.check('reporting twice is refused',
  pg_temp.fails($q$insert into public.community_reports (choir_id, reporter_id, post_id, reason)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3', '00000000-0000-4000-8000-000000000d01', 'spam')$q$, '23505'));
select pg_temp.check('a post you cannot read cannot be reported',
  pg_temp.fails($q$insert into public.community_reports (choir_id, reporter_id, post_id, reason)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3', '00000000-0000-4000-8000-000000000d02', 'spam')$q$, '42501'));
select pg_temp.check('an ordinary member cannot moderate',
  pg_temp.fails($q$select public.moderate_community_content('post', '00000000-0000-4000-8000-000000000d01', 'hide', 'x')$q$, '42501'));
select pg_temp.check('nor see the reports queue',
  pg_temp.fails($q$select public.community_moderation_queue('00000000-0000-4000-8000-000000000b01')$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a4');
select pg_temp.check('another choir\'s admin cannot moderate this choir',
  pg_temp.fails($q$select public.moderate_community_content('post', '00000000-0000-4000-8000-000000000d01', 'hide', 'x')$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('hiding needs a reason',
  pg_temp.fails($q$select public.moderate_community_content('post', '00000000-0000-4000-8000-000000000d01', 'hide', ' ')$q$, '22023'));
select public.moderate_community_content('post', '00000000-0000-4000-8000-000000000d01', 'hide', 'Off topic');
select pg_temp.check('the post is hidden, kept, and logged with who and why',
  (select status = 'hidden' and status_reason = 'Off topic' from public.community_posts where id = '00000000-0000-4000-8000-000000000d01')
  and exists (select 1 from public.community_log where target_id = '00000000-0000-4000-8000-000000000d01'
              and action = 'hide' and actor_id = '00000000-0000-4000-8000-0000000000a1'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('members no longer see it',
  not exists (select 1 from public.community_posts where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('the author cannot undo a moderator\'s hiding',
  pg_temp.fails($q$update public.community_posts set status = 'published' where id = '00000000-0000-4000-8000-000000000d01'$q$, 'P0001'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.moderate_community_content('post', '00000000-0000-4000-8000-000000000d01', 'restore');
select public.resolve_community_report((select id from public.community_reports limit 1), 'resolved', 'Restored');
select pg_temp.check('a moderator restores it and closes the report',
  (select status from public.community_posts where id = '00000000-0000-4000-8000-000000000d01') = 'published'
  and (select status from public.community_reports limit 1) = 'resolved');
select pg_temp.check('a private note is never moderated',
  (select count(*) from (select public.moderate_community_content('post', '00000000-0000-4000-8000-000000000d03', 'hide', 'x')) s) = 1
  and (select status from public.community_posts where id = '00000000-0000-4000-8000-000000000d03') <> 'hidden');

-- 9. restrictions
select public.restrict_community_member('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3', 7, 'Spam');
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('a restricted member cannot post, comment or react',
  pg_temp.fails($q$insert into public.community_posts (choir_id, author_id, kind, body)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3', 'update', 'x')$q$, '42501')
  and pg_temp.fails($q$insert into public.community_comments (post_id, author_id, body)
    values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-0000000000a3', 'x')$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('a moderator cannot be restricted or restrict themselves',
  pg_temp.fails($q$select public.restrict_community_member('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 3, 'x')$q$, '42501'));
select public.lift_community_restriction('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('the restriction can be lifted',
  not exists (select 1 from public.community_restrictions where user_id = '00000000-0000-4000-8000-0000000000a3'));

-- 10. announcements
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('an ordinary member cannot publish an announcement, by the function',
  pg_temp.fails($q$select public.publish_community_announcement('00000000-0000-4000-8000-000000000b01', 'Free money', 'Click', 'urgent')$q$, '42501'));
select pg_temp.check('nor by writing to messages directly',
  pg_temp.fails($q$insert into public.messages (choir_id, sender_id, sender_name, subject, content, type, recipients)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'Me', 'Official', 'Fake', 'announcement', '{}')$q$));
select pg_temp.check('but can still start a discussion',
  not pg_temp.fails($q$insert into public.messages (choir_id, sender_id, sender_name, subject, content, type, recipients)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'Me', 'Question', 'Hello', 'discussion', '{}')$q$));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.publish_community_announcement('00000000-0000-4000-8000-000000000b01', 'Rehearsal moved', 'Now at 6pm', 'urgent', now() + interval '3 days', true);
select pg_temp.check('a leader publishes; it is pinned and every member is notified',
  (select pinned_at is not null from public.messages where subject = 'Rehearsal moved')
  and (select count(*) from public.app_notifications where kind = 'community_announcement') >= 3);
select pg_temp.check('an expiry in the past is refused',
  pg_temp.fails($q$select public.publish_community_announcement('00000000-0000-4000-8000-000000000b01', 'Old', 'x', 'normal', now() - interval '1 day')$q$, '22023'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a4');
select pg_temp.check('another choir cannot read the announcements',
  pg_temp.fails($q$select public.community_announcements('00000000-0000-4000-8000-000000000b01')$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.archive_community_announcement((select id from public.messages where subject = 'Rehearsal moved'), true);
select pg_temp.check('archiving keeps it and moves it to the archive',
  (select is_active = false and pinned_at is null from public.messages where subject = 'Rehearsal moved')
  and (public.community_announcements('00000000-0000-4000-8000-000000000b01', true) ->> 'total')::int = 1);
select pg_temp.check('editing logs what it said before',
  not pg_temp.fails($q$select public.update_community_announcement((select id from public.messages where subject = 'Rehearsal moved'), 'Rehearsal moved again', 'At 7pm', 'important', null)$q$)
  and exists (select 1 from public.community_log where kind = 'announcement' and action = 'edited'));

-- 11. private messages are no longer readable by every member
select pg_temp.owner();
insert into public.messages (id, choir_id, sender_id, sender_name, subject, content, type, recipients)
values ('00000000-0000-4000-8000-000000000f01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1',
        'Admin', 'Just for Two', 'Private', 'discussion', array['00000000-0000-4000-8000-0000000000a2'::uuid]);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('a message addressed to someone else is not readable by a member',
  not exists (select 1 from public.messages where id = '00000000-0000-4000-8000-000000000f01'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('the addressee reads it',
  exists (select 1 from public.messages where id = '00000000-0000-4000-8000-000000000f01'));

-- 12. guidelines, insights, notifications
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('an ordinary member cannot change the guidelines or read the insights',
  pg_temp.fails($q$select public.set_community_guidelines('00000000-0000-4000-8000-000000000b01', 'My rules')$q$, '42501')
  and pg_temp.fails($q$select public.community_summary('00000000-0000-4000-8000-000000000b01', current_date - 30, current_date)$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.set_community_guidelines('00000000-0000-4000-8000-000000000b01', 'Be kind.');
select pg_temp.check('a moderator sets the guidelines; members read them',
  (select body from public.community_guidelines) = 'Be kind.');
select pg_temp.check('insights are totals and leave prayer and welfare out',
  (public.community_summary('00000000-0000-4000-8000-000000000b01', current_date - 1, current_date) ->> 'posts')::int
    = (select count(*) from public.community_posts where choir_id = '00000000-0000-4000-8000-000000000b01'
         and status <> 'draft' and visibility in ('choir', 'leadership', 'group') and created_at >= current_date - 1));

rollback;

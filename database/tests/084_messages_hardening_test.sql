-- Test for migration 084. Run it in the SQL Editor of a TEST project, after
-- running 001, 037, 083 and 084. One transaction, rolled back at the end. Each
-- check prints a line starting PASS or FAIL.
--
-- People: a1 = choir admin, a2 and a3 = ordinary members, a4 = admin of
-- another choir.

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

-- 1. a message to chosen people, and a whole-choir one
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
insert into public.messages (id, choir_id, sender_id, sender_name, subject, content, type, recipients)
values ('00000000-0000-4000-8000-000000000e01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'Member Two', 'Just us', 'Private chat', 'discussion', array['00000000-0000-4000-8000-0000000000a3'::uuid]);
insert into public.messages (id, choir_id, sender_id, sender_name, subject, content, type, recipients)
values ('00000000-0000-4000-8000-000000000e02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'Member Two', 'Open board', 'Anyone', 'discussion', '{}');
select pg_temp.owner();
select pg_temp.check('a message to chosen people notifies exactly them',
  (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e01' and user_id = '00000000-0000-4000-8000-0000000000a3') = 1
  and (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e01') = 1);
select pg_temp.check('an open discussion notifies nobody',
  (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e02') = 0);

-- 2. an ordinary member cannot make an official notice, by insert or by edit
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('a member cannot post an announcement',
  pg_temp.fails($q$insert into public.messages (choir_id, sender_id, sender_name, subject, content, type)
    values ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'x', 'x', 'x', 'announcement')$q$));
select pg_temp.check('nor change a discussion into an urgent notice',
  pg_temp.fails($q$update public.messages set type = 'urgent' where id = '00000000-0000-4000-8000-000000000e02'$q$, '42501'));
select pg_temp.check('a message cannot be moved to another sender',
  pg_temp.fails($q$update public.messages set sender_id = '00000000-0000-4000-8000-0000000000a3' where id = '00000000-0000-4000-8000-000000000e02'$q$));

-- 3. a leader's announcement notifies the choir, not the sender
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
insert into public.messages (id, choir_id, sender_id, sender_name, subject, content, type)
values ('00000000-0000-4000-8000-000000000e03', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'Admin', 'Rehearsal moved', 'Now at 5', 'announcement');
select pg_temp.owner();
select pg_temp.check('an announcement reaches every other active member',
  (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e03') >= 2
  and not exists (select 1 from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e03' and user_id = '00000000-0000-4000-8000-0000000000a1'));

-- 4. read receipts are for yourself, and only for what you may read
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('you can mark a message you may read as read',
  public.mark_message_as_read('00000000-0000-4000-8000-000000000e03', '00000000-0000-4000-8000-0000000000a2'));
select pg_temp.check('you cannot mark it read for someone else',
  pg_temp.fails($q$select public.mark_message_as_read('00000000-0000-4000-8000-000000000e03', '00000000-0000-4000-8000-0000000000a3')$q$, '42501'));
select pg_temp.check('you cannot ask someone else\'s unread count',
  pg_temp.fails($q$select public.get_unread_message_count('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3')$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('your own unread count counts what you may read',
  public.get_unread_message_count('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3') >= 2);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a4');
select pg_temp.check('another choir\'s admin cannot mark a message read',
  pg_temp.fails($q$select public.mark_message_as_read('00000000-0000-4000-8000-000000000e03', '00000000-0000-4000-8000-0000000000a4')$q$, '42501'));

-- 5. a reply notifies the writer of the message
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
insert into public.message_replies (id, message_id, sender_id, sender_name, content)
values ('00000000-0000-4000-8000-000000000f01', '00000000-0000-4000-8000-000000000e01', '00000000-0000-4000-8000-0000000000a3', 'Member Three', 'Thanks');
select pg_temp.owner();
select pg_temp.check('the writer is told about a reply',
  exists (select 1 from public.app_notifications where user_id = '00000000-0000-4000-8000-0000000000a2' and ref_id = '00000000-0000-4000-8000-000000000e01'));

rollback;

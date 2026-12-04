-- Test for migration 088. Run it in the SQL Editor of a TEST project, after
-- running 025, 037, 045, 054, 084, 087 and 088. One transaction, rolled back at
-- the end. Each check prints a line starting PASS or FAIL.
-- People: a1 = choir admin, a2 = ordinary member.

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
  ('00000000-0000-4000-8000-0000000000a2', 'm2@test.invalid', 'Member Two', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, description, admin_id, leader_id, is_active)
values ('00000000-0000-4000-8000-000000000b01', 'Choir A', '', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000a1', true) on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'AAA002', 'active', 'choir', 'choir', '{}');

-- 1. who may save, and the limits
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('an ordinary member cannot save settings',
  pg_temp.fails($q$select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 15, true, 24, true, 3)$q$, '42501'));
select pg_temp.check('nor a template',
  pg_temp.fails($q$select public.save_message_template('00000000-0000-4000-8000-000000000b01', 'welcome', 'Hi', 'Hello')$q$, '42501'));
select pg_temp.check('nor write to the table directly',
  pg_temp.fails($q$insert into public.choir_settings (choir_id) values ('00000000-0000-4000-8000-000000000b01')$q$));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('the admin can save',
  not pg_temp.fails($q$select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 20, true, 24, true, 3)$q$));
select pg_temp.check('a grace period out of range is refused',
  pg_temp.fails($q$select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 120, true, 24, true, 3)$q$));
select pg_temp.check('so is a reminder window out of range',
  pg_temp.fails($q$select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 15, true, 0, true, 3)$q$));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('a member can read the choir settings',
  (select grace_minutes from public.choir_settings where choir_id = '00000000-0000-4000-8000-000000000b01') = 20);

-- 2. event reminders: once, in the window, only when on
select pg_temp.owner();
insert into public.events (id, choir_id, title, starts_at, status)
values ('00000000-0000-4000-8000-000000000e01', '00000000-0000-4000-8000-000000000b01', 'Rehearsal', now() + interval '10 hours', 'published'),
       ('00000000-0000-4000-8000-000000000e02', '00000000-0000-4000-8000-000000000b01', 'Far away', now() + interval '10 days', 'published');
select public.send_event_reminders();
select pg_temp.check('an event inside the window is reminded to every member',
  (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e01' and kind = 'event') = 2);
select pg_temp.check('one far away is not',
  (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e02') = 0);
select public.send_event_reminders();
select pg_temp.check('running it again does not remind twice',
  (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e01' and kind = 'event') = 2);
update public.events set starts_at = now() + interval '11 hours' where id = '00000000-0000-4000-8000-000000000e01';
select pg_temp.check('a moved start time can be reminded again',
  (select reminded_at from public.events where id = '00000000-0000-4000-8000-000000000e01') is null);

select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 20, false, 24, true, 3);
select pg_temp.owner();
update public.events set reminded_at = null where id = '00000000-0000-4000-8000-000000000e01';
delete from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e01';
select public.send_event_reminders();
select pg_temp.check('with event reminders off nobody is reminded',
  (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e01') = 0);

-- 3. a member who switched events off is still left alone
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 20, true, 24, true, 3);
select pg_temp.owner();
insert into public.notification_preferences (user_id, category, enabled) values ('00000000-0000-4000-8000-0000000000a2', 'events', false);
select public.send_event_reminders();
select pg_temp.check('a member who switched events off is not reminded, the admin is',
  (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e01' and user_id = '00000000-0000-4000-8000-0000000000a2') = 0
  and (select count(*) from public.app_notifications where ref_id = '00000000-0000-4000-8000-000000000e01' and user_id = '00000000-0000-4000-8000-0000000000a1') = 1);

-- 4. contribution reminders follow the choir's choice
insert into public.contributions (id, choir_id, kind, title, due_date, status)
values ('00000000-0000-4000-8000-000000000f01', '00000000-0000-4000-8000-000000000b01', 'special', 'Retreat', current_date + 2, 'active');
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 20, true, 24, false, 3);
select pg_temp.owner();
select public.send_due_contribution_reminders();
select pg_temp.check('with contribution reminders off none are sent',
  (select last_reminded_at from public.contributions where id = '00000000-0000-4000-8000-000000000f01') is null);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 20, true, 24, true, 1);
select pg_temp.owner();
select public.send_due_contribution_reminders();
select pg_temp.check('a contribution due in 2 days is not yet inside a 1-day window',
  (select last_reminded_at from public.contributions where id = '00000000-0000-4000-8000-000000000f01') is null);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_choir_settings('00000000-0000-4000-8000-000000000b01', 20, true, 24, true, 3);
select pg_temp.owner();
select public.send_due_contribution_reminders();
select pg_temp.check('inside a 3-day window it is sent',
  (select last_reminded_at from public.contributions where id = '00000000-0000-4000-8000-000000000f01') is not null);

-- 5. templates: save, an unknown key is refused, reset
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.save_message_template('00000000-0000-4000-8000-000000000b01', 'welcome', ' Karibu ', ' Karibu kwaya ');
select pg_temp.check('a template is saved trimmed',
  (select subject from public.message_templates where choir_id = '00000000-0000-4000-8000-000000000b01' and key = 'welcome') = 'Karibu');
select pg_temp.check('an unknown template key is refused',
  pg_temp.fails($q$select public.save_message_template('00000000-0000-4000-8000-000000000b01', 'spam', 'x', 'y')$q$));
select pg_temp.check('a blank template is refused',
  pg_temp.fails($q$select public.save_message_template('00000000-0000-4000-8000-000000000b01', 'welcome', '  ', 'y')$q$));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('members can read the choir\'s templates',
  (select count(*) from public.message_templates where choir_id = '00000000-0000-4000-8000-000000000b01') = 1);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.reset_message_template('00000000-0000-4000-8000-000000000b01', 'welcome');
select pg_temp.check('resetting returns to the built-in wording',
  (select count(*) from public.message_templates where choir_id = '00000000-0000-4000-8000-000000000b01') = 0);

rollback;

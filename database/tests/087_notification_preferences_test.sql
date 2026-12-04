-- Test for migration 087. Run it in the SQL Editor of a TEST project, after
-- running 037 and 087. One transaction, rolled back at the end. Each check
-- prints a line starting PASS or FAIL.
-- People: a2 and a3 = ordinary members of one choir.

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
  ('00000000-0000-4000-8000-0000000000a2', 'm2@test.invalid', 'Member Two', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a3', 'm3@test.invalid', 'Member Three', 'choirMember', true)
on conflict (id) do nothing;

select pg_temp.check('kinds map to their categories',
  public.notification_category('event_changed') = 'events'
  and public.notification_category('payment_recorded') = 'payments'
  and public.notification_category('message') = 'messages'
  and public.notification_category('community_reply') = 'community'
  and public.notification_category('project_task') = 'projects');
select pg_temp.check('membership notifications are essential (no category)',
  public.notification_category('join_approved') is null
  and public.notification_category('role_changed') is null
  and public.notification_category('member_request') is null);

-- a2 switches events off
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
insert into public.notification_preferences (user_id, category, enabled)
values ('00000000-0000-4000-8000-0000000000a2', 'events', false);
select pg_temp.check('a person cannot set someone else\'s preference',
  pg_temp.fails($q$insert into public.notification_preferences (user_id, category, enabled)
    values ('00000000-0000-4000-8000-0000000000a3', 'events', false)$q$));
select pg_temp.check('nor an unknown category',
  pg_temp.fails($q$insert into public.notification_preferences (user_id, category, enabled)
    values ('00000000-0000-4000-8000-0000000000a2', 'everything', false)$q$));

select pg_temp.owner();
select public.notify_users(array['00000000-0000-4000-8000-0000000000a2','00000000-0000-4000-8000-0000000000a3']::uuid[],
  null, 'event', 'Rehearsal', 'Tonight', null);
select pg_temp.check('an event notice skips the person who switched events off',
  (select count(*) from public.app_notifications where kind = 'event' and user_id = '00000000-0000-4000-8000-0000000000a2') = 0
  and (select count(*) from public.app_notifications where kind = 'event' and user_id = '00000000-0000-4000-8000-0000000000a3') = 1);

select public.notify_users(array['00000000-0000-4000-8000-0000000000a2']::uuid[], null, 'payment_recorded', 'Paid', 'x', null);
select pg_temp.check('other categories still arrive',
  (select count(*) from public.app_notifications where kind = 'payment_recorded' and user_id = '00000000-0000-4000-8000-0000000000a2') = 1);

select public.notify_users(array['00000000-0000-4000-8000-0000000000a2']::uuid[], null, 'role_changed', 'Role', 'x', null);
select pg_temp.check('essential notices cannot be switched off',
  (select count(*) from public.app_notifications where kind = 'role_changed' and user_id = '00000000-0000-4000-8000-0000000000a2') = 1);

update public.notification_preferences set enabled = true where user_id = '00000000-0000-4000-8000-0000000000a2';
select public.notify_users(array['00000000-0000-4000-8000-0000000000a2']::uuid[], null, 'event', 'Again', 'x', null);
select pg_temp.check('switching it back on brings them back',
  (select count(*) from public.app_notifications where kind = 'event' and user_id = '00000000-0000-4000-8000-0000000000a2') = 1);

rollback;

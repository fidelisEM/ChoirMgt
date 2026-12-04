-- Test for migration 085. Run it in the SQL Editor of a TEST project, after
-- running 001, 031, 033-035 and 085. One transaction, rolled back at the end.
-- Each check prints a line starting PASS or FAIL.
--
-- People: a1 = choir admin (manages music), a2 = ordinary member, a4 = admin
-- of another choir.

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
  ('00000000-0000-4000-8000-0000000000a4', 'oth@test.invalid', 'Other admin', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, description, admin_id, leader_id, is_active) values
  ('00000000-0000-4000-8000-000000000b01', 'Choir A', '', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000a1', true),
  ('00000000-0000-4000-8000-000000000b02', 'Choir B', '', '00000000-0000-4000-8000-0000000000a4', '00000000-0000-4000-8000-0000000000a4', true)
on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'AAA002', 'active', 'choir', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c04', '00000000-0000-4000-8000-000000000b02', '00000000-0000-4000-8000-0000000000a4', 'BBB001', 'active', 'admin', 'choir', '{}');

select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
insert into public.choir_songs (id, choir_id, title, composer, rhythm)
values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-000000000b01', 'Ave Maria', 'X', '4/4'),
       ('00000000-0000-4000-8000-000000000d02', '00000000-0000-4000-8000-000000000b01', 'Gloria', 'Y', '3/4');
insert into public.service_programmes (id, choir_id, title, service_date)
values ('00000000-0000-4000-8000-000000000e01', '00000000-0000-4000-8000-000000000b01', 'Sunday', current_date);

select pg_temp.check('adding a song is in the history',
  (select count(*) from public.music_history where ref_id = '00000000-0000-4000-8000-000000000d01' and action = 'added') = 1);

-- 1. no deleting
select pg_temp.check('a song cannot be deleted',
  pg_temp.fails($q$delete from public.choir_songs where id = '00000000-0000-4000-8000-000000000d01'$q$, 'P0001'));
select pg_temp.check('nor a programme',
  pg_temp.fails($q$delete from public.service_programmes where id = '00000000-0000-4000-8000-000000000e01'$q$, 'P0001'));

-- 2. archiving needs a reason
select pg_temp.check('archiving without a reason is refused',
  pg_temp.fails($q$select public.set_songs_archived(array['00000000-0000-4000-8000-000000000d01']::uuid[], true, '  ')$q$, 'P0001'));
select pg_temp.check('a direct archive update without a reason is refused too',
  pg_temp.fails($q$update public.choir_songs set archived = true where id = '00000000-0000-4000-8000-000000000d01'$q$, 'P0001'));
select pg_temp.check('two songs are archived together with the reason kept',
  public.set_songs_archived(array['00000000-0000-4000-8000-000000000d01','00000000-0000-4000-8000-000000000d02']::uuid[], true, 'Retired') = 2
  and (select archived_reason from public.choir_songs where id = '00000000-0000-4000-8000-000000000d01') = 'Retired'
  and (select archived_by from public.choir_songs where id = '00000000-0000-4000-8000-000000000d01') = '00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('the history says who and why',
  exists (select 1 from public.music_history where ref_id = '00000000-0000-4000-8000-000000000d01'
          and action = 'archived' and reason = 'Retired' and actor_id = '00000000-0000-4000-8000-0000000000a1'));
select pg_temp.check('a song can be restored and the reason is cleared',
  public.set_songs_archived(array['00000000-0000-4000-8000-000000000d01']::uuid[], false, null) = 1
  and (select archived_reason from public.choir_songs where id = '00000000-0000-4000-8000-000000000d01') is null
  and exists (select 1 from public.music_history where ref_id = '00000000-0000-4000-8000-000000000d01' and action = 'restored'));
update public.choir_songs set composer = 'Z' where id = '00000000-0000-4000-8000-000000000d01';
select pg_temp.check('editing a song is logged',
  exists (select 1 from public.music_history where ref_id = '00000000-0000-4000-8000-000000000d01' and action = 'edited'));

-- 3. programmes: archive with a reason, parts replaced as one
select pg_temp.check('a programme parts list is saved in one step',
  public.save_programme_items('00000000-0000-4000-8000-000000000e01',
    '[{"part":"entrance","song_title":"Ave Maria"},{"part":"gloria","song_title":"Gloria"}]'::jsonb) = 2);
select pg_temp.check('a second save replaces them, in order',
  public.save_programme_items('00000000-0000-4000-8000-000000000e01', '[{"part":"communion","song_title":"One"}]'::jsonb) = 1
  and (select count(*) from public.programme_items where programme_id = '00000000-0000-4000-8000-000000000e01') = 1);
select pg_temp.check('a bad list changes nothing',
  pg_temp.fails($q$select public.save_programme_items('00000000-0000-4000-8000-000000000e01', '{"not":"a list"}'::jsonb)$q$, 'P0001')
  and (select count(*) from public.programme_items where programme_id = '00000000-0000-4000-8000-000000000e01') = 1);
select pg_temp.check('a programme needs a reason to be archived',
  pg_temp.fails($q$select public.set_programme_archived('00000000-0000-4000-8000-000000000e01', true, '')$q$, 'P0001')
  and public.set_programme_archived('00000000-0000-4000-8000-000000000e01', true, 'Cancelled'));

-- 4. who may
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('an ordinary member cannot archive songs',
  pg_temp.fails($q$select public.set_songs_archived(array['00000000-0000-4000-8000-000000000d02']::uuid[], false, null)$q$, '42501'));
select pg_temp.check('nor change a programme',
  pg_temp.fails($q$select public.save_programme_items('00000000-0000-4000-8000-000000000e01', '[]'::jsonb)$q$, '42501'));
select pg_temp.check('nor read the history',
  (select count(*) from public.music_history) = 0);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a4');
select pg_temp.check('another choir\'s admin cannot touch these songs',
  pg_temp.fails($q$select public.set_songs_archived(array['00000000-0000-4000-8000-000000000d02']::uuid[], false, null)$q$, '42501'));
select pg_temp.check('the history table cannot be written directly',
  pg_temp.fails($q$insert into public.music_history (choir_id, kind, ref_id, action) values ('00000000-0000-4000-8000-000000000b02', 'song', gen_random_uuid(), 'added')$q$));

rollback;

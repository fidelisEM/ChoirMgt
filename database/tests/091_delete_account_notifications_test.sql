-- Test for migration 091. Run it in the SQL Editor of a TEST project, after
-- running 075 and 091. One transaction, rolled back at the end.
-- The result is a table with one row, which should start with PASS.

begin;

insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000d1', 'gone@test.invalid', 'Leaving', 'choirMember', true);
insert into public.app_notifications (user_id, kind, title, body)
values ('00000000-0000-4000-8000-0000000000d1', 'message', 'Hello', 'Private');

select public.anonymize_account('00000000-0000-4000-8000-0000000000d1');

select case when exists (select 1 from public.app_notifications
                        where user_id = '00000000-0000-4000-8000-0000000000d1')
            then 'FAIL' else 'PASS' end
       || ' deleting an account removes its notifications' as result;

rollback;

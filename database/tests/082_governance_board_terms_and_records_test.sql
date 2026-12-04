-- Test for migration 082. Run it in the SQL Editor of a TEST project, after
-- running 028, 037 and 082. One transaction, rolled back at the end. Each check
-- prints a line starting PASS or FAIL. If public.users points at auth.users,
-- create matching auth users first or change the ids below.
--
-- People: a1 = choir admin (all governance rights), a2 = chairperson with
-- governance rights (leader, position Chairperson), a3 = ordinary member,
-- a4 = admin of another choir, a5 = a member who is not on any body.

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
  ('00000000-0000-4000-8000-0000000000a2', 'chr@test.invalid', 'Chairperson', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a3', 'mem@test.invalid', 'Ordinary member', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a4', 'oth@test.invalid', 'Other choir admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a5', 'fre@test.invalid', 'Free member', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, description, admin_id, leader_id, is_active) values
  ('00000000-0000-4000-8000-000000000b01', 'Choir A', '', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000a1', true),
  ('00000000-0000-4000-8000-000000000b02', 'Choir B', '', '00000000-0000-4000-8000-0000000000a4', '00000000-0000-4000-8000-0000000000a4', true)
on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'AAA002', 'active', 'leader', 'choir', '{"position":"Chairperson"}'),
  ('00000000-0000-4000-8000-000000000c03', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3', 'AAA003', 'active', 'choir', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c04', '00000000-0000-4000-8000-000000000b02', '00000000-0000-4000-8000-0000000000a4', 'BBB001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c05', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a5', 'AAA005', 'active', 'choir', 'choir', '{}');

-- 1. positions: only a choir admin sets them up; the standard set is offered
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('a chairperson cannot configure positions',
  pg_temp.fails($q$select public.seed_governance_positions('00000000-0000-4000-8000-000000000b01')$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('the admin sets up the standard positions',
  public.seed_governance_positions('00000000-0000-4000-8000-000000000b01') = 15);
select pg_temp.check('setting up twice adds nothing',
  public.seed_governance_positions('00000000-0000-4000-8000-000000000b01') = 0);
select pg_temp.owner();
update public.governance_positions set seats = 2
  where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'board' and key = 'member';

-- 2. board appointments
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
insert into public.governance_appointments (id, choir_id, body, position_id, member_id, appointed_on, term_start, term_end, created_by)
select '00000000-0000-4000-8000-000000000e01', choir_id, 'board', id,
       '00000000-0000-4000-8000-000000000c03', current_date, current_date, current_date + 365,
       '00000000-0000-4000-8000-0000000000a1'
from public.governance_positions
where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'board' and key = 'chair';
select pg_temp.check('a board chairperson is appointed from an existing member',
  exists (select 1 from public.governance_appointments where id = '00000000-0000-4000-8000-000000000e01' and status = 'active'));
select pg_temp.check('the same person cannot hold the same seat twice',
  pg_temp.fails($q$insert into public.governance_appointments (choir_id, body, position_id, member_id, appointed_on, term_start)
    select choir_id, 'board', id, '00000000-0000-4000-8000-000000000c03', current_date, current_date
    from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'board' and key = 'chair'$q$));
select pg_temp.check('a single-seat position refuses a second person',
  pg_temp.fails($q$insert into public.governance_appointments (choir_id, body, position_id, member_id, appointed_on, term_start)
    select choir_id, 'board', id, '00000000-0000-4000-8000-000000000c05', current_date, current_date
    from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'board' and key = 'chair'$q$, 'P0001'));
select pg_temp.check('a term cannot end before it starts',
  pg_temp.fails($q$insert into public.governance_appointments (choir_id, body, position_id, member_id, appointed_on, term_start, term_end)
    select choir_id, 'board', id, '00000000-0000-4000-8000-000000000c05', current_date, current_date, current_date - 1
    from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'board' and key = 'secretary'$q$, '23514'));
select pg_temp.check('a person of another choir cannot be appointed',
  pg_temp.fails($q$insert into public.governance_appointments (choir_id, body, position_id, member_id, appointed_on, term_start)
    select choir_id, 'board', id, '00000000-0000-4000-8000-000000000c04', current_date, current_date
    from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'board' and key = 'secretary'$q$, '22023'));

-- 3. board, office and committee seats are separate; none gives access
insert into public.governance_appointments (choir_id, body, position_id, member_id, appointed_on, term_start)
select choir_id, 'office', id, '00000000-0000-4000-8000-000000000c03', current_date, current_date
from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'office' and key = 'chair';
select pg_temp.check('the same person holds a board seat and an office seat as two appointments',
  (select count(*) from public.governance_appointments where member_id = '00000000-0000-4000-8000-000000000c03') = 2);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('being board chairperson gives no governance access',
  pg_temp.fails($q$select public.governance_overview('00000000-0000-4000-8000-000000000b01')$q$, '42501'));
select pg_temp.check('nor the right to appoint',
  pg_temp.fails($q$insert into public.governance_appointments (choir_id, body, position_id, member_id, appointed_on, term_start)
    select choir_id, 'board', id, '00000000-0000-4000-8000-000000000c05', current_date, current_date
    from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'board' and key = 'secretary'$q$));
select pg_temp.check('an ordinary member reads only the current office bearers',
  (public.governance_appointments_page('00000000-0000-4000-8000-000000000b01', 'board', null, 'all') ->> 'manager') = 'false'
  and (select bool_and(r ->> 'body' = 'office' and r ->> 'status' = 'active')
       from jsonb_array_elements(public.governance_appointments_page('00000000-0000-4000-8000-000000000b01', 'board', null, 'all') -> 'rows') r));
select pg_temp.check('and gets no phone or email',
  (select bool_and((r ->> 'phone') is null and (r ->> 'email') is null)
   from jsonb_array_elements(public.governance_appointments_page('00000000-0000-4000-8000-000000000b01') -> 'rows') r));

-- 4. other choirs see nothing
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a4');
select pg_temp.check('another choir\'s admin cannot read this choir\'s governance',
  pg_temp.fails($q$select public.governance_appointments_page('00000000-0000-4000-8000-000000000b01')$q$, '42501'));
select pg_temp.check('nor its overview',
  pg_temp.fails($q$select public.governance_overview('00000000-0000-4000-8000-000000000b01')$q$, '42501'));
select pg_temp.check('nor the appointments table',
  (select count(*) from public.governance_appointments where choir_id = '00000000-0000-4000-8000-000000000b01') = 0);

-- 5. ending keeps the record and the history
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('resigning needs a reason',
  pg_temp.fails($q$select public.end_governance_appointment('00000000-0000-4000-8000-000000000e01', 'resigned', null, ' ')$q$, '22023'));
select public.end_governance_appointment('00000000-0000-4000-8000-000000000e01', 'resigned', current_date, 'Moved away');
select pg_temp.check('the appointment is kept, ended, with its reason and date',
  (select status = 'resigned' and ended_on = current_date and end_reason = 'Moved away'
   from public.governance_appointments where id = '00000000-0000-4000-8000-000000000e01'));
select pg_temp.check('an appointment cannot be deleted',
  pg_temp.fails($q$delete from public.governance_appointments where id = '00000000-0000-4000-8000-000000000e01'$q$, 'P0001'));
select pg_temp.check('an ended appointment cannot be reopened',
  pg_temp.fails($q$update public.governance_appointments set status = 'active' where id = '00000000-0000-4000-8000-000000000e01'$q$, 'P0001'));
select pg_temp.check('who holds the seat cannot be swapped',
  pg_temp.fails($q$update public.governance_appointments set member_id = '00000000-0000-4000-8000-000000000c05'
    where body = 'office' and member_id = '00000000-0000-4000-8000-000000000c03'$q$, 'P0001'));
select pg_temp.check('the seat is free again for someone else',
  not pg_temp.fails($q$insert into public.governance_appointments (choir_id, body, position_id, member_id, appointed_on, term_start)
    select choir_id, 'board', id, '00000000-0000-4000-8000-000000000c05', current_date, current_date
    from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'board' and key = 'chair'$q$));
select pg_temp.check('the change is in the history with who made it',
  exists (select 1 from public.governance_audit where entity_id = '00000000-0000-4000-8000-000000000e01'
          and action = 'status' and new_value = 'resigned' and changed_by = '00000000-0000-4000-8000-0000000000a1'));
select pg_temp.check('the former holder is still listed under former',
  (public.governance_appointments_page('00000000-0000-4000-8000-000000000b01', 'board', null, 'former') ->> 'total')::int = 1);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('nobody can write the history',
  pg_temp.fails($q$insert into public.governance_audit (choir_id, entity, entity_id, action) values ('00000000-0000-4000-8000-000000000b01', 'x', gen_random_uuid(), 'x')$q$));

-- 6. committees: one person on two committees is allowed
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
insert into public.governance_committees (id, choir_id, name) values
  ('00000000-0000-4000-8000-000000000f01', '00000000-0000-4000-8000-000000000b01', 'Finance'),
  ('00000000-0000-4000-8000-000000000f02', '00000000-0000-4000-8000-000000000b01', 'Music');
select pg_temp.check('a committee name is not repeated',
  pg_temp.fails($q$insert into public.governance_committees (choir_id, name) values ('00000000-0000-4000-8000-000000000b01', ' finance ')$q$, '23505'));
insert into public.governance_appointments (choir_id, body, committee_id, position_id, member_id, appointed_on, term_start)
select p.choir_id, 'committee', c.id, p.id, '00000000-0000-4000-8000-000000000c05', current_date, current_date
from public.governance_positions p, public.governance_committees c
where p.choir_id = '00000000-0000-4000-8000-000000000b01' and p.body = 'committee' and p.key = 'member'
  and c.choir_id = p.choir_id;
select pg_temp.check('one person sits on two committees',
  (select count(*) from public.governance_appointments where body = 'committee' and member_id = '00000000-0000-4000-8000-000000000c05') = 2);
select pg_temp.check('a committee seat needs a committee, a board seat must not have one',
  pg_temp.fails($q$insert into public.governance_appointments (choir_id, body, position_id, member_id, appointed_on, term_start)
    select choir_id, 'committee', id, '00000000-0000-4000-8000-000000000c03', current_date, current_date
    from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'committee' and key = 'member'$q$, '23514'));

-- 7. meetings, invitees and attendance
insert into public.board_meetings (id, choir_id, title, meeting_type, held_at, created_by)
values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-000000000b01',
        'Board meeting', 'board', now() + interval '10 days', '00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('a future meeting is scheduled', (select state = 'scheduled' from public.board_meetings where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.check('inviting adds the active board members',
  public.invite_governance_meeting('00000000-0000-4000-8000-000000000d01') >= 1);
select pg_temp.check('inviting again adds nobody twice',
  public.invite_governance_meeting('00000000-0000-4000-8000-000000000d01') = 0);
select pg_temp.check('cancelling needs a reason',
  pg_temp.fails($q$select public.cancel_governance_meeting('00000000-0000-4000-8000-000000000d01', ' ')$q$, '22023'));
select public.cancel_governance_meeting('00000000-0000-4000-8000-000000000d01', 'No quorum');
select pg_temp.check('cancelled with the reason kept',
  (select state = 'cancelled' and cancelled_reason = 'No quorum' from public.board_meetings where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.check('a cancelled meeting cannot be deleted',
  pg_temp.fails($q$delete from public.board_meetings where id = '00000000-0000-4000-8000-000000000d01'$q$, 'P0001'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('an ordinary member cannot read the attendance',
  (select count(*) from public.governance_meeting_attendance) = 0);

-- 8. decisions: the fuller statuses and a unique number
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
insert into public.board_resolutions (choir_id, title, status, resolution_no, created_by)
values ('00000000-0000-4000-8000-000000000b01', 'Buy a keyboard', 'under_review', 'R-1', '00000000-0000-4000-8000-0000000000a1');
update public.board_resolutions set status = 'in_progress' where resolution_no = 'R-1';
select pg_temp.check('a decision can move to in progress and is recorded',
  exists (select 1 from public.governance_audit where action = 'status' and new_value = 'in_progress'));
select pg_temp.check('a resolution number is not repeated',
  pg_temp.fails($q$insert into public.board_resolutions (choir_id, title, resolution_no) values ('00000000-0000-4000-8000-000000000b01', 'x', ' r-1 ')$q$, '23505'));

-- 9. documents
insert into public.governance_documents (id, choir_id, title, category, file_path, access, uploaded_by)
values ('00000000-0000-4000-8000-000000000a01', '00000000-0000-4000-8000-000000000b01', 'Constitution', 'constitution',
        '00000000-0000-4000-8000-000000000b01/constitution.pdf', 'members', '00000000-0000-4000-8000-0000000000a1'),
       ('00000000-0000-4000-8000-000000000a02', '00000000-0000-4000-8000-000000000b01', 'Board letter', 'appointment_letter',
        '00000000-0000-4000-8000-000000000b01/letter.pdf', 'governance', '00000000-0000-4000-8000-0000000000a1');
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('a member reads only documents marked for members',
  (select count(*) from public.governance_documents) = 1
  and (select title from public.governance_documents) = 'Constitution');
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a4');
select pg_temp.check('another choir reads none',
  (select count(*) from public.governance_documents where choir_id = '00000000-0000-4000-8000-000000000b01') = 0);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('a document cannot be deleted',
  pg_temp.fails($q$delete from public.governance_documents where id = '00000000-0000-4000-8000-000000000a01'$q$, 'P0001'));
select pg_temp.check('a document is archived instead',
  not pg_temp.fails($q$update public.governance_documents set archived_at = now() where id = '00000000-0000-4000-8000-000000000a01'$q$));

-- 10. terms that ran out are closed on the day they ended
select pg_temp.owner();
insert into public.governance_appointments (id, choir_id, body, position_id, member_id, appointed_on, term_start, term_end)
select '00000000-0000-4000-8000-000000000e09', choir_id, 'office', id, '00000000-0000-4000-8000-000000000c05',
       current_date - 800, current_date - 800, current_date - 10
from public.governance_positions where choir_id = '00000000-0000-4000-8000-000000000b01' and body = 'office' and key = 'secretary';
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('the overview counts the expired term',
  (public.governance_overview('00000000-0000-4000-8000-000000000b01') ->> 'expired')::int >= 1);
select pg_temp.check('closing expired terms closes it',
  public.complete_expired_governance_terms('00000000-0000-4000-8000-000000000b01') >= 1
  and (select status = 'term_completed' and ended_on = current_date - 10
       from public.governance_appointments where id = '00000000-0000-4000-8000-000000000e09'));

rollback;

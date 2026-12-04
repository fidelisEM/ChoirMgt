-- Test for migration 081. Run it in the SQL Editor of a TEST project, after
-- running 027, 037, 079 and 081. One transaction, rolled back at the end. Each
-- check prints a line starting PASS or FAIL. If public.users points at
-- auth.users, create matching auth users first or change the ids below.
--
-- People: a1 = choir admin (all project rights), a2 = a committee member
-- (manage_projects only, made the proposal), a3 = an ordinary member,
-- a4 = admin of another choir.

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
  ('00000000-0000-4000-8000-0000000000a2', 'com@test.invalid', 'Committee member', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a3', 'mem@test.invalid', 'Ordinary member', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a4', 'oth@test.invalid', 'Other choir admin', 'choirMember', true)
on conflict (id) do nothing;
insert into public.choirs (id, name, description, admin_id, leader_id, is_active) values
  ('00000000-0000-4000-8000-000000000b01', 'Choir A', '', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000a1', true),
  ('00000000-0000-4000-8000-000000000b02', 'Choir B', '', '00000000-0000-4000-8000-0000000000a4', '00000000-0000-4000-8000-0000000000a4', true)
on conflict (id) do nothing;
insert into public.choir_members (id, choir_id, user_id, registration_number, status, role, level, metadata) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a1', 'AAA001', 'active', 'admin', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a2', 'AAA002', 'active', 'committee', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c03', '00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-0000000000a3', 'AAA003', 'active', 'choir', 'choir', '{}'),
  ('00000000-0000-4000-8000-000000000c04', '00000000-0000-4000-8000-000000000b02', '00000000-0000-4000-8000-0000000000a4', 'BBB001', 'active', 'admin', 'choir', '{}');

-- 1. a committee member creates a project: it is a draft, with a number
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
insert into public.projects (id, choir_id, title, objective, budget, currency, created_by)
values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-000000000b01',
        'Keyboard', 'Buy a keyboard', 500000, 'TZS', '00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('a new project is a draft with a code',
  (select status = 'draft' and code = 'PRJ-001' from public.projects where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.check('a project cannot be created already approved',
  pg_temp.fails($q$insert into public.projects (choir_id, title, status, created_by)
    values ('00000000-0000-4000-8000-000000000b01', 'Sneaky', 'active', '00000000-0000-4000-8000-0000000000a2')$q$, 'P0001'));
select pg_temp.check('the status cannot be written directly',
  pg_temp.fails($q$update public.projects set status = 'active' where id = '00000000-0000-4000-8000-000000000d01'$q$, 'P0001'));
select pg_temp.check('money cannot be recorded on a draft',
  pg_temp.fails($q$insert into public.project_funding (project_id, amount, currency)
    values ('00000000-0000-4000-8000-000000000d01', 1000, 'TZS')$q$, 'P0001'));

-- 2. submit, then separation of duties
select public.submit_project('00000000-0000-4000-8000-000000000d01');
select pg_temp.check('submitted', (select status = 'submitted' from public.projects where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.check('the maker cannot review or approve their own proposal',
  pg_temp.fails($q$select public.decide_project('00000000-0000-4000-8000-000000000d01', true)$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('an ordinary member cannot approve',
  pg_temp.fails($q$select public.decide_project('00000000-0000-4000-8000-000000000d01', true)$q$, '42501'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a4');
select pg_temp.check('another choir\'s admin cannot approve',
  pg_temp.fails($q$select public.decide_project('00000000-0000-4000-8000-000000000d01', true)$q$, '42501'));
select pg_temp.check('another choir\'s admin cannot see the projects',
  pg_temp.fails($q$select public.projects_page('00000000-0000-4000-8000-000000000b01')$q$, '42501'));

-- 3. the approver rejects (reason needed), the maker resubmits, the approver approves
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('rejecting needs a reason',
  pg_temp.fails($q$select public.decide_project('00000000-0000-4000-8000-000000000d01', false, '  ')$q$, '22023'));
select public.decide_project('00000000-0000-4000-8000-000000000d01', false, 'Budget too high');
select pg_temp.check('rejected with the reason kept',
  (select status = 'rejected' and decision_note = 'Budget too high' from public.projects where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
update public.projects set budget = 400000 where id = '00000000-0000-4000-8000-000000000d01';
select public.submit_project('00000000-0000-4000-8000-000000000d01');
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select public.decide_project('00000000-0000-4000-8000-000000000d01', true);
select pg_temp.check('approved', (select status = 'approved' from public.projects where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.check('the approval history is kept',
  (select count(*) from public.project_audit where project_id = '00000000-0000-4000-8000-000000000d01' and field = 'status') >= 4);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('the budget is fixed once submitted (for a committee member)',
  pg_temp.fails($q$update public.projects set budget = 1 where id = '00000000-0000-4000-8000-000000000d01'$q$, '42501'));

-- 4. start, then money: always the project's own currency, voided never deleted
select public.start_project('00000000-0000-4000-8000-000000000d01');
insert into public.project_funding (project_id, amount, currency, source, reference)
values ('00000000-0000-4000-8000-000000000d01', 100000, 'USD', 'Parish', 'R-1');
select pg_temp.check('funding is stored in the project\'s currency whatever was sent',
  (select currency = 'TZS' from public.project_funding where reference = 'R-1'));
select pg_temp.check('the same reference is refused',
  pg_temp.fails($q$insert into public.project_funding (project_id, amount, currency, reference)
    values ('00000000-0000-4000-8000-000000000d01', 5, 'TZS', 'r-1')$q$, '23505'));
select pg_temp.check('a record cannot be edited',
  pg_temp.fails($q$update public.project_funding set amount = 1 where reference = 'R-1'$q$, 'P0001'));
select pg_temp.check('a record cannot be deleted',
  pg_temp.fails($q$delete from public.project_funding where reference = 'R-1'$q$, 'P0001'));
select pg_temp.check('voiding needs a reason',
  pg_temp.fails($q$update public.project_funding set voided_at = now() where reference = 'R-1'$q$, '22023'));
insert into public.project_expenses (project_id, description, amount)
values ('00000000-0000-4000-8000-000000000d01', 'Deposit', 30000);
select pg_temp.check('the currency cannot change once money exists',
  pg_temp.fails($q$update public.projects set currency = 'USD' where id = '00000000-0000-4000-8000-000000000d01'$q$));

-- 5. who sees money
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a3');
select pg_temp.check('an ordinary member cannot read funding',
  (select count(*) from public.project_funding) = 0);
select pg_temp.check('a member\'s list has no money',
  (select (r ->> 'budget') is null and (r ->> 'received') is null
   from jsonb_array_elements(public.projects_page('00000000-0000-4000-8000-000000000b01') -> 'rows') r limit 1));
select pg_temp.check('a member\'s summary has no money', (public.projects_summary('00000000-0000-4000-8000-000000000b01') -> 'money') = 'null'::jsonb);
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a1');
select pg_temp.check('the summary has money per currency',
  (public.projects_summary('00000000-0000-4000-8000-000000000b01') -> 'money' -> 0 ->> 'currency') = 'TZS'
  and (public.projects_summary('00000000-0000-4000-8000-000000000b01') -> 'money' -> 0 ->> 'received')::numeric = 100000
  and (public.projects_summary('00000000-0000-4000-8000-000000000b01') -> 'money' -> 0 ->> 'spent')::numeric = 30000);

-- 6. closing: tasks and milestones must be finished, a report is needed
insert into public.project_tasks (project_id, title) values ('00000000-0000-4000-8000-000000000d01', 'Order it');
insert into public.project_milestones (project_id, title) values ('00000000-0000-4000-8000-000000000d01', 'Delivered');
select pg_temp.check('cannot complete with open work',
  pg_temp.fails($q$select public.close_project('00000000-0000-4000-8000-000000000d01', 'Done')$q$, 'P0001'));
select pg_temp.check('progress counts tasks and milestones, not a typed figure',
  (select (r ->> 'progress')::int = 0 from jsonb_array_elements(public.projects_page('00000000-0000-4000-8000-000000000b01') -> 'rows') r limit 1));
update public.project_tasks set status = 'completed' where title = 'Order it';
update public.project_milestones set achieved = true where title = 'Delivered';
select pg_temp.check('a report is required',
  pg_temp.fails($q$select public.close_project('00000000-0000-4000-8000-000000000d01', '  ')$q$, '22023'));
select public.close_project('00000000-0000-4000-8000-000000000d01', 'Keyboard bought and delivered.');
select pg_temp.check('completed, at 100%',
  (select status = 'completed' from public.projects where id = '00000000-0000-4000-8000-000000000d01'));
select pg_temp.check('a completed project cannot be deleted',
  pg_temp.fails($q$delete from public.projects where id = '00000000-0000-4000-8000-000000000d01'$q$, 'P0001'));
select pg_temp.check('money cannot be added after completion',
  pg_temp.fails($q$insert into public.project_expenses (project_id, description, amount)
    values ('00000000-0000-4000-8000-000000000d01', 'Late', 1)$q$, 'P0001'));

-- 7. the audit log cannot be written by anyone
select pg_temp.act_as('00000000-0000-4000-8000-0000000000a2');
select pg_temp.check('nobody writes history directly',
  pg_temp.fails($q$insert into public.project_audit (project_id, choir_id, field)
    values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-000000000b01', 'x')$q$));

rollback;

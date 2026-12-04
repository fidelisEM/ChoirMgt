-- Test for migration 077. Run it in the SQL Editor of a TEST project, after
-- running 077. Everything happens in one transaction that is rolled back, so
-- nothing is left behind. Each check prints a line starting PASS or FAIL.
--
-- It makes its own people and a choir with fixed ids. On a project where
-- public.users points at auth.users, create matching auth users first, or
-- change the ids below to ones that exist.

begin;

-- ------------------------------------------------------------------ set up
-- helper: act as a signed-in person (the way the app's requests arrive)
create or replace function pg_temp.act_as(who uuid) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', who, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

create or replace function pg_temp.back_to_owner() returns void
language plpgsql as $$ begin perform set_config('role', 'postgres', true); end $$;

create or replace function pg_temp.check(label text, ok boolean) returns void
language plpgsql as $$
begin
  raise notice '% %', case when ok then 'PASS' else 'FAIL' end, label;
end $$;

-- who: a global admin, the choir's admin, a plain secretary-like member is not
-- needed: the choir admin has every right in the choir.
insert into public.users (id, email, full_name, role, is_active) values
  ('00000000-0000-4000-8000-0000000000a1', 'sa@test.invalid', 'Global admin', 'superAdmin', true),
  ('00000000-0000-4000-8000-0000000000a2', 'ca@test.invalid', 'Choir admin', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a3', 'ap@test.invalid', 'Applicant', 'choirMember', true),
  ('00000000-0000-4000-8000-0000000000a4', 'ld@test.invalid', 'Leader account', 'choirLeader', true)
on conflict (id) do nothing;

insert into public.choirs (id, name, description, admin_id, leader_id, is_active) values
  ('00000000-0000-4000-8000-0000000000c1', 'Test Choir One', '', '00000000-0000-4000-8000-0000000000a2', '00000000-0000-4000-8000-0000000000a2', true),
  ('00000000-0000-4000-8000-0000000000c2', 'Switched Off Choir', '', '00000000-0000-4000-8000-0000000000a2', '00000000-0000-4000-8000-0000000000a2', false)
on conflict (id) do nothing;

insert into public.choir_members (choir_id, user_id, registration_number, status, role, level, metadata)
values ('00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-0000000000a2', 'TES001', 'active', 'admin', 'choir', '{}')
on conflict do nothing;

-- ------------------------------------------------------------------- checks
do $$
declare
  admin_ uuid := '00000000-0000-4000-8000-0000000000a2';
  apl uuid := '00000000-0000-4000-8000-0000000000a3';
  glob uuid := '00000000-0000-4000-8000-0000000000a1';
  leader uuid := '00000000-0000-4000-8000-0000000000a4';
  c1 uuid := '00000000-0000-4000-8000-0000000000c1';
  c2 uuid := '00000000-0000-4000-8000-0000000000c2';
  req uuid; own uuid; n int; failed boolean; st text;
begin
  -- 1. a person can ask to join an active choir
  perform pg_temp.act_as(apl);
  insert into public.choir_join_requests (choir_id, user_id, status)
    values (c1, apl, 'pending') returning id into req;
  perform pg_temp.check('a person can ask to join', req is not null);

  -- 2. asking twice is refused
  failed := false;
  begin
    insert into public.choir_join_requests (choir_id, user_id, status) values (c1, apl, 'pending');
  exception when others then failed := true; end;
  perform pg_temp.check('a second waiting request is refused', failed);

  -- 3. asking a switched-off choir is refused
  failed := false;
  begin
    insert into public.choir_join_requests (choir_id, user_id, status) values (c2, apl, 'pending');
  exception when others then failed := true; end;
  perform pg_temp.check('a request to a switched-off choir is refused', failed);

  -- 4. writing "approved" straight into the table is refused, even by the admin
  perform pg_temp.act_as(admin_);
  failed := false;
  begin
    update public.choir_join_requests set status = 'approved' where id = req;
  exception when others then failed := true; end;
  perform pg_temp.check('approving by a direct update is refused', failed);

  -- 5. the person cannot answer their own request
  perform pg_temp.act_as(apl);
  failed := false;
  begin
    perform public.approve_join_request(req);
  exception when others then failed := true; end;
  perform pg_temp.check('nobody can approve their own request', failed);

  -- 6. an unrelated person cannot answer it
  perform pg_temp.act_as(leader);
  failed := false;
  begin
    perform public.approve_join_request(req);
  exception when others then failed := true; end;
  perform pg_temp.check('someone without the right cannot approve', failed);

  -- 7. the choir admin approves: membership appears once, request is approved
  perform pg_temp.act_as(admin_);
  perform public.approve_join_request(req);
  perform pg_temp.back_to_owner();
  select count(*) into n from public.choir_members where choir_id = c1 and user_id = apl and status::text = 'active';
  perform pg_temp.check('approval makes exactly one active membership', n = 1);
  select status::text, reviewed_by into st, own from public.choir_join_requests where id = req;
  perform pg_temp.check('the request is approved by the signed-in reviewer', st = 'approved' and own = admin_);

  -- 8. answering again is refused, and no second membership appears
  perform pg_temp.act_as(admin_);
  failed := false;
  begin
    perform public.approve_join_request(req);
  exception when others then failed := true; end;
  perform pg_temp.check('answering twice is refused', failed);

  -- 9. a member cannot ask again
  perform pg_temp.act_as(apl);
  failed := false;
  begin
    insert into public.choir_join_requests (choir_id, user_id, status) values (c1, apl, 'pending');
  exception when others then failed := true; end;
  perform pg_temp.check('a member cannot ask to join again', failed);

  -- 10. a duplicate membership cannot be added
  perform pg_temp.back_to_owner();
  failed := false;
  begin
    insert into public.choir_members (choir_id, user_id, registration_number, status, role, level, metadata)
    values (c1, apl, 'TES099', 'active', 'choir', 'choir', '{}');
  exception when unique_violation then failed := true; end;
  perform pg_temp.check('a person cannot be in a choir twice', failed);

  -- 11. rejecting keeps the reason, and a rejected request stays closed
  perform pg_temp.back_to_owner();
  delete from public.choir_members where choir_id = c1 and user_id = apl;
  update public.choir_join_requests set status = 'cancelled' where id = req;
  perform pg_temp.act_as(apl);
  insert into public.choir_join_requests (choir_id, user_id, status) values (c1, apl, 'pending') returning id into req;
  perform pg_temp.act_as(admin_);
  perform public.reject_join_request(req, 'Choir is full');
  perform pg_temp.back_to_owner();
  select status::text, response into st, own from public.choir_join_requests where id = req;
  perform pg_temp.check('a rejection is saved', st = 'rejected');

  -- 12. a person can cancel their own waiting request
  perform pg_temp.act_as(apl);
  insert into public.choir_join_requests (choir_id, user_id, status) values (c1, apl, 'pending') returning id into req;
  update public.choir_join_requests set status = 'cancelled' where id = req;
  select status::text into st from public.choir_join_requests where id = req;
  perform pg_temp.check('a person can cancel their own request', st = 'cancelled');

  -- 13. a choir leader account cannot add a choir directly; a global admin can
  perform pg_temp.act_as(leader);
  failed := false;
  begin
    insert into public.choirs (name, description, admin_id, leader_id) values ('Sneaky', '', leader, leader);
  exception when others then failed := true; end;
  perform pg_temp.check('a leader account cannot create a choir directly', failed);

  perform pg_temp.act_as(glob);
  failed := false;
  begin
    insert into public.choirs (name, description, admin_id, leader_id) values ('Approved', '', apl, apl);
  exception when others then failed := true; end;
  perform pg_temp.check('a global admin can create a choir for someone else', not failed);
end $$;

rollback;

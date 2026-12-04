-- 077: Safer joining, and choirs made only through approval.
-- Needs migrations 018, 022, 037, 039 and 041. Run it BEFORE deploying the app
-- that uses it: that app answers requests through the two functions below,
-- and this migration stops the old direct update from approving anyone.
--
-- 1. Answering a request is one step on the server. approve_join_request adds
--    the person (or makes a former member active again) and marks the request
--    approved together, or neither. Nobody can answer their own request, and
--    the reviewer is whoever is signed in, not what the app says.
-- 2. A request can no longer be approved or rejected by writing to the table
--    directly: only these functions may. A person can still cancel their own
--    waiting request.
-- 3. A request is refused for a choir that is switched off, or that the person
--    already belongs to.
-- 4. A person can belong to a choir only once. (Skipped, with a notice, if some
--    people already appear twice: clean those up first.)
-- 5. Only a global Admin can add a choir to the table. A choir leader account
--    could do so before, which skipped the approval a registration request
--    goes through.
--
-- Existing requests, members and choirs are not changed. Safe to run again.

alter table public.choir_join_requests add column if not exists response text;

-- ----------------------------------------------------- one membership each
do $$
begin
  if exists (
    select 1 from public.choir_members
    where user_id is not null
    group by choir_id, user_id having count(*) > 1
  ) then
    raise notice '077: some people are in a choir more than once; the unique index was not created. Clean those rows first.';
  else
    create unique index if not exists choir_members_one_per_person
      on public.choir_members (choir_id, user_id) where user_id is not null;
  end if;
end $$;

-- ------------------------------------------------- guard the request table
create or replace function public.guard_join_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if not exists (
      select 1 from public.choirs c
      where c.id = new.choir_id and coalesce(c.is_active, true)
    ) then
      raise exception 'This choir is not accepting requests' using errcode = 'P0001';
    end if;
    if exists (
      select 1 from public.choir_members m
      where m.choir_id = new.choir_id and m.user_id = new.user_id
        and m.status::text = 'active'
    ) then
      raise exception 'You are already a member of this choir' using errcode = 'P0001';
    end if;
    return new;
  end if;

  if new.user_id is distinct from old.user_id
     or new.choir_id is distinct from old.choir_id then
    raise exception 'A request cannot be moved to another person or choir'
      using errcode = '42501';
  end if;
  if old.status::text <> 'pending' and new.status is distinct from old.status then
    raise exception 'This request was already answered' using errcode = 'P0001';
  end if;
  if old.status::text = 'pending'
     and new.status::text in ('approved', 'rejected')
     and coalesce(current_setting('app.join_review', true), '') <> 'on' then
    raise exception 'Use approve_join_request or reject_join_request'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists choir_join_requests_guard on public.choir_join_requests;
create trigger choir_join_requests_guard
  before insert or update on public.choir_join_requests
  for each row execute function public.guard_join_request();

-- ----------------------------------------------------------- approve / reject
create or replace function public.approve_join_request(p_request uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.choir_join_requests%rowtype;
  me uuid := auth.uid();
  choir_name text;
  member_id uuid;
  letters text;
  prefix text;
  highest int;
begin
  if me is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  select * into r from public.choir_join_requests where id = p_request for update;
  if not found then
    raise exception 'Request not found' using errcode = 'P0002';
  end if;
  if r.user_id = me then
    raise exception 'You cannot answer your own request' using errcode = '42501';
  end if;
  if not (public.is_users_table_admin()
          or public.choir_can(r.choir_id, 'approve_join_requests')) then
    raise exception 'You may not answer requests for this choir' using errcode = '42501';
  end if;
  if r.status::text <> 'pending' then
    raise exception 'This request was already answered' using errcode = 'P0001';
  end if;

  perform pg_advisory_xact_lock(hashtext(r.choir_id::text));

  select id into member_id from public.choir_members
  where choir_id = r.choir_id and user_id = r.user_id
  order by (status::text = 'active') desc limit 1;

  if member_id is null then
    select name into choir_name from public.choirs where id = r.choir_id;
    letters := regexp_replace(coalesce(choir_name, ''), '[^A-Za-z]', '', 'g');
    prefix := case when length(letters) >= 3
                   then upper(left(letters, 3)) else 'CHR' end;
    select coalesce(max(
             (regexp_match(upper(btrim(registration_number)),
                           '^' || prefix || '(\d+)$'))[1]::int), 0)
      into highest
    from public.choir_members where choir_id = r.choir_id;

    -- A choir with an acronym gets its member ID from the database as usual.
    insert into public.choir_members
      (choir_id, user_id, registration_number, join_date, status, role, level, metadata)
    values
      (r.choir_id, r.user_id, prefix || lpad((highest + 1)::text, 3, '0'),
       now(), 'active', 'choir', 'choir', '{}'::jsonb)
    returning id into member_id;
  else
    update public.choir_members set status = 'active'
    where id = member_id and status::text <> 'active';
  end if;

  perform set_config('app.join_review', 'on', true);
  update public.choir_join_requests
  set status = 'approved', reviewed_by = me, reviewed_at = now()
  where id = p_request;
  return member_id;
end;
$$;

create or replace function public.reject_join_request(
  p_request uuid,
  p_response text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.choir_join_requests%rowtype;
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  select * into r from public.choir_join_requests where id = p_request for update;
  if not found then
    raise exception 'Request not found' using errcode = 'P0002';
  end if;
  if r.user_id = me then
    raise exception 'You cannot answer your own request' using errcode = '42501';
  end if;
  if not (public.is_users_table_admin()
          or public.choir_can(r.choir_id, 'approve_join_requests')) then
    raise exception 'You may not answer requests for this choir' using errcode = '42501';
  end if;
  if r.status::text <> 'pending' then
    raise exception 'This request was already answered' using errcode = 'P0001';
  end if;

  perform set_config('app.join_review', 'on', true);
  update public.choir_join_requests
  set status = 'rejected', reviewed_by = me, reviewed_at = now(),
      response = nullif(btrim(left(coalesce(p_response, ''), 300)), '')
  where id = p_request;
end;
$$;

revoke all on function public.approve_join_request(uuid) from public;
revoke all on function public.reject_join_request(uuid, text) from public;
grant execute on function public.approve_join_request(uuid) to authenticated;
grant execute on function public.reject_join_request(uuid, text) to authenticated;

-- ------------------------------------------------------- choirs are approved
-- Adding a choir to the table is for global Admins, who do it when they
-- approve a registration request (the requester is then the choir's admin).
drop policy if exists "Admins can insert choirs" on public.choirs;
create policy "Admins can insert choirs" on public.choirs
  for insert to authenticated
  with check (public.is_users_table_admin());

notify pgrst, 'reload schema';

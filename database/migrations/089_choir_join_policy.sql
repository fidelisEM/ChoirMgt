-- 089: Choir join policy that really works: who can find the choir, whether it
-- takes join requests, and whether they need approval.
-- Needs migrations 007, 018 and 077. Run it BEFORE deploying the app that uses
-- it. Every existing choir keeps behaving as now: listed, taking requests, and
-- needing approval.
--
-- 1. choirs.is_listed: when off, the choir is hidden from people who have no
--    tie to it. The members, its admin and leader, global Admins and anyone
--    who has asked to join can still see it (so nothing already connected
--    breaks). This is enforced in the choirs read policy, not just the screen.
-- 2. choirs.accepts_requests: when off, a join request is refused by the
--    database.
-- 3. choirs.auto_approve: when on (and requests are accepted), a request joins
--    the person straight away, with the same member number and notice as an
--    approval, instead of waiting for a leader.
-- Only the choir's admin or leader (or a global Admin) can change these, through
-- save_choir_join_policy.

alter table public.choirs
  add column if not exists is_listed boolean not null default true,
  add column if not exists accepts_requests boolean not null default true,
  add column if not exists auto_approve boolean not null default false;

create or replace function public.save_choir_join_policy(
  p_choir uuid, p_listed boolean, p_accepts boolean, p_auto boolean
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not (public.is_users_table_admin() or public.is_choir_leader_or_admin(p_choir)) then
    raise exception 'Only the choir admin or leader can change this' using errcode = '42501';
  end if;
  update public.choirs
  set is_listed = coalesce(p_listed, true),
      accepts_requests = coalesce(p_accepts, true),
      -- Joining without approval only makes sense while requests are accepted.
      auto_approve = coalesce(p_auto, false) and coalesce(p_accepts, true)
  where id = p_choir;
end;
$$;
revoke all on function public.save_choir_join_policy(uuid, boolean, boolean, boolean) from public, anon;
grant execute on function public.save_choir_join_policy(uuid, boolean, boolean, boolean) to authenticated;

-- Who may see a choir at all.
create or replace function public.choir_visible(p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.choirs c
    where c.id = p_choir
      and (
        c.is_listed
        or c.admin_id = auth.uid()
        or c.leader_id = auth.uid()
        or public.is_users_table_admin()
        or exists (select 1 from public.choir_members m
                   where m.choir_id = c.id and m.user_id = auth.uid())
        or exists (select 1 from public.choir_join_requests r
                   where r.choir_id = c.id and r.user_id = auth.uid())
      )
  );
$$;
revoke all on function public.choir_visible(uuid) from public;
grant execute on function public.choir_visible(uuid) to authenticated;

drop policy if exists "Authenticated users can browse choirs" on public.choirs;
create policy "Authenticated users can browse choirs" on public.choirs
  for select to authenticated
  using (public.choir_visible(id));

-- Requests are refused while a choir is not taking them (077's guard, with
-- that one extra rule).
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
    if not exists (
      select 1 from public.choirs c
      where c.id = new.choir_id and c.accepts_requests
    ) then
      raise exception 'This choir is not accepting join requests' using errcode = 'P0001';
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


-- The approval itself, without the checks about who is asking, so a choir that
-- lets people in without approval can use it.
create or replace function public.approve_join_request_as(p_request uuid, p_reviewer uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.choir_join_requests%rowtype;
  choir_name text;
  member_id uuid;
  letters text;
  prefix text;
  highest int;
begin
  select * into r from public.choir_join_requests where id = p_request for update;
  if not found then
    raise exception 'Request not found' using errcode = 'P0002';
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
  set status = 'approved', reviewed_by = p_reviewer, reviewed_at = now()
  where id = p_request;
  return member_id;
end;
$$;


create or replace function public.approve_join_request(p_request uuid)
returns uuid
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
  select * into r from public.choir_join_requests where id = p_request;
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
  return public.approve_join_request_as(p_request, me);
end;
$$;

revoke all on function public.approve_join_request_as(uuid, uuid) from public, anon, authenticated;
revoke all on function public.approve_join_request(uuid) from public;
grant execute on function public.approve_join_request(uuid) to authenticated;

-- Joining without approval.
create or replace function public.auto_approve_join_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status::text = 'pending' and exists (
    select 1 from public.choirs c
    where c.id = new.choir_id and c.auto_approve and c.accepts_requests
  ) then
    perform public.approve_join_request_as(new.id, null);
  end if;
  return null;
end;
$$;
drop trigger if exists choir_join_requests_auto_approve on public.choir_join_requests;
create trigger choir_join_requests_auto_approve
  after insert on public.choir_join_requests
  for each row execute function public.auto_approve_join_request();

notify pgrst, 'reload schema';

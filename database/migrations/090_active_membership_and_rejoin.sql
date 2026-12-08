-- 090: Fixes found reviewing 089 and the membership rules.
-- Needs migrations 025, 037, 074 and 089. Run it BEFORE deploying the app that
-- uses it. No data is changed, and it is safe to run again.
--
-- 1. Creating a choir: the 089 read policy looked the choir up again, which
--    cannot see a row that is still being inserted, so INSERT ... RETURNING was
--    refused. The row's own columns are now tested first.
-- 2. A suspended or inactive member loses the choir's permissions and member
--    access. A choir's recorded admin and leader, and global Admins, are not
--    affected.
-- 3. A former member is never let back in automatically, and an approved
--    return is as an ordinary member without the old role or position.
--    Approving a former member also failed before ("member_id is ambiguous"):
--    the function's variable had the same name as a column.

-- -------------------------------------------------------- 1. read policy
drop policy if exists "Authenticated users can browse choirs" on public.choirs;
create policy "Authenticated users can browse choirs" on public.choirs
  for select to authenticated
  using (
    is_listed
    or admin_id = auth.uid()
    or leader_id = auth.uid()
    or public.is_users_table_admin()
    or public.choir_visible(id)
  );

-- --------------------------------------------- 2. active memberships only
create or replace function public.choir_can_for(p_user uuid, p_choir uuid, p_permission text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  me uuid := p_user;
  m record;
  meta jsonb;
  pos text;
  roles text[];
  r text;
  perms text[] := '{}';
  chair text[] := array['chairperson','vice-chairperson','assistant chairperson',
                        'president','vice-president','assistant president'];
  secretary text[] := array['secretary','vice-secretary','assistant secretary',
                            'organizing secretary'];
  treasurer text[] := array['treasurer','assistant treasurer'];
  music text[] := array['music director','assistant music director','director',
                        'assistant director'];
begin
  if me is null then return false; end if;
  if exists (select 1 from public.users u where u.id = me and u.role in ('admin', 'superAdmin')) then
    return true;
  end if;
  if exists (
    select 1 from public.choirs c
    where c.id = p_choir and (c.admin_id = me or c.leader_id = me)
  ) then
    return true;
  end if;

  select cm.role, cm.metadata into m
  from public.choir_members cm
  where cm.choir_id = p_choir and cm.user_id = me
    and cm.status::text = 'active'
  limit 1;
  if not found then return false; end if;

  meta := coalesce(m.metadata::jsonb, '{}'::jsonb);
  pos := lower(trim(coalesce(meta->>'position', '')));
  roles := array[m.role];
  if jsonb_typeof(meta->'extra_roles') = 'array' then
    roles := roles || array(select jsonb_array_elements_text(meta->'extra_roles'));
  end if;

  foreach r in array roles loop
    if r = 'admin' then
      perms := perms || array['approve_join_requests','manage_members',
        'manage_payments','take_attendance','send_messages','view_reports',
        'assign_roles','manage_events','manage_rehearsals',
        'manage_committee_events','manage_projects','oversee_projects',
        'manage_governance','vote_resolutions'];
    elsif r = 'leader' then
      if pos = any (chair) or pos = any (secretary) then
        perms := perms || array['approve_join_requests','manage_members',
          'take_attendance','send_messages','view_reports','manage_events',
          'manage_projects','manage_governance'];
      elsif pos = any (treasurer) then
        perms := perms || array['manage_payments','send_messages','view_reports',
          'oversee_projects'];
      elsif pos = any (music) then
        perms := perms || array['approve_join_requests','take_attendance',
          'send_messages','manage_rehearsals'];
      end if;
    elsif r = 'patron' then
      perms := perms || array['approve_join_requests','send_messages','view_reports'];
    elsif r = 'trainer' then
      perms := perms || array['take_attendance'];
    elsif r = 'committee' then
      perms := perms || array['send_messages','view_reports',
        'manage_committee_events','manage_projects'];
    elsif r = 'board' then
      perms := perms || array['view_reports','oversee_projects',
        'manage_governance','vote_resolutions'];
    end if;
  end loop;

  return p_permission = any (perms);
end;
$$;

create or replace function public.is_choir_member(p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_users_table_admin()
    or exists (select 1 from public.choir_members m
               where m.choir_id = p_choir and m.user_id = auth.uid()
                 and m.status::text = 'active')
    or exists (select 1 from public.choirs c
               where c.id = p_choir and (c.admin_id = auth.uid() or c.leader_id = auth.uid()));
$$;

drop policy if exists "Music creators and choir admins can update music" on public.music;
create policy "Music creators and choir admins can update music"
  on public.music
  for update
  to authenticated
  using (
    (
      choir_id is not null
      and exists (
        select 1 from choir_members cm
        where cm.choir_id = music.choir_id
          and cm.user_id = auth.uid()
          and cm.status::text = 'active'
          and cm.role::text = any (array['admin', 'leader']::text[])
      )
    )
    or (created_by is not null and created_by = auth.uid())
    or (
      is_public = true
      and exists (
        select 1 from users u
        where u.id = auth.uid() and u.role = 'superAdmin'
      )
    )
  );

drop policy if exists "Music creators and choir admins can delete music" on public.music;
create policy "Music creators and choir admins can delete music"
  on public.music
  for delete
  to authenticated
  using (
    (
      choir_id is not null
      and exists (
        select 1 from choir_members cm
        where cm.choir_id = music.choir_id
          and cm.user_id = auth.uid()
          and cm.status::text = 'active'
          and cm.role::text = any (array['admin', 'leader']::text[])
      )
    )
    or (
      is_public = true
      and exists (
        select 1 from users u
        where u.id = auth.uid() and u.role = 'superAdmin'
      )
    )
  );

-- ----------------------------------------------------- 3. coming back
create or replace function public.approve_join_request_as(p_request uuid, p_reviewer uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.choir_join_requests%rowtype;
  choir_name text;
  v_member uuid;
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

  select id into v_member from public.choir_members
  where choir_id = r.choir_id and user_id = r.user_id
  order by (status::text = 'active') desc limit 1;

  if v_member is null then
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
    returning id into v_member;
  else
    -- Coming back does not bring old rights back: they rejoin as an ordinary
    -- member, and a leader gives any role again on purpose.
    update public.choir_members
    set status = 'active', role = 'choir',
        metadata = coalesce(metadata::jsonb, '{}'::jsonb) - 'position' - 'extra_roles'
    where id = v_member and status::text <> 'active';
  end if;

  perform set_config('app.join_review', 'on', true);
  update public.choir_join_requests
  set status = 'approved', reviewed_by = p_reviewer, reviewed_at = now()
  where id = p_request;
  return v_member;
end;
$$;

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
  ) and not exists (
    -- Anyone who has been a member before waits for a person to decide.
    select 1 from public.choir_members m
    where m.choir_id = new.choir_id and m.user_id = new.user_id
  ) then
    perform public.approve_join_request_as(new.id, null);
  end if;
  return null;
end;
$$;

notify pgrst, 'reload schema';

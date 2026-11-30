-- In-app notifications. They are written by the database when something
-- happens (a request arrives or is answered, an event or programme is
-- published), so they appear whichever screen made the change. Each person
-- sees and clears only their own.

-- ------------------------------------------------ permissions for any user
-- The same permission table as choir_can (kept in one place: choir_can now
-- calls this with the signed-in user). Not callable from the app, so nobody
-- can probe what another person is allowed to do.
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

revoke all on function public.choir_can_for(uuid, uuid, text) from public;

create or replace function public.choir_can(p_choir uuid, p_permission text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.choir_can_for(auth.uid(), p_choir, p_permission);
$$;

revoke all on function public.choir_can(uuid, text) from public;
grant execute on function public.choir_can(uuid, text) to authenticated;

-- -------------------------------------------------------------- the table
create table if not exists public.app_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  choir_id uuid references public.choirs(id) on delete cascade,
  -- What happened; the app words the heading from this.
  kind text not null,
  title text not null default '',
  body text not null default '',
  ref_id uuid,
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index if not exists app_notifications_user_idx
  on public.app_notifications (user_id, created_at desc);

alter table public.app_notifications enable row level security;

drop policy if exists "See own notifications" on public.app_notifications;
create policy "See own notifications" on public.app_notifications
  for select to authenticated using (user_id = auth.uid());

drop policy if exists "Mark own notifications read" on public.app_notifications;
create policy "Mark own notifications read" on public.app_notifications
  for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "Clear own notifications" on public.app_notifications;
create policy "Clear own notifications" on public.app_notifications
  for delete to authenticated using (user_id = auth.uid());

-- People can only mark a notification read, never edit what it says.
revoke update on public.app_notifications from authenticated;
grant update (read_at) on public.app_notifications to authenticated;

-- --------------------------------------------------------------- helpers
-- Everyone attached to a choir: members, its admin and its leader.
create or replace function public.choir_audience(p_choir uuid)
returns uuid[]
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(array_agg(distinct u), '{}'::uuid[])
  from (
    select user_id as u from public.choir_members where choir_id = p_choir
    union select admin_id from public.choirs where id = p_choir
    union select leader_id from public.choirs where id = p_choir
  ) t
  where u is not null;
$$;

create or replace function public.notify_users(
  p_users uuid[], p_choir uuid, p_kind text, p_title text, p_body text, p_ref uuid
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.app_notifications (user_id, choir_id, kind, title, body, ref_id)
  select distinct u, p_choir, p_kind, p_title, p_body, p_ref
  from unnest(p_users) as u
  where u is not null;
$$;

revoke all on function public.choir_audience(uuid) from public;
revoke all on function public.notify_users(uuid[], uuid, text, text, text, uuid) from public;

-- ------------------------------------------------------ member requests
create or replace function public.notify_member_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  perm text;
  who uuid[];
  label text := coalesce(nullif(new.subject, ''), new.type);
begin
  if new.choir_id is null then return new; end if;

  if tg_op = 'INSERT' then
    perm := case new.type
      when 'payment_correction' then 'manage_payments'
      when 'attendance_correction' then 'take_attendance'
      else 'manage_members' end;
    select coalesce(array_agg(u), '{}'::uuid[]) into who
    from unnest(public.choir_audience(new.choir_id)) as u
    where u <> new.user_id and public.choir_can_for(u, new.choir_id, perm);
    perform public.notify_users(who, new.choir_id, 'member_request',
      'New member request', label, new.id);
  elsif new.status is distinct from old.status
        and new.status in ('in_review', 'resolved', 'rejected') then
    perform public.notify_users(array[new.user_id], new.choir_id,
      'request_' || new.status, 'Your request was updated', label, new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists member_requests_notify on public.member_requests;
create trigger member_requests_notify
  after insert or update on public.member_requests
  for each row execute function public.notify_member_request();

-- ------------------------------------------------------- join requests
create or replace function public.notify_join_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  who uuid[];
  person text;
  choir_name text;
begin
  select name into choir_name from public.choirs where id = new.choir_id;

  if tg_op = 'INSERT' then
    select coalesce(nullif(full_name, ''), email, '') into person
    from public.users where id = new.user_id;
    select coalesce(array_agg(u), '{}'::uuid[]) into who
    from unnest(public.choir_audience(new.choir_id)) as u
    where u <> new.user_id
      and public.choir_can_for(u, new.choir_id, 'approve_join_requests');
    perform public.notify_users(who, new.choir_id, 'join_request',
      'New request to join', coalesce(person, ''), new.id);
  elsif new.status is distinct from old.status
        and new.status in ('approved', 'rejected') then
    perform public.notify_users(array[new.user_id], new.choir_id,
      'join_' || new.status, 'Your request to join was answered',
      coalesce(choir_name, ''), new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists choir_join_requests_notify on public.choir_join_requests;
create trigger choir_join_requests_notify
  after insert or update on public.choir_join_requests
  for each row execute function public.notify_join_request();

-- ---------------------------------------------------------------- events
create or replace function public.notify_event()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  who uuid[];
begin
  if tg_op = 'INSERT' and new.status = 'published' then
    -- A series is announced once, not once per date.
    if new.series_id is not null and exists (
      select 1 from public.events e
      where e.series_id = new.series_id and e.id <> new.id
        and (e.created_at < new.created_at
             or (e.created_at = new.created_at and e.id < new.id))
    ) then
      return new;
    end if;
  elsif tg_op = 'UPDATE' and new.status = 'published' and old.status = 'draft' then
    null;
  elsif tg_op = 'UPDATE' and new.status = 'cancelled' and old.status <> 'cancelled' then
    select array_remove(public.choir_audience(new.choir_id), new.created_by) into who;
    perform public.notify_users(who, new.choir_id, 'event_cancelled',
      'Event cancelled', new.title, new.id);
    return new;
  else
    return new;
  end if;

  select array_remove(public.choir_audience(new.choir_id), new.created_by) into who;
  perform public.notify_users(who, new.choir_id, 'event', 'New event',
    new.title || ' - ' || to_char(new.starts_at, 'DD Mon YYYY'), new.id);
  return new;
end;
$$;

drop trigger if exists events_notify on public.events;
create trigger events_notify
  after insert or update on public.events
  for each row execute function public.notify_event();

-- ------------------------------------------------- service programmes
create or replace function public.notify_programme()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  who uuid[];
begin
  select array_remove(public.choir_audience(new.choir_id), new.created_by) into who;
  perform public.notify_users(who, new.choir_id, 'programme',
    'New service programme',
    new.title || ' - ' || to_char(new.service_date, 'DD Mon YYYY'), new.id);
  return new;
end;
$$;

drop trigger if exists service_programmes_notify on public.service_programmes;
create trigger service_programmes_notify
  after insert on public.service_programmes
  for each row execute function public.notify_programme();

notify pgrst, 'reload schema';

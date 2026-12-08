-- What each choir role may do, decided in one place.
--
-- public.choir_can(choir, permission) is true for global admins, the choir's
-- admin (admin_id) and leader (leader_id), and for a member whose role,
-- leadership position or extra roles grant that permission. The same table is
-- in the app (lib/utils/choir_permissions.dart); change both together.
--
-- Permissions: approve_join_requests, manage_members, manage_payments,
-- take_attendance, send_messages, view_reports, assign_roles.
--
-- The policies below are added next to the existing ones. Policies are OR-ed,
-- so nothing anyone could do before is taken away.
create or replace function public.choir_can(p_choir uuid, p_permission text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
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
  if public.is_users_table_admin() then return true; end if;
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
        'assign_roles'];
    elsif r = 'leader' then
      if pos = any (chair) or pos = any (secretary) then
        perms := perms || array['approve_join_requests','manage_members',
          'take_attendance','send_messages','view_reports'];
      elsif pos = any (treasurer) then
        perms := perms || array['manage_payments','send_messages','view_reports'];
      elsif pos = any (music) then
        perms := perms || array['approve_join_requests','take_attendance',
          'send_messages'];
      end if;
    elsif r = 'patron' then
      perms := perms || array['approve_join_requests','send_messages','view_reports'];
    elsif r = 'trainer' then
      perms := perms || array['take_attendance'];
    elsif r = 'committee' then
      perms := perms || array['send_messages','view_reports'];
    elsif r = 'board' then
      perms := perms || array['view_reports'];
    end if;
  end loop;

  return p_permission = any (perms);
end;
$$;

revoke all on function public.choir_can(uuid, text) from public;
grant execute on function public.choir_can(uuid, text) to authenticated;

-- Join requests: people who may approve can see and review them.
drop policy if exists "Role holders view join requests" on public.choir_join_requests;
create policy "Role holders view join requests" on public.choir_join_requests
  for select using (public.choir_can(choir_id, 'approve_join_requests'));

drop policy if exists "Role holders review join requests" on public.choir_join_requests;
create policy "Role holders review join requests" on public.choir_join_requests
  for update using (public.choir_can(choir_id, 'approve_join_requests'));

-- Members: approving a request adds the person; managing members edits them.
drop policy if exists "Role holders add members" on public.choir_members;
create policy "Role holders add members" on public.choir_members
  for insert with check (
    public.choir_can(choir_id, 'manage_members')
    or public.choir_can(choir_id, 'approve_join_requests')
  );

drop policy if exists "Role holders update members" on public.choir_members;
create policy "Role holders update members" on public.choir_members
  for update using (public.choir_can(choir_id, 'manage_members'));

-- Payments: managed by the payments roles, readable also for reports.
drop policy if exists "Role holders view payments" on public.payments;
create policy "Role holders view payments" on public.payments
  for select using (
    public.choir_can(choir_id, 'manage_payments')
    or public.choir_can(choir_id, 'view_reports')
  );

drop policy if exists "Role holders add payments" on public.payments;
create policy "Role holders add payments" on public.payments
  for insert with check (public.choir_can(choir_id, 'manage_payments'));

drop policy if exists "Role holders update payments" on public.payments;
create policy "Role holders update payments" on public.payments
  for update using (public.choir_can(choir_id, 'manage_payments'));

drop policy if exists "Role holders delete payments" on public.payments;
create policy "Role holders delete payments" on public.payments
  for delete using (public.choir_can(choir_id, 'manage_payments'));

-- Attendance: taken by the attendance roles, readable also for reports.
drop policy if exists "Role holders view attendance sessions" on public.attendance_sessions;
create policy "Role holders view attendance sessions" on public.attendance_sessions
  for select using (
    public.choir_can(choir_id, 'take_attendance')
    or public.choir_can(choir_id, 'view_reports')
  );

drop policy if exists "Role holders add attendance sessions" on public.attendance_sessions;
create policy "Role holders add attendance sessions" on public.attendance_sessions
  for insert with check (public.choir_can(choir_id, 'take_attendance'));

drop policy if exists "Role holders update attendance sessions" on public.attendance_sessions;
create policy "Role holders update attendance sessions" on public.attendance_sessions
  for update using (public.choir_can(choir_id, 'take_attendance'));

drop policy if exists "Role holders view attendance records" on public.attendance_records;
create policy "Role holders view attendance records" on public.attendance_records
  for select using (
    exists (
      select 1 from public.attendance_sessions s
      where s.id = attendance_records.session_id
        and (public.choir_can(s.choir_id, 'take_attendance')
             or public.choir_can(s.choir_id, 'view_reports'))
    )
  );

drop policy if exists "Role holders add attendance records" on public.attendance_records;
create policy "Role holders add attendance records" on public.attendance_records
  for insert with check (
    exists (
      select 1 from public.attendance_sessions s
      where s.id = attendance_records.session_id
        and public.choir_can(s.choir_id, 'take_attendance')
    )
  );

drop policy if exists "Role holders update attendance records" on public.attendance_records;
create policy "Role holders update attendance records" on public.attendance_records
  for update using (
    exists (
      select 1 from public.attendance_sessions s
      where s.id = attendance_records.session_id
        and public.choir_can(s.choir_id, 'take_attendance')
    )
  );

notify pgrst, 'reload schema';

-- Deleting an attendance session removes the session and every record taken
-- at it, in one step. Only people who may take attendance for that choir can
-- do it. An event that pointed at the session just loses the link
-- (events.attendance_session_id is set null by its own foreign key).
create or replace function public.delete_attendance_session(p_session uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_choir uuid;
  v_removed integer;
begin
  select choir_id into v_choir
  from public.attendance_sessions
  where id = p_session;

  if v_choir is null then
    raise exception 'Attendance session not found' using errcode = 'P0002';
  end if;

  if not public.choir_can(v_choir, 'take_attendance') then
    raise exception 'Not allowed to delete attendance for this choir'
      using errcode = '42501';
  end if;

  delete from public.attendance_records where session_id = p_session;
  get diagnostics v_removed = row_count;

  delete from public.attendance_sessions where id = p_session;

  return v_removed;
end;
$$;

revoke all on function public.delete_attendance_session(uuid) from public;
grant execute on function public.delete_attendance_session(uuid) to authenticated;

notify pgrst, 'reload schema';

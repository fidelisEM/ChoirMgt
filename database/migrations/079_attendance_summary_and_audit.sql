-- 079: Attendance screen: totals counted in the database, a record of
-- corrections, and one record per member per session.
-- Needs migrations 022 and 076. Run it BEFORE deploying the app that uses it.
-- Nothing existing is changed or removed.
--
-- 1. attendance_audit: whenever a saved attendance record changes (status,
--    excused reason or note) the old and new values are written down with who
--    and when, by a trigger. Managers read it; nobody writes it directly.
-- 2. One record per member per session: a unique index is added only if one
--    does not exist yet, and skipped with a notice if duplicates are found.
-- 3. attendance_period_summary / attendance_sessions_page /
--    attendance_analytics: totals, the history list and the trends for a
--    choir over a period, counted here so they match everywhere and are not
--    cut at 1,000 rows. People who take attendance or view reports may call
--    them, for their own choir only.
--
-- The rate everywhere: (present + late) / (present + late + absent + excused).
-- Excused stays out of "attended" but is not treated as absence: it has its
-- own count. A session with no records gives no rate (null), never 0 or 100.

create table if not exists public.attendance_audit (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null,
  session_id uuid not null,
  member_id uuid not null,
  changed_by uuid,
  changed_at timestamptz not null default now(),
  old_status text,
  new_status text,
  old_reason text,
  new_reason text,
  old_note text,
  new_note text
);
create index if not exists attendance_audit_session_idx
  on public.attendance_audit (session_id, changed_at desc);
create index if not exists attendance_audit_member_idx
  on public.attendance_audit (member_id, changed_at desc);

alter table public.attendance_audit enable row level security;
drop policy if exists "Staff read attendance corrections" on public.attendance_audit;
create policy "Staff read attendance corrections" on public.attendance_audit
  for select using (
    public.choir_can(choir_id, 'take_attendance')
    or public.choir_can(choir_id, 'view_reports')
  );

create or replace function public.audit_attendance_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  cid uuid;
begin
  if new.status is not distinct from old.status
     and new.absence_reason is not distinct from old.absence_reason
     and new.notes is not distinct from old.notes then
    return new;
  end if;
  select choir_id into cid from public.attendance_sessions where id = new.session_id;
  if cid is null then
    return new;
  end if;
  insert into public.attendance_audit
    (choir_id, session_id, member_id, changed_by,
     old_status, new_status, old_reason, new_reason, old_note, new_note)
  values
    (cid, new.session_id, new.member_id, auth.uid(),
     old.status::text, new.status::text, old.absence_reason, new.absence_reason,
     old.notes, new.notes);
  return new;
end;
$$;

drop trigger if exists attendance_records_audit on public.attendance_records;
create trigger attendance_records_audit
  after update on public.attendance_records
  for each row execute function public.audit_attendance_change();

-- One record per member per session.
do $$
begin
  if not exists (
    select 1 from pg_index i
    where i.indrelid = 'public.attendance_records'::regclass
      and i.indisunique
      and (select array_agg(a.attname::text order by a.attname)
           from pg_attribute a
           where a.attrelid = i.indrelid and a.attnum = any (i.indkey))
          = array['member_id', 'session_id']
  ) then
    if exists (
      select 1 from public.attendance_records
      group by session_id, member_id having count(*) > 1
    ) then
      raise notice 'SKIPPED the one-record-per-member rule: duplicates exist. Remove them, then run this block again.';
    else
      create unique index attendance_records_one_per_member
        on public.attendance_records (session_id, member_id);
    end if;
  end if;
end $$;

-- ------------------------------------------------------------------ totals
create or replace function public.attendance_check_access(p_choir uuid)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null
     or not (public.choir_can(p_choir, 'take_attendance')
             or public.choir_can(p_choir, 'view_reports')) then
    raise exception 'Not allowed to see this choir''s attendance' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.attendance_check_access(uuid) from public, anon, authenticated;

create or replace function public.attendance_period_summary(
  p_choir uuid, p_from date, p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
  members int;
begin
  perform public.attendance_check_access(p_choir);
  select count(*) into members from public.choir_members
  where choir_id = p_choir and status::text = 'active';
  select jsonb_build_object(
    'members', members,
    'sessions', (select count(*) from public.attendance_sessions s
                 where s.choir_id = p_choir and s.date between p_from and p_to),
    'present', count(*) filter (where r.status::text = 'present'),
    'late', count(*) filter (where r.status::text = 'late'),
    'absent', count(*) filter (where r.status::text = 'absent'),
    'excused', count(*) filter (where r.status::text = 'excused')
  ) into result
  from public.attendance_records r
  join public.attendance_sessions s on s.id = r.session_id
  where s.choir_id = p_choir and s.date between p_from and p_to;
  return result;
end;
$$;

create or replace function public.attendance_sessions_page(
  p_choir uuid,
  p_from date default null,
  p_to date default null,
  p_query text default null,
  p_type text default null,
  p_limit int default 20,
  p_offset int default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  pattern text;
  total int;
  page jsonb;
begin
  perform public.attendance_check_access(p_choir);
  pattern := case when nullif(btrim(coalesce(p_query, '')), '') is null then null
    else '%' || replace(replace(replace(btrim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  p_limit := least(greatest(coalesce(p_limit, 20), 1), 100);
  p_offset := greatest(coalesce(p_offset, 0), 0);

  select count(*) into total from public.attendance_sessions s
  where s.choir_id = p_choir
    and (p_from is null or s.date >= p_from)
    and (p_to is null or s.date <= p_to)
    and (p_type is null or s.event_type::text = p_type)
    and (pattern is null or s.title ilike pattern);

  select coalesce(jsonb_agg(to_jsonb(x) order by x.date desc, x.created_at desc), '[]'::jsonb)
  into page
  from (
    select s.id, s.title, s.event_type::text as event_type, s.date, s.created_at,
           s.is_active,
           count(r.id) filter (where r.status::text = 'present') as present,
           count(r.id) filter (where r.status::text = 'late') as late,
           count(r.id) filter (where r.status::text = 'absent') as absent,
           count(r.id) filter (where r.status::text = 'excused') as excused,
           u.full_name as recorded_by
    from public.attendance_sessions s
    left join public.attendance_records r on r.session_id = s.id
    left join public.users u on u.id = s.leader_id
    where s.choir_id = p_choir
      and (p_from is null or s.date >= p_from)
      and (p_to is null or s.date <= p_to)
      and (p_type is null or s.event_type::text = p_type)
      and (pattern is null or s.title ilike pattern)
    group by s.id, u.full_name
    order by s.date desc, s.created_at desc
    limit p_limit offset p_offset
  ) x;

  return jsonb_build_object('total', total, 'rows', page);
end;
$$;

create or replace function public.attendance_analytics(
  p_choir uuid, p_from date, p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  weekly jsonb;
  by_type jsonb;
  people jsonb;
begin
  perform public.attendance_check_access(p_choir);

  select coalesce(jsonb_agg(to_jsonb(w) order by w.week), '[]'::jsonb) into weekly
  from (
    select date_trunc('week', s.date)::date as week,
           count(*) filter (where r.status::text = 'present') as present,
           count(*) filter (where r.status::text = 'late') as late,
           count(*) filter (where r.status::text = 'absent') as absent,
           count(*) filter (where r.status::text = 'excused') as excused
    from public.attendance_records r
    join public.attendance_sessions s on s.id = r.session_id
    where s.choir_id = p_choir and s.date between p_from and p_to
    group by 1
  ) w;

  select coalesce(jsonb_agg(to_jsonb(t) order by t.event_type), '[]'::jsonb) into by_type
  from (
    select s.event_type::text as event_type,
           count(distinct s.id) as sessions,
           count(*) filter (where r.status::text = 'present') as present,
           count(*) filter (where r.status::text = 'late') as late,
           count(*) filter (where r.status::text = 'absent') as absent,
           count(*) filter (where r.status::text = 'excused') as excused
    from public.attendance_records r
    join public.attendance_sessions s on s.id = r.session_id
    where s.choir_id = p_choir and s.date between p_from and p_to
    group by 1
  ) t;

  -- Per member, from the records they have in the period: a session with no
  -- record for them is not counted for or against them.
  select coalesce(jsonb_agg(to_jsonb(m) order by m.name), '[]'::jsonb) into people
  from (
    select cm.id, u.full_name as name,
           coalesce(nullif(cm.member_id, ''), cm.registration_number) as member_id,
           cm.metadata::jsonb ->> 'voice_part' as voice,
           count(*) filter (where r.status::text = 'present') as present,
           count(*) filter (where r.status::text = 'late') as late,
           count(*) filter (where r.status::text = 'absent') as absent,
           count(*) filter (where r.status::text = 'excused') as excused
    from public.attendance_records r
    join public.attendance_sessions s on s.id = r.session_id
    join public.choir_members cm on cm.id = r.member_id
    left join public.users u on u.id = cm.user_id
    where s.choir_id = p_choir and s.date between p_from and p_to
    group by cm.id, u.full_name
  ) m;

  return jsonb_build_object('weekly', weekly, 'by_type', by_type, 'members', people);
end;
$$;

revoke all on function public.attendance_period_summary(uuid, date, date) from public;
revoke all on function public.attendance_sessions_page(uuid, date, date, text, text, int, int) from public;
revoke all on function public.attendance_analytics(uuid, date, date) from public;
grant execute on function public.attendance_period_summary(uuid, date, date) to authenticated;
grant execute on function public.attendance_sessions_page(uuid, date, date, text, text, int, int) to authenticated;
grant execute on function public.attendance_analytics(uuid, date, date) to authenticated;

notify pgrst, 'reload schema';

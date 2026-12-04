-- 078: Members screen: search in the database, a record of changes, and no
-- deleting of members who have history.
-- Needs migrations 022, 039 and 052. Run it BEFORE deploying the app that uses
-- it. Nothing existing is changed or removed.
--
-- 1. members_page / members_summary: the Members screen reads a choir's
--    members a page at a time, with search, filters and sorting done here.
--    Only people who manage members (or answer join requests) may call them;
--    phone and email are returned only to those who manage members, so a
--    search by phone or email works for them alone.
-- 2. choir_member_audit: every change to a member's status, role, member ID,
--    voice part, extra roles or position is written down with who made it and
--    when, by a trigger, so no screen can forget. A reason can accompany it.
-- 3. set_members_status / set_members_voice_part: change one or many members
--    in a single step. All succeed or none do; every member must be one the
--    caller may manage; nobody changes their own status; going inactive or
--    suspended needs a reason.
-- 4. A member who has attendance or payment records cannot be deleted: mark
--    them inactive instead. (This also stops deleting a whole choir that
--    still has such members.)

-- ---------------------------------------------------------------- audit log
create table if not exists public.choir_member_audit (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null,
  member_id uuid not null,
  changed_by uuid,
  changed_at timestamptz not null default now(),
  field text not null,
  old_value text,
  new_value text,
  reason text
);
create index if not exists choir_member_audit_member_idx
  on public.choir_member_audit (member_id, changed_at desc);
create index if not exists choir_member_audit_choir_idx
  on public.choir_member_audit (choir_id, changed_at desc);

alter table public.choir_member_audit enable row level security;
drop policy if exists "Managers read member history" on public.choir_member_audit;
create policy "Managers read member history" on public.choir_member_audit
  for select using (public.choir_can(choir_id, 'manage_members'));
-- No insert, update or delete policy: only the trigger below writes.

create or replace function public.audit_member_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  why text := nullif(btrim(coalesce(current_setting('app.change_reason', true), '')), '');
  o jsonb := coalesce(old.metadata::jsonb, '{}'::jsonb);
  n jsonb := coalesce(new.metadata::jsonb, '{}'::jsonb);
begin
  if new.status::text is distinct from old.status::text then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'status', old.status::text, new.status::text, why);
  end if;
  if new.role::text is distinct from old.role::text then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'role', old.role::text, new.role::text, why);
  end if;
  if new.registration_number is distinct from old.registration_number then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'member_id', old.registration_number, new.registration_number, why);
  end if;
  if (n -> 'voice_part') is distinct from (o -> 'voice_part') then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'voice_part', o ->> 'voice_part', n ->> 'voice_part', why);
  end if;
  if (n -> 'extra_roles') is distinct from (o -> 'extra_roles') then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'extra_roles', (o -> 'extra_roles')::text, (n -> 'extra_roles')::text, why);
  end if;
  if (n -> 'position') is distinct from (o -> 'position') then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'position', o ->> 'position', n ->> 'position', why);
  end if;
  return new;
end;
$$;

drop trigger if exists choir_members_audit on public.choir_members;
create trigger choir_members_audit
  after update on public.choir_members
  for each row execute function public.audit_member_change();

-- ------------------------------------------------ no deleting a member's past
create or replace function public.protect_member_history()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.attendance_records where member_id = old.id)
     or exists (select 1 from public.payments where member_id = old.id) then
    raise exception 'This member has attendance or payment records. Mark them inactive instead of deleting.'
      using errcode = 'P0001';
  end if;
  return old;
end;
$$;

drop trigger if exists choir_members_protect_history on public.choir_members;
create trigger choir_members_protect_history
  before delete on public.choir_members
  for each row execute function public.protect_member_history();

-- ------------------------------------------------------------ the member list
-- The rows a search matches, before sorting and paging. Not callable by the
-- app: members_page and members_summary call it after checking the caller.
create or replace function public.members_filtered(
  p_choir uuid, p_pattern text, p_status text, p_voice text, p_role text,
  p_from date, p_to date, p_contact boolean
)
returns table (
  id uuid, user_id uuid, member_id text, joined timestamptz, status text,
  role text, metadata jsonb, full_name text, email text, phone text, photo text
)
language sql
stable
security definer
set search_path = public
as $$
  select cm.id, cm.user_id,
         coalesce(nullif(cm.member_id, ''), cm.registration_number),
         cm.join_date::timestamptz, cm.status::text, cm.role::text,
         coalesce(cm.metadata::jsonb, '{}'::jsonb),
         u.full_name,
         case when p_contact then u.email end,
         case when p_contact then u.phone_number end,
         u.profile_image_url
  from public.choir_members cm
  left join public.users u on u.id = cm.user_id
  where cm.choir_id = p_choir
    and (p_status is null or cm.status::text = p_status)
    and (p_voice is null
         or (p_voice = 'none' and coalesce(cm.metadata::jsonb, '{}'::jsonb) ->> 'voice_part' is null)
         or coalesce(cm.metadata::jsonb, '{}'::jsonb) ->> 'voice_part' = p_voice)
    and (p_role is null
         or cm.role::text = p_role
         or coalesce(cm.metadata::jsonb, '{}'::jsonb) -> 'extra_roles' ? p_role)
    and (p_from is null or cm.join_date::date >= p_from)
    and (p_to is null or cm.join_date::date <= p_to)
    and (p_pattern is null
         or u.full_name ilike p_pattern
         or cm.registration_number ilike p_pattern
         or cm.member_id ilike p_pattern
         or (p_contact and (u.email ilike p_pattern or u.phone_number ilike p_pattern)))
$$;
revoke all on function public.members_filtered(uuid, text, text, text, text, date, date, boolean) from public, anon, authenticated;

create or replace function public.members_page(
  p_choir uuid,
  p_query text default null,
  p_status text default null,
  p_voice text default null,
  p_role text default null,
  p_from date default null,
  p_to date default null,
  p_sort text default 'name',
  p_desc boolean default false,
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
  contact boolean;
  pattern text;
  total int;
  page jsonb;
begin
  if auth.uid() is null
     or not (public.choir_can(p_choir, 'manage_members')
             or public.choir_can(p_choir, 'approve_join_requests')) then
    raise exception 'Not allowed to see this choir''s members' using errcode = '42501';
  end if;
  contact := public.choir_can(p_choir, 'manage_members');
  pattern := case when nullif(btrim(coalesce(p_query, '')), '') is null then null
    else '%' || replace(replace(replace(btrim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  p_limit := least(greatest(coalesce(p_limit, 20), 1), 200);
  p_offset := greatest(coalesce(p_offset, 0), 0);

  select count(*) into total from public.members_filtered(
    p_choir, pattern, p_status, p_voice, p_role, p_from, p_to, contact);

  select coalesce(jsonb_agg(to_jsonb(r) order by r.ord), '[]'::jsonb) into page
  from (
    select f.*, row_number() over (
      order by
        case when p_sort = 'name' and not p_desc then lower(f.full_name) end asc nulls last,
        case when p_sort = 'name' and p_desc then lower(f.full_name) end desc nulls last,
        case when p_sort = 'member_id' and not p_desc then f.member_id end asc nulls last,
        case when p_sort = 'member_id' and p_desc then f.member_id end desc nulls last,
        case when p_sort = 'joined' and not p_desc then f.joined end asc nulls last,
        case when p_sort = 'joined' and p_desc then f.joined end desc nulls last,
        case when p_sort = 'status' and not p_desc then f.status end asc nulls last,
        case when p_sort = 'status' and p_desc then f.status end desc nulls last,
        lower(f.full_name) asc nulls last, f.id
    ) as ord
    from public.members_filtered(
      p_choir, pattern, p_status, p_voice, p_role, p_from, p_to, contact) f
    order by ord
    limit p_limit offset p_offset
  ) r;

  return jsonb_build_object('total', total, 'rows', page, 'contact', contact);
end;
$$;

-- Counts for the cards: for the whole choir, not for a search.
create or replace function public.members_summary(p_choir uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
  waiting int;
begin
  if auth.uid() is null
     or not (public.choir_can(p_choir, 'manage_members')
             or public.choir_can(p_choir, 'approve_join_requests')) then
    raise exception 'Not allowed to see this choir''s members' using errcode = '42501';
  end if;
  select count(*) into waiting from public.choir_join_requests
  where choir_id = p_choir and status::text = 'pending';
  select jsonb_build_object(
    'total', count(*),
    'active', count(*) filter (where status::text = 'active'),
    'inactive', count(*) filter (where status::text = 'inactive'),
    'suspended', count(*) filter (where status::text = 'suspended'),
    'new', count(*) filter (where status::text = 'active'
                              and join_date::timestamptz > now() - interval '30 days'),
    'pending', waiting
  ) into result
  from public.choir_members where choir_id = p_choir;
  return result;
end;
$$;

-- ------------------------------------------------------------ change members
create or replace function public.set_members_status(
  p_members uuid[],
  p_status text,
  p_reason text default null
)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
  m record;
  changed int := 0;
begin
  if me is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if p_status not in ('active', 'inactive', 'suspended') then
    raise exception 'Unknown status' using errcode = '22023';
  end if;
  if p_status in ('inactive', 'suspended')
     and nullif(btrim(coalesce(p_reason, '')), '') is null then
    raise exception 'A reason is needed' using errcode = '22023';
  end if;
  for m in
    select id, choir_id, user_id, status::text as status
    from public.choir_members where id = any (p_members) for update
  loop
    if not public.choir_can(m.choir_id, 'manage_members') then
      raise exception 'You may not manage members of this choir' using errcode = '42501';
    end if;
    if m.user_id = me then
      raise exception 'You cannot change your own status' using errcode = '42501';
    end if;
    if m.status <> p_status then
      perform set_config('app.change_reason', coalesce(btrim(left(p_reason, 300)), ''), true);
      update public.choir_members set status = p_status where id = m.id;
      changed := changed + 1;
    end if;
  end loop;
  return changed;
end;
$$;

create or replace function public.set_members_voice_part(
  p_members uuid[],
  p_voice text
)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
  m record;
  changed int := 0;
begin
  if me is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if p_voice is not null and p_voice not in ('soprano', 'alto', 'tenor', 'bass') then
    raise exception 'Unknown voice part' using errcode = '22023';
  end if;
  for m in
    select id, choir_id, coalesce(metadata::jsonb, '{}'::jsonb) as meta
    from public.choir_members where id = any (p_members) for update
  loop
    if not public.choir_can(m.choir_id, 'manage_members') then
      raise exception 'You may not manage members of this choir' using errcode = '42501';
    end if;
    update public.choir_members
    set metadata = case when p_voice is null then m.meta - 'voice_part'
                        else jsonb_set(m.meta, '{voice_part}', to_jsonb(p_voice)) end
    where id = m.id;
    changed := changed + 1;
  end loop;
  return changed;
end;
$$;

revoke all on function public.members_page(uuid, text, text, text, text, date, date, text, boolean, int, int) from public;
revoke all on function public.members_summary(uuid) from public;
revoke all on function public.set_members_status(uuid[], text, text) from public;
revoke all on function public.set_members_voice_part(uuid[], text) from public;
grant execute on function public.members_page(uuid, text, text, text, text, date, date, text, boolean, int, int) to authenticated;
grant execute on function public.members_summary(uuid) to authenticated;
grant execute on function public.set_members_status(uuid[], text, text) to authenticated;
grant execute on function public.set_members_voice_part(uuid[], text) to authenticated;

notify pgrst, 'reload schema';

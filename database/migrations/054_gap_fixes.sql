-- 054: closing the gaps.
-- Needs migrations 022, 037, 045, 046, 051 and 052.
--
--   1. update_choir_member: Edit member saves status, role, level, member
--      number and role details in ONE step, so a failure cannot leave some of
--      them changed. It enforces the same permission and the last-Admin rule.
--   2. unify_place_names: choosing one spelling for several place names is now
--      done by the database for admins only, and every change is recorded.
--   3. Daily reminders: contributions that are due within 3 days or overdue
--      remind whoever still owes, at most once a week. They are sent every
--      morning when the pg_cron extension is on; otherwise the Send reminders
--      button still works.

-- ---------------------------------------------------- 1. one-step member edit
create or replace function public.update_choir_member(
  p_member uuid,
  p_status text,
  p_role text,
  p_level text,
  p_registration_number text,
  p_metadata jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  m record;
begin
  select * into m from public.choir_members where id = p_member;
  if m.id is null then
    raise exception 'Member not found' using errcode = 'P0002';
  end if;
  if auth.uid() is null or not public.choir_can(m.choir_id, 'manage_members') then
    raise exception 'Only choir leaders can edit member profiles'
      using errcode = '42501';
  end if;

  -- One statement: every change applies, or none does. The last-Admin guard
  -- (migration 052) runs on this update.
  update public.choir_members
  set status = coalesce(nullif(p_status, ''), status),
      role = coalesce(nullif(p_role, ''), role),
      level = coalesce(nullif(p_level, ''), level),
      registration_number =
        coalesce(nullif(trim(p_registration_number), ''), registration_number),
      metadata = coalesce(p_metadata, metadata)
  where id = p_member;

  -- Appointing an Admin also makes them the choir's recorded admin.
  if p_role = 'admin' and m.user_id is not null then
    update public.choirs set admin_id = m.user_id where id = m.choir_id;
  end if;
end;
$$;

revoke all on function public.update_choir_member(uuid, text, text, text, text, jsonb) from public;
grant execute on function public.update_choir_member(uuid, text, text, text, text, jsonb) to authenticated;

-- ------------------------------------------------ 2. audited place-name merge
create table if not exists public.location_audit (
  id bigint generated always as identity primary key,
  actor uuid,
  field text not null,
  old_values text[] not null,
  new_value text not null,
  choirs_changed integer not null,
  created_at timestamptz not null default now()
);

alter table public.location_audit enable row level security;

drop policy if exists "location audit read" on public.location_audit;
create policy "location audit read" on public.location_audit
  for select using (
    exists (select 1 from public.users u
            where u.id = auth.uid() and u.role in ('admin', 'superAdmin'))
  );

revoke insert, update, delete on public.location_audit from anon, authenticated;
grant select on public.location_audit to authenticated;

create or replace function public.unify_place_names(
  p_field text,
  p_from text[],
  p_to text
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  changed integer;
begin
  if auth.uid() is null or not exists (
    select 1 from public.users u
    where u.id = auth.uid() and u.role in ('admin', 'superAdmin')
  ) then
    raise exception 'Only an admin can change place names' using errcode = '42501';
  end if;
  if p_field not in ('country', 'diocese', 'decania', 'parish') then
    raise exception 'Unknown place field' using errcode = '22023';
  end if;
  if coalesce(trim(p_to), '') = '' or coalesce(array_length(p_from, 1), 0) = 0 then
    raise exception 'Nothing to change' using errcode = '22023';
  end if;

  execute format(
    'update public.choirs set %I = $1 where %I = any($2) and %I is distinct from $1',
    p_field, p_field, p_field
  ) using trim(p_to), p_from;
  get diagnostics changed = row_count;

  insert into public.location_audit (actor, field, old_values, new_value, choirs_changed)
  values (auth.uid(), p_field, p_from, trim(p_to), changed);

  return changed;
end;
$$;

revoke all on function public.unify_place_names(text, text[], text) from public;
grant execute on function public.unify_place_names(text, text[], text) to authenticated;

-- ------------------------------------------------------- 3. daily reminders
alter table public.contributions
  add column if not exists last_reminded_at timestamptz;

-- The reminder itself, with no permission check; callers do their own.
create or replace function public.remind_contribution(p_contribution uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  con record;
  r record;
  sent integer := 0;
  heading text;
  who uuid[];
  tail text;
begin
  select * into con from public.contributions where id = p_contribution;
  if con.id is null or con.status <> 'active' then
    return 0;
  end if;

  heading := 'Reminder: ' || con.title;
  tail := case when con.due_date is null then ''
               else ' (pay by ' || to_char(con.due_date, 'DD Mon YYYY') || ')' end;

  begin
    if con.target = 'members' then
      for r in
        select cm.user_id, (b.due - b.paid) as owed
        from public.contribution_balances b
        join public.choir_members cm on cm.id = b.member_id
        where b.contribution_id = p_contribution
          and b.due > b.paid
          and cm.user_id is not null
      loop
        perform public.notify_users(
          array[r.user_id], con.choir_id, 'contribution', heading,
          'You still owe ' || con.currency || ' '
            || to_char(r.owed, 'FM999G999G999G990') || tail,
          con.id
        );
        sent := sent + 1;
      end loop;
    else
      for r in
        select b.choir_id, (b.due - b.paid) as owed
        from public.choir_contribution_balances b
        where b.contribution_id = p_contribution and b.due > b.paid
      loop
        select array_agg(u) into who
        from unnest(public.choir_audience(r.choir_id)) as u
        where public.choir_can_for(u, r.choir_id, 'manage_payments');
        perform public.notify_users(
          who, r.choir_id, 'contribution', heading,
          'Your choir still owes ' || con.currency || ' '
            || to_char(r.owed, 'FM999G999G999G990') || tail,
          con.id
        );
        sent := sent + 1;
      end loop;
    end if;
  exception when undefined_function or undefined_table then
    raise exception 'Notifications are not set up yet (migration 037)'
      using errcode = '55000';
  end;

  if sent > 0 then
    update public.contributions set last_reminded_at = now() where id = con.id;
  end if;
  return sent;
end;
$$;

revoke all on function public.remind_contribution(uuid) from public;

-- The button: checks permission, then sends.
create or replace function public.send_contribution_reminders(p_contribution uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  con record;
begin
  select * into con from public.contributions where id = p_contribution;
  if con.id is null then
    raise exception 'Contribution not found' using errcode = '23503';
  end if;
  if not public.contribution_authority(p_contribution) then
    raise exception 'Not allowed to send reminders for this contribution'
      using errcode = '42501';
  end if;
  if con.status <> 'active' then
    raise exception 'This contribution is cancelled' using errcode = '22023';
  end if;
  return public.remind_contribution(p_contribution);
end;
$$;

-- The daily job: due within 3 days or overdue, not reminded this week.
create or replace function public.send_due_contribution_reminders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  c record;
  total integer := 0;
begin
  for c in
    select id from public.contributions
    where status = 'active'
      and due_date is not null
      and due_date <= current_date + 3
      and (last_reminded_at is null or last_reminded_at < now() - interval '7 days')
  loop
    total := total + public.remind_contribution(c.id);
  end loop;
  return total;
end;
$$;

revoke all on function public.send_due_contribution_reminders() from public;

-- Every morning, when the pg_cron extension is available. If it is not, this
-- is skipped and reminders are sent with the button.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule(
      'contribution-reminders',
      '0 6 * * *',
      $cron$select public.send_due_contribution_reminders()$cron$
    );
  else
    raise notice 'pg_cron is not enabled: daily reminders are not scheduled.';
  end if;
exception when others then
  raise notice 'Could not schedule the daily reminders: %', sqlerrm;
end $$;

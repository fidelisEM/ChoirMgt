-- 088: Real choir settings: reminders, the attendance grace period and message
-- templates, kept per choir and used by the app and the daily jobs.
-- Needs migrations 025, 037, 045, 054, 084 and 087. Run it BEFORE deploying
-- the app that uses it. Until a choir saves its settings it behaves as
-- before: reminders on, 15 minutes grace, the built-in templates.
--
-- 1. choir_settings (one row per choir): whether members are reminded about
--    events and how many hours ahead; whether contribution reminders are sent
--    and how many days before the due date; the grace minutes new attendance
--    sessions start with.
-- 2. send_event_reminders() reminds the choir's members shortly before an
--    event (once per event), and send_due_contribution_reminders() now keeps
--    to each choir's choice. Both are sent through notify_users, so a member
--    who switched events or payments off in Settings is still left alone.
-- 3. message_templates: a choir's own wording for its usual messages. Without
--    a row, the built-in wording is used.
-- Only the choir's admin or leader can change these.

create or replace function public.is_choir_leader_or_admin(p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null and exists (
    select 1 from public.choirs c
    where c.id = p_choir and (c.admin_id = auth.uid() or c.leader_id = auth.uid())
  );
$$;
revoke all on function public.is_choir_leader_or_admin(uuid) from public;
grant execute on function public.is_choir_leader_or_admin(uuid) to authenticated;

create table if not exists public.choir_settings (
  choir_id uuid primary key references public.choirs(id) on delete cascade,
  grace_minutes integer not null default 15 check (grace_minutes between 5 and 60),
  remind_events boolean not null default true,
  event_reminder_hours integer not null default 24 check (event_reminder_hours between 1 and 168),
  remind_contributions boolean not null default true,
  contribution_reminder_days integer not null default 3 check (contribution_reminder_days between 0 and 30),
  updated_at timestamptz not null default now(),
  updated_by uuid
);
alter table public.choir_settings enable row level security;
drop policy if exists "Members read choir settings" on public.choir_settings;
create policy "Members read choir settings" on public.choir_settings
  for select to authenticated using (public.is_choir_member(choir_id));
revoke insert, update, delete on public.choir_settings from authenticated, anon;

create or replace function public.save_choir_settings(
  p_choir uuid,
  p_grace_minutes integer,
  p_remind_events boolean,
  p_event_hours integer,
  p_remind_contributions boolean,
  p_contribution_days integer
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_choir_leader_or_admin(p_choir) then
    raise exception 'Only the choir admin or leader can change these settings' using errcode = '42501';
  end if;
  insert into public.choir_settings
    (choir_id, grace_minutes, remind_events, event_reminder_hours,
     remind_contributions, contribution_reminder_days, updated_at, updated_by)
  values (p_choir, p_grace_minutes, p_remind_events, p_event_hours,
          p_remind_contributions, p_contribution_days, now(), auth.uid())
  on conflict (choir_id) do update set
    grace_minutes = excluded.grace_minutes,
    remind_events = excluded.remind_events,
    event_reminder_hours = excluded.event_reminder_hours,
    remind_contributions = excluded.remind_contributions,
    contribution_reminder_days = excluded.contribution_reminder_days,
    updated_at = now(), updated_by = auth.uid();
end;
$$;
revoke all on function public.save_choir_settings(uuid, integer, boolean, integer, boolean, integer) from public, anon;
grant execute on function public.save_choir_settings(uuid, integer, boolean, integer, boolean, integer) to authenticated;

-- ------------------------------------------------------ event reminders
alter table public.events add column if not exists reminded_at timestamptz;

create or replace function public.send_event_reminders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  e record;
  who uuid[];
  total integer := 0;
begin
  for e in
    select ev.id, ev.choir_id, ev.title, ev.starts_at
    from public.events ev
    left join public.choir_settings s on s.choir_id = ev.choir_id
    where ev.status = 'published'
      and ev.reminded_at is null
      and ev.starts_at > now()
      and ev.starts_at <= now() + make_interval(hours => coalesce(s.event_reminder_hours, 24))
      and coalesce(s.remind_events, true)
  loop
    select coalesce(array_agg(distinct cm.user_id), '{}'::uuid[]) into who
    from public.choir_members cm
    where cm.choir_id = e.choir_id and cm.status::text = 'active' and cm.user_id is not null;
    perform public.notify_users(who, e.choir_id, 'event', 'Coming up: ' || e.title,
      to_char(e.starts_at at time zone 'Africa/Dar_es_Salaam', 'DD Mon YYYY HH24:MI'), e.id);
    update public.events set reminded_at = now() where id = e.id;
    total := total + coalesce(cardinality(who), 0);
  end loop;
  return total;
end;
$$;
revoke all on function public.send_event_reminders() from public, anon, authenticated;

-- A changed start time must be reminded again.
create or replace function public.events_reset_reminder()
returns trigger
language plpgsql
as $$
begin
  if new.starts_at is distinct from old.starts_at then
    new.reminded_at := null;
  end if;
  return new;
end;
$$;
drop trigger if exists events_reset_reminder on public.events;
create trigger events_reset_reminder before update on public.events
  for each row execute function public.events_reset_reminder();

-- ------------------------------------- contribution reminders per choir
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
    select k.id
    from public.contributions k
    left join public.choir_settings s on s.choir_id = k.choir_id
    where k.status = 'active'
      and k.due_date is not null
      and coalesce(s.remind_contributions, true)
      and k.due_date <= current_date + coalesce(s.contribution_reminder_days, 3)
      and (k.last_reminded_at is null or k.last_reminded_at < now() - interval '7 days')
  loop
    total := total + public.remind_contribution(c.id);
  end loop;
  return total;
end;
$$;
revoke all on function public.send_due_contribution_reminders() from public;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('event-reminders', '0 * * * *', $cron$select public.send_event_reminders()$cron$);
  else
    raise notice 'pg_cron is not enabled: event reminders are not scheduled.';
  end if;
exception when others then
  raise notice 'Could not schedule the event reminders: %', sqlerrm;
end $$;

-- ------------------------------------------------------ message templates
create table if not exists public.message_templates (
  choir_id uuid not null references public.choirs(id) on delete cascade,
  key text not null check (key in ('event_reminder', 'payment_due', 'welcome', 'announcement')),
  subject text not null check (length(trim(subject)) > 0),
  body text not null check (length(trim(body)) > 0),
  updated_at timestamptz not null default now(),
  updated_by uuid,
  primary key (choir_id, key)
);
alter table public.message_templates enable row level security;
drop policy if exists "Members read message templates" on public.message_templates;
create policy "Members read message templates" on public.message_templates
  for select to authenticated using (public.is_choir_member(choir_id));
revoke insert, update, delete on public.message_templates from authenticated, anon;

create or replace function public.save_message_template(p_choir uuid, p_key text, p_subject text, p_body text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_choir_leader_or_admin(p_choir) then
    raise exception 'Only the choir admin or leader can change templates' using errcode = '42501';
  end if;
  insert into public.message_templates (choir_id, key, subject, body, updated_at, updated_by)
  values (p_choir, p_key, trim(p_subject), trim(p_body), now(), auth.uid())
  on conflict (choir_id, key) do update set
    subject = excluded.subject, body = excluded.body, updated_at = now(), updated_by = auth.uid();
end;
$$;

-- Back to the built-in wording.
create or replace function public.reset_message_template(p_choir uuid, p_key text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_choir_leader_or_admin(p_choir) then
    raise exception 'Only the choir admin or leader can change templates' using errcode = '42501';
  end if;
  delete from public.message_templates where choir_id = p_choir and key = p_key;
end;
$$;

revoke all on function public.save_message_template(uuid, text, text, text) from public, anon;
revoke all on function public.reset_message_template(uuid, text) from public, anon;
grant execute on function public.save_message_template(uuid, text, text, text) to authenticated;
grant execute on function public.reset_message_template(uuid, text) to authenticated;

notify pgrst, 'reload schema';

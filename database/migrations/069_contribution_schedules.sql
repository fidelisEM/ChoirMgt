-- 069: monthly contributions that create themselves.
-- Needs migrations 045, 046, 054 and 059.
--
-- A treasurer sets up "Monthly dues, TZS 5,000, due on the 5th" once. From the
-- first month on, the contribution for each month is created by itself, with
-- one obligation for every active member of the choir, the same way a treasurer
-- would create it by hand (so it appears in balances, reports and
-- notifications like any other).
--
--   * One contribution per schedule and month, ever: running it again, or
--     running it late, never creates a second one.
--   * A month for which a monthly contribution with the same title already
--     exists in the choir is left alone, so a treasurer who created this
--     month's by hand does not get a duplicate.
--   * If nobody ran it for a while, the months that were missed are created
--     (at most 12), each with its own due date.
--   * Ending a schedule stops future months; contributions already created are
--     never changed or removed.
--   * Only for a choir's own members; it needs a Treasurer of that choir to
--     set up. It runs when a treasurer opens the Contributions screen, and
--     every morning when pg_cron is available.

create table if not exists public.contribution_schedules (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  title text not null check (length(trim(title)) > 0),
  amount numeric(14, 2) not null check (amount > 0),
  currency text not null default 'TZS',
  due_day integer not null check (due_day between 1 and 28),
  start_month date not null,
  last_period date,
  active boolean not null default true,
  created_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now(),
  ended_at timestamptz
);

create index if not exists contribution_schedules_choir_idx
  on public.contribution_schedules (choir_id, active);

alter table public.contributions
  add column if not exists schedule_id uuid
    references public.contribution_schedules(id) on delete set null;

create unique index if not exists contributions_schedule_period_key
  on public.contributions (schedule_id, period_start) where schedule_id is not null;

alter table public.contribution_schedules enable row level security;
drop policy if exists "schedules read" on public.contribution_schedules;
create policy "schedules read" on public.contribution_schedules
  for select using (public.payment_authority(choir_id));
revoke insert, update, delete on public.contribution_schedules from anon, authenticated;
grant select on public.contribution_schedules to authenticated;

drop trigger if exists contribution_schedules_guard_delete on public.contribution_schedules;
create trigger contribution_schedules_guard_delete
  before delete on public.contribution_schedules
  for each row execute function public.guard_record_delete();

-- The title of a month's contribution: {month} and {year} are replaced; a
-- title with neither gets the month and year added, so every month is named
-- differently.
create or replace function public.schedule_title(p_template text, p_period date)
returns text
language sql
immutable
as $$
  select case
    when p_template like '%{month}%' or p_template like '%{year}%' then
      replace(replace(trim(p_template), '{month}', trim(to_char(p_period, 'FMMonth'))),
              '{year}', to_char(p_period, 'YYYY'))
    else trim(p_template) || ' ' || trim(to_char(p_period, 'FMMonth')) || ' ' || to_char(p_period, 'YYYY')
  end
$$;

-- Creates the months that are due for one schedule, up to and including the
-- month of p_today. No permission check: callers do their own.
create or replace function public.generate_schedule_periods(p_schedule uuid, p_today date)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  s record;
  period date;
  last_month date := date_trunc('month', p_today)::date;
  made integer := 0;
  guard integer := 0;
  month_title text;
  cid uuid;
  key text;
begin
  select * into s from public.contribution_schedules where id = p_schedule for update;
  if s.id is null or not s.active then return 0; end if;

  key := public.unit_key(s.choir_id, 'choir');
  period := coalesce((s.last_period + interval '1 month')::date,
                     date_trunc('month', s.start_month)::date);
  -- Never create more than the last 12 months at once.
  if period < (last_month - interval '11 months')::date then
    period := (last_month - interval '11 months')::date;
  end if;

  while period <= last_month and guard < 12 loop
    guard := guard + 1;
    month_title := public.schedule_title(s.title, period);

    if not exists (
         select 1 from public.contributions c
         where c.choir_id = s.choir_id and c.kind = 'monthly'
           and c.period_start = period and lower(trim(c.title)) = lower(month_title)
       ) then
      insert into public.contributions (
        choir_id, kind, title, description, period_start, due_date, currency,
        default_amount, created_by, scope_level, target, scope_key, schedule_id
      ) values (
        s.choir_id, 'monthly', month_title, '', period,
        period + (s.due_day - 1), s.currency, s.amount, s.created_by,
        'choir', 'members', key, s.id
      ) returning id into cid;

      insert into public.contribution_assignments (contribution_id, choir_id, member_id, amount_due)
      select cid, cm.choir_id, cm.id, s.amount
      from public.choir_members cm
      where cm.choir_id = s.choir_id and cm.status = 'active';

      perform public.write_contribution_audit(
        s.choir_id, 'schedule_run', 'contributions', cid,
        jsonb_build_object('schedule', s.id, 'period', period, 'title', month_title,
                           'amount', s.amount, 'currency', s.currency));
      made := made + 1;
    end if;

    update public.contribution_schedules set last_period = period where id = s.id;
    period := (period + interval '1 month')::date;
  end loop;
  return made;
end;
$$;

-- Sets up a schedule for a choir.
create or replace function public.save_contribution_schedule(
  p_choir uuid, p_title text, p_amount numeric, p_currency text,
  p_due_day integer, p_start date
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  sid uuid;
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed to set up contributions for this choir' using errcode = '42501';
  end if;
  if coalesce(trim(p_title), '') = '' then
    raise exception 'Give the contribution a title' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter the amount each member pays' using errcode = '22023';
  end if;
  if p_due_day is null or p_due_day < 1 or p_due_day > 28 then
    raise exception 'The due day must be from 1 to 28' using errcode = '22023';
  end if;
  if p_start is null then
    raise exception 'Choose the first month' using errcode = '22023';
  end if;

  insert into public.contribution_schedules
    (choir_id, title, amount, currency, due_day, start_month, created_by)
  values (p_choir, trim(p_title), p_amount, coalesce(nullif(p_currency, ''), 'TZS'),
          p_due_day, date_trunc('month', p_start)::date, auth.uid())
  returning id into sid;

  perform public.write_contribution_audit(p_choir, 'schedule_created', 'contribution_schedules', sid,
    jsonb_build_object('title', trim(p_title), 'amount', p_amount, 'currency', p_currency,
                       'due_day', p_due_day, 'start', p_start));
  return sid;
end;
$$;

-- Stops (or restarts) a schedule. Contributions already created stay.
create or replace function public.set_schedule_active(p_schedule uuid, p_active boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  s record;
begin
  select * into s from public.contribution_schedules where id = p_schedule;
  if s.id is null then
    raise exception 'Schedule not found' using errcode = 'P0002';
  end if;
  if not public.payment_authority(s.choir_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  update public.contribution_schedules
  set active = p_active, ended_at = case when p_active then null else now() end
  where id = p_schedule;
  perform public.write_contribution_audit(s.choir_id,
    case when p_active then 'schedule_resumed' else 'schedule_stopped' end,
    'contribution_schedules', s.id, jsonb_build_object('title', s.title));
end;
$$;

-- Runs the due months of a choir's schedules. Safe to call as often as you
-- like; returns how many contributions were created.
create or replace function public.run_contribution_schedules(p_choir uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  s record;
  made integer := 0;
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  for s in select id from public.contribution_schedules
           where choir_id = p_choir and active loop
    made := made + public.generate_schedule_periods(s.id, current_date);
  end loop;
  return made;
end;
$$;

-- The daily job, for every choir. Not callable from the app.
create or replace function public.run_all_contribution_schedules()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  s record;
  made integer := 0;
begin
  for s in select id from public.contribution_schedules where active loop
    made := made + public.generate_schedule_periods(s.id, current_date);
  end loop;
  return made;
end;
$$;

revoke all on function public.schedule_title(text, date) from public;
revoke all on function public.generate_schedule_periods(uuid, date) from public;
revoke all on function public.save_contribution_schedule(uuid, text, numeric, text, integer, date) from public;
revoke all on function public.set_schedule_active(uuid, boolean) from public;
revoke all on function public.run_contribution_schedules(uuid) from public;
revoke all on function public.run_all_contribution_schedules() from public;
grant execute on function public.save_contribution_schedule(uuid, text, numeric, text, integer, date) to authenticated;
grant execute on function public.set_schedule_active(uuid, boolean) to authenticated;
grant execute on function public.run_contribution_schedules(uuid) to authenticated;

-- Every morning, when the pg_cron extension is available. If it is not, the
-- schedules still run whenever a treasurer opens the Contributions screen.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule(
      'contribution-schedules',
      '30 5 * * *',
      $cron$select public.run_all_contribution_schedules()$cron$
    );
  else
    raise notice 'pg_cron is not enabled: schedules run when a treasurer opens the Contributions screen.';
  end if;
exception when others then
  raise notice 'Could not schedule the daily run: %', sqlerrm;
end $$;

notify pgrst, 'reload schema';

-- 062: whether the daily payment reminders really go out.
-- Needs migrations 037, 045, 046 and 054.
--
-- The reminders for contributions that are due within 3 days (or overdue) are
-- sent every morning by a scheduled job, but only if the pg_cron extension is
-- switched on in the project. These two functions let the app SHOW whether
-- that is so, instead of leaving a treasurer to guess, and let a global admin
-- switch the schedule on or off.

-- What a treasurer needs to know: is the schedule on, when did it last run,
-- and how many of the contributions they manage are due for a reminder now.
create or replace function public.reminder_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  installed boolean := false;
  scheduled boolean := false;
  last_run timestamptz;
  last_status text;
  due_now integer;
  sent_week integer;
begin
  if auth.uid() is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;

  installed := exists (select 1 from pg_extension where extname = 'pg_cron');
  if installed then
    begin
      scheduled := exists (select 1 from cron.job where jobname = 'contribution-reminders' and active);
      select d.start_time, d.status into last_run, last_status
      from cron.job_run_details d
      join cron.job j on j.jobid = d.jobid
      where j.jobname = 'contribution-reminders'
      order by d.start_time desc
      limit 1;
    exception when others then
      null;
    end;
  end if;

  select count(*) into due_now
  from public.contributions c
  where c.status = 'active' and c.due_date is not null
    and c.due_date <= current_date + 3
    and (c.last_reminded_at is null or c.last_reminded_at < now() - interval '7 days')
    and public.contribution_authority(c.id);

  select count(*) into sent_week
  from public.contributions c
  where c.last_reminded_at >= now() - interval '7 days'
    and public.contribution_authority(c.id);

  return jsonb_build_object(
    'cron_installed', installed,
    'scheduled', scheduled,
    'last_run', last_run,
    'last_status', last_status,
    'due_now', due_now,
    'reminded_this_week', sent_week
  );
end;
$$;

-- Switch the daily job on or off. Only a global admin; needs pg_cron.
create or replace function public.set_reminder_schedule(p_on boolean)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.users u
                 where u.id = auth.uid() and u.role in ('admin', 'superAdmin')) then
    raise exception 'Only an administrator can change the schedule' using errcode = '42501';
  end if;
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise exception 'The pg_cron extension is not enabled in this project. Enable it under Database > Extensions in Supabase first.'
      using errcode = '55000';
  end if;

  if p_on then
    perform cron.schedule(
      'contribution-reminders',
      '0 6 * * *',
      $cron$select public.send_due_contribution_reminders()$cron$
    );
  else
    perform cron.unschedule('contribution-reminders');
  end if;
  return public.reminder_status();
exception when others then
  if sqlstate = '55000' or sqlstate = '42501' then raise; end if;
  raise exception 'Could not change the schedule: %', sqlerrm using errcode = '55000';
end;
$$;

revoke all on function public.reminder_status() from public;
revoke all on function public.set_reminder_schedule(boolean) from public;
grant execute on function public.reminder_status() to authenticated;
grant execute on function public.set_reminder_schedule(boolean) to authenticated;

notify pgrst, 'reload schema';

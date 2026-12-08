-- Test for migration 092. Run it in the SQL Editor after running 092. It only
-- reads. The result is a table: every row should start with PASS.

with wanted(name) as (
  select unnest(array[
    'cash_account',
    'cash_account_authority',
    'cash_balance_on',
    'cash_entries',
    'choir_audience',
    'choir_can_for',
    'generate_schedule_periods',
    'next_choir_number',
    'next_receipt_no',
    'notify_users',
    'promote_event_waitlist',
    'receipt_authority',
    'receipt_payload',
    'remind_contribution',
    'run_all_contribution_schedules',
    'send_due_contribution_reminders',
    'treasury_authority',
    'write_contribution_audit'
  ])
)
select case
         when p.oid is null then 'FAIL not installed: '
         when has_function_privilege('anon', p.oid, 'execute')
           or has_function_privilege('authenticated', p.oid, 'execute')
           then 'FAIL still callable: '
         else 'PASS locked: '
       end || w.name as result
from wanted w
left join pg_proc p
  on p.proname = w.name and p.pronamespace = 'public'::regnamespace
union all
-- What the app and the access rules need stays callable.
select case when has_function_privilege('authenticated', p.oid, 'execute')
            then 'PASS still available: ' else 'FAIL no longer available: ' end
       || p.proname
from pg_proc p
where p.pronamespace = 'public'::regnamespace
  and p.proname in ('choir_can', 'is_choir_member', 'cash_book', 'get_receipt')
order by 1;

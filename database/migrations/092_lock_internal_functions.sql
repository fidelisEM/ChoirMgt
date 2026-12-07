-- 092: Internal functions can no longer be called from outside.
-- Needs migrations up to 088. Safe to run again. No data is changed.
--
-- These functions run with full rights and check nothing themselves: they are
-- meant to be called only by other database functions, triggers and scheduled
-- jobs. They were revoked from "public" alone, but Supabase also grants every
-- new function to "anon" and "authenticated" by name, so anyone with the app's
-- public key could call them (read a cash ledger, add audit entries, send
-- notifications). Those direct grants are now removed too.
--
-- A new internal function needs the same:
--   revoke all on function ... from public, anon, authenticated;

do $$
declare
  f regprocedure;
begin
  for f in
    select p.oid::regprocedure from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.proname = any (array[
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
  loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;

notify pgrst, 'reload schema';

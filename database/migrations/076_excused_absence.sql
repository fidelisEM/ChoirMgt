-- 076: Excused absence, with its reason.
-- Run this BEFORE deploying the app that uses it: the app writes
-- absence_reason with every mark, so saving fails without the column.
--
-- 'excused' is an absence with a reason. absence_reason holds a short code
-- (sick, travel...) or, for "other", the words the leader typed. Existing
-- records are not changed. Safe to run again.

alter table public.attendance_records
  add column if not exists absence_reason text;

-- Replace whichever rule limits the status to the old three values.
do $$
declare
  rule record;
begin
  for rule in
    select conname from pg_constraint
    where conrelid = 'public.attendance_records'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ~ '\mstatus\M'
  loop
    execute format(
      'alter table public.attendance_records drop constraint %I', rule.conname);
  end loop;
end $$;

alter table public.attendance_records
  add constraint attendance_records_status_check
  check (status in ('present', 'late', 'absent', 'excused'));

-- Only an excused absence has a reason.
alter table public.attendance_records
  drop constraint if exists attendance_records_reason_check;
alter table public.attendance_records
  add constraint attendance_records_reason_check
  check (absence_reason is null or status = 'excused');

notify pgrst, 'reload schema';

-- 053: let a single payment be larger than about 99 million.
-- The original column held 8 digits before the decimal point, which a large
-- amount in a small currency (for example TZS) can exceed.
--
-- The payment date, notes and "received by" columns already exist (migration
-- 013); the app now saves them.

alter table public.payments
  alter column amount type numeric(14, 2);

-- 097: A closed cash day no longer changes.
-- Needs migrations 055, 058 and 061. Safe to run again. No data is changed.
--
-- Expenses already respected closings; payments did not. Now no payment can be
-- added, reversed, voided or changed in amount, currency or date when that
-- would alter a book on or before its last closed day. This covers the choir's
-- own book and, for a choir's payment to a unit, the unit's book. Details that
-- do not move money (method, reference, notes) can still be corrected.

create or replace function public.guard_closed_cash_day()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  member_table boolean := tg_table_name = 'payments';
  versions jsonb[];
  v jsonb;
  o jsonb;
  n jsonb := to_jsonb(new);
  -- The two payment tables name the date differently.
  day_field text := case when tg_table_name = 'payments' then 'payment_date' else 'paid_on' end;
  entry_day date;
  accounts text[];
begin
  versions := array[n];
  if tg_op = 'UPDATE' then
    o := to_jsonb(old);
    -- Nothing in any book moves.
    if (o -> 'amount') is not distinct from (n -> 'amount')
       and (o -> 'currency') is not distinct from (n -> 'currency')
       and (o -> 'status') is not distinct from (n -> 'status')
       and (o -> 'choir_id') is not distinct from (n -> 'choir_id')
       and (o -> 'assignment_id') is not distinct from (n -> 'assignment_id')
       and left(o ->> day_field, 10) is not distinct from left(n ->> day_field, 10) then
      return new;
    end if;
    versions := array[o, n];
  end if;

  foreach v in array versions loop
    -- Only completed money is in a book.
    continue when v ->> 'status' is distinct from 'completed';
    if member_table then
      entry_day := (v ->> day_field)::timestamptz::date;
    else
      entry_day := (v ->> day_field)::date;
    end if;
    accounts := array['choir:' || (v ->> 'choir_id')];
    if not member_table then
      accounts := accounts || array(
        select c.scope_key
        from public.contribution_choir_assignments a
        join public.contributions c on c.id = a.contribution_id
        where a.id = (v ->> 'assignment_id')::uuid and c.scope_level <> 'choir');
    end if;
    if exists (
      select 1 from public.cash_closings k
      where k.account_key = any (accounts)
        and k.currency = v ->> 'currency'
        and k.closing_date >= entry_day
    ) then
      raise exception 'The cash book is already closed for %', entry_day
        using errcode = '22023';
    end if;
  end loop;
  return new;
end;
$$;
revoke all on function public.guard_closed_cash_day() from public, anon, authenticated;

drop trigger if exists payments_guard_closed_day on public.payments;
create trigger payments_guard_closed_day
  before insert or update on public.payments
  for each row execute function public.guard_closed_cash_day();

drop trigger if exists choir_payments_guard_closed_day on public.choir_contribution_payments;
create trigger choir_payments_guard_closed_day
  before insert or update on public.choir_contribution_payments
  for each row execute function public.guard_closed_cash_day();

notify pgrst, 'reload schema';

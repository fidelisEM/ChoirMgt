-- 060: the cash position of a wider unit (parish, decania, jimbo, taifa).
-- Needs migrations 046, 055 and 058.
--
-- A choir's cash book is a real ledger: one pot of cash, opened once, closed
-- day by day. A wider unit does not hold one pot, so it gets a consolidated
-- view instead, for one currency and a period, for the Treasurer of that
-- unit:
--   * for every choir in the unit: what it received from its members, what it
--     paid up to a wider unit, what it spent, and what that leaves in hand;
--   * the totals of those;
--   * what THIS unit itself collected from choirs (payments towards the
--     contributions it asked for), line by line with a running total.
-- Reversed payments, voided choir payments and voided expenses are left out.
-- Money a unit spends from its own funds is not recorded anywhere yet, so it
-- is not in this view.

create or replace function public.unit_cash_summary(
  p_anchor uuid, p_level text, p_currency text, p_from date, p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  ids uuid[];
  my_key text;
  result jsonb;
begin
  if p_level = 'choir' then
    raise exception 'A choir has its own cash book' using errcode = '22023';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'Choose a period' using errcode = '22023';
  end if;
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed to see this' using errcode = '42501';
  end if;

  my_key := public.unit_key(p_anchor, p_level);
  select coalesce(array_agg(c.id), '{}') into ids
  from public.choirs c
  where my_key is not null and public.unit_key(c.id, p_level) = my_key;

  with
  recv as (
    select p.choir_id, sum(p.amount) as amount
    from public.payments p
    where p.choir_id = any (ids) and p.currency = p_currency
      and p.status = 'completed' and p.payment_date::date between p_from and p_to
    group by p.choir_id
  ),
  paid_up as (
    select cp.choir_id, sum(cp.amount) as amount
    from public.choir_contribution_payments cp
    where cp.choir_id = any (ids) and cp.currency = p_currency
      and cp.status = 'completed' and cp.paid_on between p_from and p_to
    group by cp.choir_id
  ),
  spent as (
    select e.choir_id, sum(e.amount) as amount
    from public.expenses e
    where e.choir_id = any (ids) and e.currency = p_currency
      and e.status = 'recorded' and e.expense_date between p_from and p_to
    group by e.choir_id
  ),
  per_choir as (
    select c.name as choir,
           coalesce(r.amount, 0) as received,
           coalesce(u.amount, 0) as remitted,
           coalesce(s.amount, 0) as spent,
           coalesce(r.amount, 0) - coalesce(u.amount, 0) - coalesce(s.amount, 0) as held
    from public.choirs c
    left join recv r on r.choir_id = c.id
    left join paid_up u on u.choir_id = c.id
    left join spent s on s.choir_id = c.id
    where c.id = any (ids)
      and (r.amount is not null or u.amount is not null or s.amount is not null)
  ),
  collected as (
    select cp.paid_on as day, ch.name as choir, con.title,
           coalesce(cp.reference, '') as reference, cp.amount,
           sum(cp.amount) over (order by cp.paid_on, cp.id) as running
    from public.choir_contribution_payments cp
    join public.contribution_choir_assignments a on a.id = cp.assignment_id
    join public.contributions con on con.id = a.contribution_id
    join public.choirs ch on ch.id = cp.choir_id
    where cp.currency = p_currency and cp.status = 'completed'
      and cp.paid_on between p_from and p_to
      and con.scope_level = p_level and con.scope_key = my_key
  )
  select jsonb_build_object(
    'currency', p_currency,
    'from', p_from,
    'to', p_to,
    'level', p_level,
    'choirs', coalesce((
      select jsonb_agg(to_jsonb(t) order by t.received desc, t.choir) from per_choir t
    ), '[]'::jsonb),
    'totals', jsonb_build_object(
      'received', coalesce((select sum(received) from per_choir), 0),
      'remitted', coalesce((select sum(remitted) from per_choir), 0),
      'spent', coalesce((select sum(spent) from per_choir), 0),
      'held', coalesce((select sum(held) from per_choir), 0)
    ),
    'collected_total', coalesce((select sum(amount) from collected), 0),
    'collected', coalesce((
      select jsonb_agg(to_jsonb(t) order by t.day, t.choir) from collected t
    ), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

revoke all on function public.unit_cash_summary(uuid, text, text, date, date) from public;
grant execute on function public.unit_cash_summary(uuid, text, text, date, date) to authenticated;

notify pgrst, 'reload schema';

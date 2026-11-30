-- 057: the treasurer's financial report.
-- Needs migrations 045, 046, 055.
--
-- One function gathers every figure of the report from the actual payments,
-- allocations and balances, for the choir the Treasurer acts from or for the
-- wider unit they are Treasurer of (parish, decania, jimbo, taifa). It checks
-- the same permission as everything else, so a Treasurer only ever sees their
-- own unit. Amounts are never added across currencies: every list carries its
-- currency.
--
--   * Money RECEIVED in the period: completed payments only. Reversed payments
--     are reported apart and are not in the received total.
--   * Of what was received, how much was counted towards contributions and how
--     much was not (donations and other payments, overpayments and payments
--     in another currency waiting for review).
--   * What is STILL OWED on each contribution, and who owes it.
--   * Member payments and choir payments are reported separately.

create or replace function public.treasurer_report(
  p_anchor uuid,
  p_level text,
  p_from date,
  p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  ids uuid[];
  result jsonb;
begin
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'Choose a period' using errcode = '22023';
  end if;
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed to see this report' using errcode = '42501';
  end if;

  if p_level = 'choir' then
    ids := array[p_anchor];
  else
    select coalesce(array_agg(c.id), '{}') into ids
    from public.choirs c
    where public.unit_key(c.id, p_level) is not null
      and public.unit_key(c.id, p_level) = public.unit_key(p_anchor, p_level);
  end if;

  with
  pay as (
    select p.id, p.choir_id, p.amount, p.currency, p.method, p.status,
           p.payment_date, p.member_id
    from public.payments p
    where p.choir_id = any (ids)
      and p.payment_date::date between p_from and p_to
  ),
  pay_done as (select * from pay where status = 'completed'),
  pay_rev as (select * from pay where status = 'refunded'),
  alloc as (
    select pa.payment_id, sum(coalesce(pa.payment_amount, pa.amount)) as used
    from public.payment_allocations pa
    where pa.payment_id in (select id from pay_done)
    group by pa.payment_id
  ),
  cpay as (
    select p.id, p.choir_id, p.amount, p.currency, p.method, p.status, p.paid_on
    from public.choir_contribution_payments p
    where p.choir_id = any (ids) and p.paid_on between p_from and p_to
  ),
  cpay_done as (select * from cpay where status = 'completed'),
  cpay_rev as (select * from cpay where status = 'voided'),
  calloc as (
    select al.payment_id, sum(al.payment_amount) as used
    from public.choir_payment_allocations al
    where al.payment_id in (select id from cpay_done)
    group by al.payment_id
  ),
  m_contrib as (
    select b.contribution_id, b.currency, count(*) as parties,
           count(*) filter (where b.due > b.paid) as unpaid,
           sum(b.due) as due, sum(b.paid) as paid
    from public.contribution_balances b
    where b.choir_id = any (ids) and b.contribution_status = 'active'
    group by b.contribution_id, b.currency
  ),
  c_contrib as (
    select b.contribution_id, b.currency, count(*) as parties,
           count(*) filter (where b.due > b.paid) as unpaid,
           sum(b.due) as due, sum(b.paid) as paid
    from public.choir_contribution_balances b
    where b.choir_id = any (ids) and b.contribution_status = 'active'
    group by b.contribution_id, b.currency
  )
  select jsonb_build_object(
    'from', p_from,
    'to', p_to,
    'level', p_level,
    'choirs', cardinality(ids),

    'member_received', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.currency), '[]'::jsonb) from (
        select d.currency, sum(d.amount) as received, count(*) as payments,
               coalesce(sum(a.used), 0) as counted
        from pay_done d left join alloc a on a.payment_id = d.id
        group by d.currency
      ) t),
    'member_by_method', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.currency, t.amount desc), '[]'::jsonb) from (
        select d.currency, d.method, sum(d.amount) as amount, count(*) as payments
        from pay_done d group by d.currency, d.method
      ) t),
    'member_by_month', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.month, t.currency), '[]'::jsonb) from (
        select to_char(d.payment_date, 'YYYY-MM') as month, d.currency,
               sum(d.amount) as amount
        from pay_done d group by 1, 2
      ) t),
    'member_by_choir', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.currency, t.amount desc), '[]'::jsonb) from (
        select c.name as choir, d.currency, sum(d.amount) as amount, count(*) as payments
        from pay_done d join public.choirs c on c.id = d.choir_id
        group by c.name, d.currency
      ) t),
    'member_reversed', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.currency), '[]'::jsonb) from (
        select r.currency, sum(r.amount) as amount, count(*) as payments
        from pay_rev r group by r.currency
      ) t),

    'choir_received', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.currency), '[]'::jsonb) from (
        select d.currency, sum(d.amount) as received, count(*) as payments,
               coalesce(sum(a.used), 0) as counted
        from cpay_done d left join calloc a on a.payment_id = d.id
        group by d.currency
      ) t),
    'choir_by_choir', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.currency, t.amount desc), '[]'::jsonb) from (
        select c.name as choir, d.currency, sum(d.amount) as amount, count(*) as payments
        from cpay_done d join public.choirs c on c.id = d.choir_id
        group by c.name, d.currency
      ) t),
    'choir_reversed', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.currency), '[]'::jsonb) from (
        select r.currency, sum(r.amount) as amount, count(*) as payments
        from cpay_rev r group by r.currency
      ) t),

    'member_contributions', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.due_date nulls last, t.title), '[]'::jsonb) from (
        select c.title, c.kind, c.scope_level, c.due_date, m.currency,
               m.parties, m.unpaid, m.due, m.paid, m.due - m.paid as outstanding
        from m_contrib m join public.contributions c on c.id = m.contribution_id
      ) t),
    'choir_contributions', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.due_date nulls last, t.title), '[]'::jsonb) from (
        select c.title, c.kind, c.scope_level, c.due_date, m.currency,
               m.parties, m.unpaid, m.due, m.paid, m.due - m.paid as outstanding
        from c_contrib m join public.contributions c on c.id = m.contribution_id
      ) t),

    'members_owing', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.outstanding desc), '[]'::jsonb) from (
        select coalesce(nullif(u.full_name, ''), cm.registration_number) as member,
               ch.name as choir, b.currency,
               sum(b.due - b.paid) as outstanding
        from public.contribution_balances b
        join public.choir_members cm on cm.id = b.member_id
        left join public.users u on u.id = cm.user_id
        join public.choirs ch on ch.id = b.choir_id
        where b.choir_id = any (ids) and b.contribution_status = 'active'
          and b.due > b.paid
        group by 1, 2, 3
        order by sum(b.due - b.paid) desc
        limit 20
      ) t),
    'choirs_owing', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.outstanding desc), '[]'::jsonb) from (
        select b.choir_name as choir, b.currency, sum(b.due - b.paid) as outstanding
        from public.choir_contribution_balances b
        where b.choir_id = any (ids) and b.contribution_status = 'active'
          and b.due > b.paid
        group by 1, 2
        order by sum(b.due - b.paid) desc
        limit 20
      ) t),

    'review', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.currency), '[]'::jsonb) from (
        select v.currency, count(*) as payments, sum(v.unallocated) as amount
        from public.payments_needing_review v
        where v.choir_id = any (ids)
        group by v.currency
      ) t)
  ) into result;

  return result;
end;
$$;

revoke all on function public.treasurer_report(uuid, text, date, date) from public;
grant execute on function public.treasurer_report(uuid, text, date, date) to authenticated;

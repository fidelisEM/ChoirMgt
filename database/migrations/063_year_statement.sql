-- 063: the year-end statement of account.
-- Needs migrations 045, 046, 055 and 056.
--
-- For one member (or one choir, as a payer to wider units) and one calendar
-- year, one function gathers from the actual records:
--   * every contribution asked in the year (by its due date, or its period
--     start when it has none) and any other that was paid towards in the
--     year: how much was asked, how much was paid towards it in the year and
--     up to the end of the year, and what was still owed on 31 December;
--   * every payment made in the year, with its official receipt number (when
--     a valid one exists), how much of it was counted towards a contribution
--     and what was not;
--   * the payments reversed in the year, with the reason;
--   * totals for each currency.
-- Only completed payments count as paid. Amounts are never added across
-- currencies, and a stored balance is never used: everything is worked out
-- from payments and allocations. "By the end of the year" goes by the date
-- the payment was made.
--
-- Allowed for the person themselves (a member), for people who manage the
-- choir's payments, and for a Treasurer of a unit that reaches the choir.

create or replace function public.year_statement(
  p_kind text, p_subject uuid, p_year integer
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  y1 date := make_date(p_year, 1, 1);
  y2 date := make_date(p_year, 12, 31);
  cid uuid;
  who jsonb;
  ch jsonb;
  obligations jsonb;
  payments jsonb;
  reversed jsonb;
  totals jsonb;
begin
  if p_year is null or p_year < 2000 or p_year > 2200 then
    raise exception 'Choose a year' using errcode = '22023';
  end if;

  if p_kind = 'member' then
    select cm.choir_id into cid from public.choir_members cm where cm.id = p_subject;
    if cid is null then
      raise exception 'Member not found' using errcode = 'P0002';
    end if;
    if not (
      exists (select 1 from public.choir_members cm
              where cm.id = p_subject and cm.user_id = auth.uid())
      or public.payment_authority(cid)
      or public.treasury_reaches_choir(cid)
    ) then
      raise exception 'Not allowed to see this statement' using errcode = '42501';
    end if;

    select jsonb_build_object(
      'name', coalesce(nullif(u.full_name, ''), cm.registration_number, ''),
      'registration', coalesce(cm.registration_number, '')
    ) into who
    from public.choir_members cm left join public.users u on u.id = cm.user_id
    where cm.id = p_subject;

    with asg as (
      select a.id, c.title, c.kind, c.currency, c.due_date, c.status as con_status,
             a.amount_due,
             coalesce(c.due_date, c.period_start) as when_asked
      from public.contribution_assignments a
      join public.contributions c on c.id = a.contribution_id
      where a.member_id = p_subject
    ),
    al as (
      select pa.assignment_id, p.payment_date::date as paid_on, pa.amount
      from public.payment_allocations pa
      join public.payments p on p.id = pa.payment_id
      where p.status = 'completed'
        and pa.assignment_id in (select id from asg)
    ),
    lines as (
      select s.title, s.kind, s.currency, s.due_date, s.con_status, s.amount_due as asked,
             coalesce((select sum(x.amount) from al x
                       where x.assignment_id = s.id and x.paid_on between y1 and y2), 0) as paid_in_year,
             coalesce((select sum(x.amount) from al x
                       where x.assignment_id = s.id and x.paid_on <= y2), 0) as paid_to_end
      from asg s
      where s.when_asked between y1 and y2
         or exists (select 1 from al x where x.assignment_id = s.id
                    and x.paid_on between y1 and y2)
    )
    select coalesce(jsonb_agg(jsonb_build_object(
             'title', l.title, 'kind', l.kind, 'currency', l.currency,
             'due_date', l.due_date, 'status', l.con_status, 'asked', l.asked,
             'paid_in_year', l.paid_in_year, 'paid_to_end', l.paid_to_end,
             'outstanding', greatest(l.asked - l.paid_to_end, 0)
           ) order by l.due_date nulls last, l.title), '[]'::jsonb)
    into obligations from lines l;

    select coalesce(jsonb_agg(jsonb_build_object(
             'date', p.payment_date::date, 'amount', p.amount, 'currency', p.currency,
             'method', p.method, 'reference', coalesce(p.reference, ''),
             'receipt_no', (select r.receipt_no from public.payment_receipts r
                            where r.payment_id = p.id and r.status = 'valid'),
             'counted', coalesce((select sum(coalesce(pa.payment_amount, pa.amount))
                                  from public.payment_allocations pa
                                  where pa.payment_id = p.id), 0)
           ) order by p.payment_date), '[]'::jsonb)
    into payments
    from public.payments p
    where p.member_id = p_subject and p.status = 'completed'
      and p.payment_date::date between y1 and y2;

    select coalesce(jsonb_agg(jsonb_build_object(
             'date', p.payment_date::date, 'amount', p.amount, 'currency', p.currency,
             'reference', coalesce(p.reference, ''),
             'reason', coalesce(p.reversal_reason, '')
           ) order by p.payment_date), '[]'::jsonb)
    into reversed
    from public.payments p
    where p.member_id = p_subject and p.status = 'refunded'
      and p.payment_date::date between y1 and y2;

  elsif p_kind = 'choir' then
    cid := p_subject;
    if not (public.payment_authority(cid) or public.treasury_reaches_choir(cid)) then
      raise exception 'Not allowed to see this statement' using errcode = '42501';
    end if;
    select jsonb_build_object('name', c.name, 'registration', '') into who
    from public.choirs c where c.id = cid;
    if who is null then
      raise exception 'Choir not found' using errcode = 'P0002';
    end if;

    with asg as (
      select a.id, c.title, c.kind, c.currency, c.due_date, c.status as con_status,
             a.amount_due,
             coalesce(c.due_date, c.period_start) as when_asked
      from public.contribution_choir_assignments a
      join public.contributions c on c.id = a.contribution_id
      where a.choir_id = cid
    ),
    al as (
      select x.assignment_id, cp.paid_on, x.amount
      from public.choir_payment_allocations x
      join public.choir_contribution_payments cp on cp.id = x.payment_id
      where cp.status = 'completed'
        and x.assignment_id in (select id from asg)
    ),
    lines as (
      select s.title, s.kind, s.currency, s.due_date, s.con_status, s.amount_due as asked,
             coalesce((select sum(x.amount) from al x
                       where x.assignment_id = s.id and x.paid_on between y1 and y2), 0) as paid_in_year,
             coalesce((select sum(x.amount) from al x
                       where x.assignment_id = s.id and x.paid_on <= y2), 0) as paid_to_end
      from asg s
      where s.when_asked between y1 and y2
         or exists (select 1 from al x where x.assignment_id = s.id
                    and x.paid_on between y1 and y2)
    )
    select coalesce(jsonb_agg(jsonb_build_object(
             'title', l.title, 'kind', l.kind, 'currency', l.currency,
             'due_date', l.due_date, 'status', l.con_status, 'asked', l.asked,
             'paid_in_year', l.paid_in_year, 'paid_to_end', l.paid_to_end,
             'outstanding', greatest(l.asked - l.paid_to_end, 0)
           ) order by l.due_date nulls last, l.title), '[]'::jsonb)
    into obligations from lines l;

    select coalesce(jsonb_agg(jsonb_build_object(
             'date', cp.paid_on, 'amount', cp.amount, 'currency', cp.currency,
             'method', cp.method, 'reference', coalesce(cp.reference, ''),
             'receipt_no', (select r.receipt_no from public.payment_receipts r
                            where r.choir_payment_id = cp.id and r.status = 'valid'),
             'counted', coalesce((select sum(x.payment_amount)
                                  from public.choir_payment_allocations x
                                  where x.payment_id = cp.id), 0)
           ) order by cp.paid_on), '[]'::jsonb)
    into payments
    from public.choir_contribution_payments cp
    where cp.choir_id = cid and cp.status = 'completed'
      and cp.paid_on between y1 and y2;

    select coalesce(jsonb_agg(jsonb_build_object(
             'date', cp.paid_on, 'amount', cp.amount, 'currency', cp.currency,
             'reference', coalesce(cp.reference, ''), 'reason', ''
           ) order by cp.paid_on), '[]'::jsonb)
    into reversed
    from public.choir_contribution_payments cp
    where cp.choir_id = cid and cp.status = 'voided'
      and cp.paid_on between y1 and y2;
  else
    raise exception 'Unknown kind' using errcode = '22023';
  end if;

  select jsonb_build_object('name', c.name, 'parish', c.parish,
                            'diocese', c.diocese, 'country', c.country)
  into ch from public.choirs c where c.id = cid;

  -- Totals for each currency, from the lists above.
  select coalesce(jsonb_agg(t order by t ->> 'currency'), '[]'::jsonb) into totals
  from (
    select jsonb_build_object(
      'currency', cur,
      'asked', coalesce((select sum((o ->> 'asked')::numeric)
                         from jsonb_array_elements(obligations) o
                         where o ->> 'currency' = cur), 0),
      'paid_in_year', coalesce((select sum((o ->> 'paid_in_year')::numeric)
                                from jsonb_array_elements(obligations) o
                                where o ->> 'currency' = cur), 0),
      'outstanding', coalesce((select sum((o ->> 'outstanding')::numeric)
                               from jsonb_array_elements(obligations) o
                               where o ->> 'currency' = cur
                                 and o ->> 'status' = 'active'), 0),
      'received', coalesce((select sum((x ->> 'amount')::numeric)
                            from jsonb_array_elements(payments) x
                            where x ->> 'currency' = cur), 0),
      'counted', coalesce((select sum((x ->> 'counted')::numeric)
                           from jsonb_array_elements(payments) x
                           where x ->> 'currency' = cur), 0),
      'reversed', coalesce((select sum((x ->> 'amount')::numeric)
                            from jsonb_array_elements(reversed) x
                            where x ->> 'currency' = cur), 0)
    ) as t
    from (
      select o ->> 'currency' as cur from jsonb_array_elements(obligations) o
      union select x ->> 'currency' from jsonb_array_elements(payments) x
      union select x ->> 'currency' from jsonb_array_elements(reversed) x
    ) cs
  ) s;

  return jsonb_build_object(
    'year', p_year,
    'kind', p_kind,
    'generated_at', now(),
    'subject', who,
    'choir', ch,
    'obligations', obligations,
    'payments', payments,
    'reversed', reversed,
    'totals', totals
  );
end;
$$;

revoke all on function public.year_statement(text, uuid, integer) from public;
grant execute on function public.year_statement(text, uuid, integer) to authenticated;

notify pgrst, 'reload schema';

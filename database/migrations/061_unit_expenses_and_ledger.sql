-- 061: expenses and a real cash book for a wider unit (parish, decania,
-- jimbo, taifa).
-- Needs migrations 046, 058 and 060.
--
-- A choir's cash book (058) is a ledger of one pot. A wider unit now gets the
-- same, as its OWN account:
--   * MONEY IN: what the unit collected from choirs (payments of choirs
--     towards the contributions that unit asked for);
--   * MONEY OUT: expenses the unit's Treasurer records for the unit;
--   * its own opening balance and its own closed days.
-- The unit's account is named by the unit's key (for example
-- 'parish:Tanzania|Arusha|Burka'), so every Treasurer of that unit works on
-- the same book whichever choir they sit in. A choir's account is
-- 'choir:<id>'.
--
-- Only Treasurers of the unit (or global admins) can see or change the unit's
-- book; the database checks this in every function. Nothing is deleted:
-- expenses are voided with a reason, and a closed day cannot change.

-- ------------------------------------------------------ accounts on tables
alter table public.expenses
  add column if not exists unit_level text not null default 'choir'
    check (unit_level in ('choir', 'parish', 'decania', 'diocese', 'national')),
  add column if not exists unit_key text;

update public.expenses set unit_key = 'choir:' || choir_id::text where unit_key is null;

create index if not exists expenses_unit_idx on public.expenses (unit_key, expense_date);

alter table public.cash_openings add column if not exists account_key text;
update public.cash_openings set account_key = 'choir:' || choir_id::text
where account_key is null;
alter table public.cash_openings alter column account_key set not null;
alter table public.cash_openings drop constraint if exists cash_openings_pkey;
alter table public.cash_openings add primary key (account_key, currency);

alter table public.cash_closings add column if not exists account_key text;
update public.cash_closings set account_key = 'choir:' || choir_id::text
where account_key is null;
alter table public.cash_closings alter column account_key set not null;

do $$
declare
  c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.cash_closings'::regclass and contype = 'u'
  loop
    execute format('alter table public.cash_closings drop constraint %I', c.conname);
  end loop;
end $$;

create unique index if not exists cash_closings_account_day
  on public.cash_closings (account_key, currency, closing_date);

-- --------------------------------------------------------------- helpers
-- The account a book belongs to: a choir's own, or the unit's.
create or replace function public.cash_account(p_anchor uuid, p_level text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select public.unit_key(p_anchor, coalesce(nullif(p_level, ''), 'choir'))
$$;

create or replace function public.cash_account_authority(p_anchor uuid, p_level text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case
    when coalesce(nullif(p_level, ''), 'choir') = 'choir'
      then public.payment_authority(p_anchor)
    else public.treasury_authority(auth.uid(), p_anchor, p_level)
  end
$$;

revoke all on function public.cash_account(uuid, text) from public;
revoke all on function public.cash_account_authority(uuid, text) from public;

-- Unit expenses are read through list_expenses, so the table itself only
-- shows a choir's own.
drop policy if exists "expenses read" on public.expenses;
create policy "expenses read" on public.expenses
  for select using (unit_level = 'choir' and public.payment_authority(choir_id));

-- ----------------------------------------------------------- the ledger
drop function if exists public.cash_entries(uuid, text);
drop function if exists public.cash_balance_on(uuid, text, date);
drop function if exists public.cash_book(uuid, text, date, date);

create or replace function public.cash_entries(p_account text, p_currency text)
returns table (
  entry_date date,
  kind text,
  title text,
  reference text,
  money_in numeric,
  money_out numeric,
  ref_id uuid,
  sort_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  lvl text := split_part(p_account, ':', 1);
  since date;
  cid uuid;
begin
  select coalesce(
    (select o.as_of from public.cash_openings o
      where o.account_key = p_account and o.currency = p_currency),
    date '0001-01-01') into since;

  if lvl = 'choir' then
    cid := substr(p_account, 7)::uuid;
    return query
    select p.payment_date::date, 'receipt'::text,
           coalesce(nullif(u.full_name, ''), cm.registration_number, '')::text,
           p.reference::text, p.amount, 0::numeric, p.id, p.payment_date
    from public.payments p
    left join public.choir_members cm on cm.id = p.member_id
    left join public.users u on u.id = cm.user_id
    where p.choir_id = cid and p.currency = p_currency
      and p.status = 'completed' and p.payment_date::date >= since

    union all
    select cp.paid_on, 'remittance'::text,
           coalesce(c.title, '')::text, cp.reference::text, 0::numeric,
           cp.amount, cp.id, cp.paid_on::timestamptz
    from public.choir_contribution_payments cp
    left join public.contribution_choir_assignments a on a.id = cp.assignment_id
    left join public.contributions c on c.id = a.contribution_id
    where cp.choir_id = cid and cp.currency = p_currency
      and cp.status = 'completed' and cp.paid_on >= since

    union all
    select e.expense_date, 'expense'::text,
           trim(both ' -' from coalesce(nullif(e.payee, ''), '')
                || case when e.description <> '' then ' - ' || e.description else '' end)::text,
           e.reference::text, 0::numeric, e.amount, e.id, e.expense_date::timestamptz
    from public.expenses e
    where e.unit_key = p_account and e.currency = p_currency
      and e.status = 'recorded' and e.expense_date >= since;
  else
    return query
    select cp.paid_on, 'collected'::text,
           (ch.name || ' - ' || con.title)::text, cp.reference::text,
           cp.amount, 0::numeric, cp.id, cp.paid_on::timestamptz
    from public.choir_contribution_payments cp
    join public.contribution_choir_assignments a on a.id = cp.assignment_id
    join public.contributions con on con.id = a.contribution_id
    join public.choirs ch on ch.id = cp.choir_id
    where con.scope_level = lvl and con.scope_key = p_account
      and cp.currency = p_currency and cp.status = 'completed'
      and cp.paid_on >= since

    union all
    select e.expense_date, 'expense'::text,
           trim(both ' -' from coalesce(nullif(e.payee, ''), '')
                || case when e.description <> '' then ' - ' || e.description else '' end)::text,
           e.reference::text, 0::numeric, e.amount, e.id, e.expense_date::timestamptz
    from public.expenses e
    where e.unit_key = p_account and e.currency = p_currency
      and e.status = 'recorded' and e.expense_date >= since;
  end if;
end;
$$;

revoke all on function public.cash_entries(text, text) from public;

create or replace function public.cash_balance_on(p_account text, p_currency text, p_date date)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select o.amount from public.cash_openings o
                    where o.account_key = p_account and o.currency = p_currency), 0)
       + coalesce((select sum(e.money_in - e.money_out)
                     from public.cash_entries(p_account, p_currency) e
                    where e.entry_date <= p_date), 0);
$$;

revoke all on function public.cash_balance_on(text, text, date) from public;

create or replace function public.cash_book(
  p_choir uuid, p_currency text, p_from date, p_to date,
  p_level text default 'choir'
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  acct text;
  brought numeric;
  opening record;
  result jsonb;
begin
  if not public.cash_account_authority(p_choir, p_level) then
    raise exception 'Not allowed to see this cash book' using errcode = '42501';
  end if;
  acct := public.cash_account(p_choir, p_level);
  if acct is null then
    raise exception 'The place details of this choir are incomplete' using errcode = '22023';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'Choose a period' using errcode = '22023';
  end if;

  select * into opening from public.cash_openings
  where account_key = acct and currency = p_currency;

  brought := public.cash_balance_on(acct, p_currency, p_from - 1);

  with lines as (
    select e.*,
           brought + sum(e.money_in - e.money_out) over (
             order by e.entry_date, e.sort_at, e.ref_id
           ) as balance
    from public.cash_entries(acct, p_currency) e
    where e.entry_date between p_from and p_to
  )
  select jsonb_build_object(
    'currency', p_currency,
    'from', p_from,
    'to', p_to,
    'brought_forward', brought,
    'total_in', coalesce((select sum(money_in) from lines), 0),
    'total_out', coalesce((select sum(money_out) from lines), 0),
    'closing_balance', brought
      + coalesce((select sum(money_in - money_out) from lines), 0),
    'opening', case when opening.account_key is null then null
                    else jsonb_build_object('amount', opening.amount, 'as_of', opening.as_of) end,
    'entries', coalesce((
      select jsonb_agg(jsonb_build_object(
        'date', l.entry_date, 'kind', l.kind, 'title', l.title,
        'reference', l.reference, 'in', l.money_in, 'out', l.money_out,
        'balance', l.balance, 'id', l.ref_id
      ) order by l.entry_date, l.sort_at, l.ref_id) from lines l), '[]'::jsonb),
    'closings', coalesce((
      select jsonb_agg(jsonb_build_object(
        'date', c.closing_date, 'book_balance', c.book_balance,
        'counted', c.counted, 'difference', c.counted - c.book_balance,
        'note', c.note
      ) order by c.closing_date)
      from public.cash_closings c
      where c.account_key = acct and c.currency = p_currency
        and c.closing_date between p_from and p_to), '[]'::jsonb),
    'last_closed', (
      select max(c.closing_date) from public.cash_closings c
      where c.account_key = acct and c.currency = p_currency)
  ) into result;
  return result;
end;
$$;

revoke all on function public.cash_book(uuid, text, date, date, text) from public;
grant execute on function public.cash_book(uuid, text, date, date, text) to authenticated;

-- ----------------------------------------------------------- the actions
drop function if exists public.record_expense(uuid, date, numeric, text, text, text, text, text, text, text, uuid);
drop function if exists public.set_cash_opening(uuid, text, date, numeric);
drop function if exists public.close_cash_day(uuid, text, date, numeric, text);

create or replace function public.record_expense(
  p_choir uuid, p_date date, p_amount numeric, p_currency text,
  p_category text, p_payee text, p_description text, p_method text,
  p_reference text, p_attachment text, p_request_id uuid default null,
  p_level text default 'choir'
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  existing uuid;
  new_id uuid;
  cur text := coalesce(nullif(trim(p_currency), ''), 'TZS');
  lvl text := coalesce(nullif(p_level, ''), 'choir');
  acct text;
begin
  if not public.cash_account_authority(p_choir, lvl) then
    raise exception 'Not allowed to record expenses here' using errcode = '42501';
  end if;
  acct := public.cash_account(p_choir, lvl);
  if acct is null then
    raise exception 'The place details of this choir are incomplete' using errcode = '22023';
  end if;
  if p_request_id is not null then
    select id into existing from public.expenses where request_id = p_request_id;
    if existing is not null then return existing; end if;
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount' using errcode = '22023';
  end if;
  if p_date is null or p_date > current_date then
    raise exception 'The date cannot be in the future' using errcode = '22023';
  end if;
  if exists (select 1 from public.cash_closings c
             where c.account_key = acct and c.currency = cur
               and c.closing_date >= p_date) then
    raise exception 'That day is already closed: an expense cannot be added to it'
      using errcode = '22023';
  end if;
  if exists (select 1 from public.cash_openings o
             where o.account_key = acct and o.currency = cur and p_date < o.as_of) then
    raise exception 'That date is before the opening balance' using errcode = '22023';
  end if;

  insert into public.expenses (
    choir_id, expense_date, amount, currency, category, payee, description,
    method, reference, attachment_path, recorded_by, request_id,
    unit_level, unit_key
  ) values (
    p_choir, p_date, p_amount, cur, p_category, coalesce(trim(p_payee), ''),
    coalesce(trim(p_description), ''), coalesce(nullif(p_method, ''), 'cash'),
    nullif(trim(p_reference), ''), nullif(trim(p_attachment), ''), auth.uid(),
    p_request_id, lvl, acct
  ) returning id into new_id;
  return new_id;
end;
$$;

create or replace function public.void_expense(p_expense uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  e record;
begin
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Give a reason' using errcode = '22023';
  end if;
  select * into e from public.expenses where id = p_expense for update;
  if e.id is null then
    raise exception 'Expense not found' using errcode = 'P0002';
  end if;
  if not public.cash_account_authority(e.choir_id, e.unit_level) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if e.status = 'void' then
    raise exception 'This expense is already void' using errcode = '22023';
  end if;
  if exists (select 1 from public.cash_closings c
             where c.account_key = e.unit_key and c.currency = e.currency
               and c.closing_date >= e.expense_date) then
    raise exception 'That day is already closed: the expense cannot be voided'
      using errcode = '22023';
  end if;
  update public.expenses
  set status = 'void', voided_at = now(), voided_by = auth.uid(),
      void_reason = trim(p_reason)
  where id = p_expense;
  perform public.write_contribution_audit(
    e.choir_id, 'void', 'expenses', e.id,
    jsonb_build_object('reason', trim(p_reason), 'amount', e.amount,
                       'currency', e.currency, 'account', e.unit_key)
  );
end;
$$;

create or replace function public.set_cash_opening(
  p_choir uuid, p_currency text, p_as_of date, p_amount numeric,
  p_level text default 'choir'
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  acct text;
begin
  if not public.cash_account_authority(p_choir, p_level) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  acct := public.cash_account(p_choir, p_level);
  if acct is null then
    raise exception 'The place details of this choir are incomplete' using errcode = '22023';
  end if;
  if p_amount is null or p_amount < 0 or p_as_of is null then
    raise exception 'Enter the amount in hand and the date' using errcode = '22023';
  end if;
  if exists (select 1 from public.cash_closings c
             where c.account_key = acct and c.currency = p_currency) then
    raise exception 'The opening balance cannot change once a day has been closed'
      using errcode = '22023';
  end if;
  insert into public.cash_openings (choir_id, currency, as_of, amount, set_by, account_key)
  values (p_choir, p_currency, p_as_of, p_amount, auth.uid(), acct)
  on conflict (account_key, currency)
    do update set as_of = excluded.as_of, amount = excluded.amount,
                  set_by = excluded.set_by, set_at = now();
end;
$$;

create or replace function public.close_cash_day(
  p_choir uuid, p_currency text, p_date date, p_counted numeric, p_note text,
  p_level text default 'choir'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  acct text;
  book numeric;
  last_closed date;
begin
  if not public.cash_account_authority(p_choir, p_level) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  acct := public.cash_account(p_choir, p_level);
  if acct is null then
    raise exception 'The place details of this choir are incomplete' using errcode = '22023';
  end if;
  if p_date is null or p_date > current_date then
    raise exception 'Only a day that has ended can be closed' using errcode = '22023';
  end if;
  if p_counted is null or p_counted < 0 then
    raise exception 'Enter the cash counted' using errcode = '22023';
  end if;
  select max(closing_date) into last_closed from public.cash_closings
  where account_key = acct and currency = p_currency;
  if last_closed is not null and p_date <= last_closed then
    raise exception 'This day is already closed' using errcode = '22023';
  end if;

  book := public.cash_balance_on(acct, p_currency, p_date);
  insert into public.cash_closings
    (choir_id, currency, closing_date, book_balance, counted, note, closed_by, account_key)
  values (p_choir, p_currency, p_date, book, p_counted,
          nullif(trim(p_note), ''), auth.uid(), acct);
  return jsonb_build_object('book_balance', book, 'counted', p_counted,
                            'difference', p_counted - book);
end;
$$;

-- The expenses of a book in a period, for a choir or for a unit.
create or replace function public.list_expenses(
  p_anchor uuid, p_level text, p_from date, p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  acct text;
begin
  if not public.cash_account_authority(p_anchor, p_level) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  acct := public.cash_account(p_anchor, p_level);
  return coalesce((
    select jsonb_agg(to_jsonb(e) order by e.expense_date desc, e.created_at desc)
    from public.expenses e
    where e.unit_key = acct and e.expense_date between p_from and p_to
  ), '[]'::jsonb);
end;
$$;

-- --------------------------------------------- reports count what is theirs
create or replace function public.treasurer_expenses(
  p_anchor uuid, p_level text, p_from date, p_to date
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
begin
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  my_key := public.unit_key(p_anchor, p_level);
  if p_level = 'choir' then
    ids := array[p_anchor];
  else
    select coalesce(array_agg(c.id), '{}') into ids
    from public.choirs c
    where my_key is not null and public.unit_key(c.id, p_level) = my_key;
  end if;
  return jsonb_build_object(
    'by_currency', coalesce((
      select jsonb_agg(to_jsonb(t) order by t.currency) from (
        select e.currency, sum(e.amount) as amount, count(*) as expenses
        from public.expenses e
        where e.status = 'recorded' and e.expense_date between p_from and p_to
          and ((e.choir_id = any (ids) and e.unit_level = 'choir')
               or (p_level <> 'choir' and e.unit_key = my_key))
        group by e.currency) t), '[]'::jsonb),
    'by_category', coalesce((
      select jsonb_agg(to_jsonb(t) order by t.currency, t.amount desc) from (
        select e.currency, e.category, sum(e.amount) as amount, count(*) as expenses
        from public.expenses e
        where e.status = 'recorded' and e.expense_date between p_from and p_to
          and ((e.choir_id = any (ids) and e.unit_level = 'choir')
               or (p_level <> 'choir' and e.unit_key = my_key))
        group by e.currency, e.category) t), '[]'::jsonb)
  );
end;
$$;

-- The wider unit's summary now keeps the choirs' own spending apart from the
-- unit's, and shows the unit's own book balance.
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
      and e.unit_level = 'choir'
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
    ), '[]'::jsonb),
    'unit_spent', coalesce((
      select sum(e.amount) from public.expenses e
      where e.unit_key = my_key and e.currency = p_currency
        and e.status = 'recorded' and e.expense_date between p_from and p_to), 0),
    'unit_balance', case when my_key is null then null
      else public.cash_balance_on(my_key, p_currency, p_to) end
  ) into result;
  return result;
end;
$$;

-- --------------------------------------------- receipt files of a unit
-- Treasurers of a wider unit can store receipt files for the unit's expenses
-- under their own choir's folder, as well as people who manage that choir's
-- payments.
do $$
begin
  drop policy if exists "expense receipts add" on storage.objects;
  create policy "expense receipts add" on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'expense-receipts'
      and (public.payment_authority(((storage.foldername(name))[1])::uuid)
           or public.treasury_reaches_choir(((storage.foldername(name))[1])::uuid))
    );

  drop policy if exists "expense receipts read" on storage.objects;
  create policy "expense receipts read" on storage.objects
    for select to authenticated
    using (
      bucket_id = 'expense-receipts'
      and (public.payment_authority(((storage.foldername(name))[1])::uuid)
           or public.treasury_reaches_choir(((storage.foldername(name))[1])::uuid))
    );
exception when others then
  raise notice 'Could not update the receipt file storage rules: %', sqlerrm;
end $$;

-- --------------------------------------------------------------- grants
revoke all on function public.record_expense(uuid, date, numeric, text, text, text, text, text, text, text, uuid, text) from public;
revoke all on function public.set_cash_opening(uuid, text, date, numeric, text) from public;
revoke all on function public.close_cash_day(uuid, text, date, numeric, text, text) from public;
revoke all on function public.list_expenses(uuid, text, date, date) from public;
revoke all on function public.void_expense(uuid, text) from public;
grant execute on function public.record_expense(uuid, date, numeric, text, text, text, text, text, text, text, uuid, text) to authenticated;
grant execute on function public.set_cash_opening(uuid, text, date, numeric, text) to authenticated;
grant execute on function public.close_cash_day(uuid, text, date, numeric, text, text) to authenticated;
grant execute on function public.list_expenses(uuid, text, date, date) to authenticated;
grant execute on function public.void_expense(uuid, text) to authenticated;
grant execute on function public.treasurer_expenses(uuid, text, date, date) to authenticated;
grant execute on function public.unit_cash_summary(uuid, text, text, date, date) to authenticated;

notify pgrst, 'reload schema';

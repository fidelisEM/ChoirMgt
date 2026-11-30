-- 058: expenses, the cash book and daily closing.
-- Needs migrations 045, 052 and 055.
--
-- A choir's treasury so far only recorded money coming in. This adds money
-- going out, and a cash book that puts both in one ledger with a running
-- balance.
--
--   * An EXPENSE belongs to a choir. It is recorded once; a wrong one is
--     voided with a reason (never deleted) and re-entered. A receipt photo or
--     PDF can be attached. The same form cannot record it twice.
--   * The CASH BOOK of a choir, for one currency, lists in date order:
--       receipts      completed payments received from its members;
--       remittances   what the choir paid to a wider unit (a choir payment);
--       expenses      money it spent.
--     Reversed payments, voided choir payments and voided expenses are not in
--     it. Each line has the running balance.
--   * An OPENING BALANCE says how much was in hand when the choir started
--     using the system; the book counts from that day.
--   * CLOSING a day records the balance the book shows, the cash actually
--     counted, and the difference. A closed day cannot be changed: no expense
--     can be added or voided on or before it.
--   * Everything needs permission to manage payments and is in the audit trail.

create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  expense_date date not null default current_date,
  amount numeric(14, 2) not null check (amount > 0),
  currency text not null default 'TZS',
  category text not null check (category in (
    'rent', 'uniforms', 'transport', 'music', 'events', 'welfare',
    'supplies', 'printing', 'other')),
  payee text not null default '',
  description text not null default '',
  method text not null default 'cash'
    check (method in ('cash', 'bankTransfer', 'mobilePayment', 'other')),
  reference text,
  attachment_path text,
  status text not null default 'recorded' check (status in ('recorded', 'void')),
  recorded_by uuid references public.users(id) on delete set null,
  request_id uuid,
  created_at timestamptz not null default now(),
  voided_at timestamptz,
  voided_by uuid references public.users(id) on delete set null,
  void_reason text
);

create unique index if not exists expenses_request_key
  on public.expenses (request_id) where request_id is not null;
create index if not exists expenses_choir_date_idx
  on public.expenses (choir_id, expense_date);

create table if not exists public.cash_openings (
  choir_id uuid not null references public.choirs(id) on delete cascade,
  currency text not null,
  as_of date not null,
  amount numeric(14, 2) not null check (amount >= 0),
  set_by uuid references public.users(id) on delete set null,
  set_at timestamptz not null default now(),
  primary key (choir_id, currency)
);

create table if not exists public.cash_closings (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  currency text not null,
  closing_date date not null,
  book_balance numeric(14, 2) not null,
  counted numeric(14, 2) not null check (counted >= 0),
  note text,
  closed_by uuid references public.users(id) on delete set null,
  closed_at timestamptz not null default now(),
  unique (choir_id, currency, closing_date)
);

alter table public.expenses enable row level security;
alter table public.cash_openings enable row level security;
alter table public.cash_closings enable row level security;

drop policy if exists "expenses read" on public.expenses;
create policy "expenses read" on public.expenses
  for select using (public.payment_authority(choir_id));
drop policy if exists "openings read" on public.cash_openings;
create policy "openings read" on public.cash_openings
  for select using (public.payment_authority(choir_id));
drop policy if exists "closings read" on public.cash_closings;
create policy "closings read" on public.cash_closings
  for select using (public.payment_authority(choir_id));

revoke insert, update, delete on public.expenses from anon, authenticated;
revoke insert, update, delete on public.cash_openings from anon, authenticated;
revoke insert, update, delete on public.cash_closings from anon, authenticated;
grant select on public.expenses to authenticated;
grant select on public.cash_openings to authenticated;
grant select on public.cash_closings to authenticated;

drop trigger if exists expenses_audit on public.expenses;
create trigger expenses_audit
  after insert or update or delete on public.expenses
  for each row execute function public.audit_contribution_change();
drop trigger if exists cash_closings_audit on public.cash_closings;
create trigger cash_closings_audit
  after insert or update or delete on public.cash_closings
  for each row execute function public.audit_contribution_change();
drop trigger if exists cash_openings_audit on public.cash_openings;
create trigger cash_openings_audit
  after insert or update or delete on public.cash_openings
  for each row execute function public.audit_contribution_change();

-- ----------------------------------------------------------- the ledger
-- Every line of a choir's cash book in one currency, before any running
-- balance. Lines before the opening balance's date are left out.
create or replace function public.cash_entries(p_choir uuid, p_currency text)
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
language sql
stable
security definer
set search_path = public
as $$
  with since as (
    select coalesce(
      (select o.as_of from public.cash_openings o
        where o.choir_id = p_choir and o.currency = p_currency),
      date '0001-01-01') as d
  )
  select p.payment_date::date, 'receipt'::text,
         coalesce(nullif(u.full_name, ''), cm.registration_number, '')::text,
         p.reference::text, p.amount, 0::numeric, p.id, p.payment_date
  from public.payments p
  left join public.choir_members cm on cm.id = p.member_id
  left join public.users u on u.id = cm.user_id
  where p.choir_id = p_choir and p.currency = p_currency
    and p.status = 'completed'
    and p.payment_date::date >= (select d from since)

  union all
  select cp.paid_on, 'remittance'::text,
         coalesce(c.title, '')::text, cp.reference::text, 0::numeric, cp.amount, cp.id,
         cp.paid_on::timestamptz
  from public.choir_contribution_payments cp
  left join public.contribution_choir_assignments a on a.id = cp.assignment_id
  left join public.contributions c on c.id = a.contribution_id
  where cp.choir_id = p_choir and cp.currency = p_currency
    and cp.status = 'completed'
    and cp.paid_on >= (select d from since)

  union all
  select e.expense_date, 'expense'::text,
         trim(both ' -' from coalesce(nullif(e.payee, ''), '')
              || case when e.description <> '' then ' - ' || e.description else '' end)::text,
         e.reference::text, 0::numeric, e.amount, e.id, e.expense_date::timestamptz
  from public.expenses e
  where e.choir_id = p_choir and e.currency = p_currency
    and e.status = 'recorded'
    and e.expense_date >= (select d from since);
$$;

revoke all on function public.cash_entries(uuid, text) from public;

-- The balance at the end of a day: the opening amount plus everything in,
-- minus everything out, up to and including that day.
create or replace function public.cash_balance_on(p_choir uuid, p_currency text, p_date date)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select o.amount from public.cash_openings o
                    where o.choir_id = p_choir and o.currency = p_currency), 0)
       + coalesce((select sum(e.money_in - e.money_out)
                     from public.cash_entries(p_choir, p_currency) e
                    where e.entry_date <= p_date), 0);
$$;

revoke all on function public.cash_balance_on(uuid, text, date) from public;

-- The cash book for a period: the balance brought forward, each line with its
-- running balance, the totals, the closing balance, the opening balance in
-- use and the days closed in the period.
create or replace function public.cash_book(
  p_choir uuid, p_currency text, p_from date, p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  brought numeric;
  opening record;
  result jsonb;
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed to see this cash book' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'Choose a period' using errcode = '22023';
  end if;

  select * into opening from public.cash_openings
  where choir_id = p_choir and currency = p_currency;

  brought := public.cash_balance_on(p_choir, p_currency, p_from - 1);

  with lines as (
    select e.*,
           brought + sum(e.money_in - e.money_out) over (
             order by e.entry_date, e.sort_at, e.ref_id
           ) as balance
    from public.cash_entries(p_choir, p_currency) e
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
    'opening', case when opening.choir_id is null then null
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
      where c.choir_id = p_choir and c.currency = p_currency
        and c.closing_date between p_from and p_to), '[]'::jsonb),
    'last_closed', (
      select max(c.closing_date) from public.cash_closings c
      where c.choir_id = p_choir and c.currency = p_currency)
  ) into result;
  return result;
end;
$$;

revoke all on function public.cash_book(uuid, text, date, date) from public;
grant execute on function public.cash_book(uuid, text, date, date) to authenticated;

-- ----------------------------------------------------------- the actions
create or replace function public.record_expense(
  p_choir uuid, p_date date, p_amount numeric, p_currency text,
  p_category text, p_payee text, p_description text, p_method text,
  p_reference text, p_attachment text, p_request_id uuid default null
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
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed to record expenses for this choir' using errcode = '42501';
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
             where c.choir_id = p_choir and c.currency = cur
               and c.closing_date >= p_date) then
    raise exception 'That day is already closed: an expense cannot be added to it'
      using errcode = '22023';
  end if;
  if exists (select 1 from public.cash_openings o
             where o.choir_id = p_choir and o.currency = cur and p_date < o.as_of) then
    raise exception 'That date is before the opening balance' using errcode = '22023';
  end if;

  insert into public.expenses (
    choir_id, expense_date, amount, currency, category, payee, description,
    method, reference, attachment_path, recorded_by, request_id
  ) values (
    p_choir, p_date, p_amount, cur, p_category, coalesce(trim(p_payee), ''),
    coalesce(trim(p_description), ''), coalesce(nullif(p_method, ''), 'cash'),
    nullif(trim(p_reference), ''), nullif(trim(p_attachment), ''), auth.uid(),
    p_request_id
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
  if not public.payment_authority(e.choir_id) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if e.status = 'void' then
    raise exception 'This expense is already void' using errcode = '22023';
  end if;
  if exists (select 1 from public.cash_closings c
             where c.choir_id = e.choir_id and c.currency = e.currency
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
                       'currency', e.currency)
  );
end;
$$;

create or replace function public.set_cash_opening(
  p_choir uuid, p_currency text, p_as_of date, p_amount numeric
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if p_amount is null or p_amount < 0 or p_as_of is null then
    raise exception 'Enter the amount in hand and the date' using errcode = '22023';
  end if;
  if exists (select 1 from public.cash_closings c
             where c.choir_id = p_choir and c.currency = p_currency) then
    raise exception 'The opening balance cannot change once a day has been closed'
      using errcode = '22023';
  end if;
  insert into public.cash_openings (choir_id, currency, as_of, amount, set_by)
  values (p_choir, p_currency, p_as_of, p_amount, auth.uid())
  on conflict (choir_id, currency)
    do update set as_of = excluded.as_of, amount = excluded.amount,
                  set_by = excluded.set_by, set_at = now();
end;
$$;

-- Closes a day: records what the book says, what was counted, and the
-- difference. After that nothing on or before that day can change.
create or replace function public.close_cash_day(
  p_choir uuid, p_currency text, p_date date, p_counted numeric, p_note text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  book numeric;
  last_closed date;
begin
  if not public.payment_authority(p_choir) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if p_date is null or p_date > current_date then
    raise exception 'Only a day that has ended can be closed' using errcode = '22023';
  end if;
  if p_counted is null or p_counted < 0 then
    raise exception 'Enter the cash counted' using errcode = '22023';
  end if;
  select max(closing_date) into last_closed from public.cash_closings
  where choir_id = p_choir and currency = p_currency;
  if last_closed is not null and p_date <= last_closed then
    raise exception 'This day is already closed' using errcode = '22023';
  end if;

  book := public.cash_balance_on(p_choir, p_currency, p_date);
  insert into public.cash_closings
    (choir_id, currency, closing_date, book_balance, counted, note, closed_by)
  values (p_choir, p_currency, p_date, book, p_counted,
          nullif(trim(p_note), ''), auth.uid());
  return jsonb_build_object('book_balance', book, 'counted', p_counted,
                            'difference', p_counted - book);
end;
$$;

-- Money out, for the treasurer's report: by currency and by category, for a
-- choir or a whole unit the person is Treasurer of.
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
begin
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if p_level = 'choir' then
    ids := array[p_anchor];
  else
    select coalesce(array_agg(c.id), '{}') into ids
    from public.choirs c
    where public.unit_key(c.id, p_level) is not null
      and public.unit_key(c.id, p_level) = public.unit_key(p_anchor, p_level);
  end if;
  return jsonb_build_object(
    'by_currency', coalesce((
      select jsonb_agg(to_jsonb(t) order by t.currency) from (
        select e.currency, sum(e.amount) as amount, count(*) as expenses
        from public.expenses e
        where e.choir_id = any (ids) and e.status = 'recorded'
          and e.expense_date between p_from and p_to
        group by e.currency) t), '[]'::jsonb),
    'by_category', coalesce((
      select jsonb_agg(to_jsonb(t) order by t.currency, t.amount desc) from (
        select e.currency, e.category, sum(e.amount) as amount, count(*) as expenses
        from public.expenses e
        where e.choir_id = any (ids) and e.status = 'recorded'
          and e.expense_date between p_from and p_to
        group by e.currency, e.category) t), '[]'::jsonb)
  );
end;
$$;

-- --------------------------------------------------------------- grants
revoke all on function public.record_expense(uuid, date, numeric, text, text, text, text, text, text, text, uuid) from public;
revoke all on function public.void_expense(uuid, text) from public;
revoke all on function public.set_cash_opening(uuid, text, date, numeric) from public;
revoke all on function public.close_cash_day(uuid, text, date, numeric, text) from public;
revoke all on function public.treasurer_expenses(uuid, text, date, date) from public;
grant execute on function public.record_expense(uuid, date, numeric, text, text, text, text, text, text, text, uuid) to authenticated;
grant execute on function public.void_expense(uuid, text) to authenticated;
grant execute on function public.set_cash_opening(uuid, text, date, numeric) to authenticated;
grant execute on function public.close_cash_day(uuid, text, date, numeric, text) to authenticated;
grant execute on function public.treasurer_expenses(uuid, text, date, date) to authenticated;

-- --------------------------------------------- receipt photos (storage)
-- A private bucket; the first folder of a file is the choir's id, and only
-- people who manage that choir's payments can add or read files in it. If
-- storage is not set up the expenses still work without attachments.
do $$
begin
  insert into storage.buckets (id, name, public)
  values ('expense-receipts', 'expense-receipts', false)
  on conflict (id) do nothing;

  drop policy if exists "expense receipts add" on storage.objects;
  create policy "expense receipts add" on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'expense-receipts'
      and public.payment_authority(((storage.foldername(name))[1])::uuid)
    );

  drop policy if exists "expense receipts read" on storage.objects;
  create policy "expense receipts read" on storage.objects
    for select to authenticated
    using (
      bucket_id = 'expense-receipts'
      and public.payment_authority(((storage.foldername(name))[1])::uuid)
    );
exception when others then
  raise notice 'Could not set up the receipt photo storage: %', sqlerrm;
end $$;

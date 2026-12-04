-- 045: contributions (monthly and special) and payment allocations.
--
-- Extends the existing payments module; it does not replace it.
--   * `payments` stays exactly as it is (every historical payment is kept).
--   * `contributions` says what the choir asks for (a month's dues, a special
--     collection) with a deadline.
--   * `contribution_assignments` says who owes how much of it. The amount can
--     differ from one member to the next.
--   * `payment_allocations` says how much of a recorded payment counts towards
--     one assignment. Nothing is allocated automatically: a donation or an
--     unrelated payment stays unallocated until a treasurer allocates it.
--
-- Total due = the assigned amounts. Total paid = the allocations (of completed
-- payments). Outstanding = due - paid. The old choir_members.outstanding_fees
-- and total_paid columns are left alone but are no longer used or trusted.
--
-- Needs migration 022 (choir_can). Notifications use migration 037 when it is
-- installed and are skipped when it is not.

-- ------------------------------------------------------------------ tables
create table if not exists public.contributions (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  kind text not null check (kind in ('monthly', 'special')),
  title text not null check (length(trim(title)) > 0),
  description text not null default '',
  -- Monthly: the first day of the month it covers.
  period_start date,
  due_date date,
  currency text not null default 'TZS',
  default_amount numeric(14, 2) check (default_amount is null or default_amount >= 0),
  status text not null default 'active' check (status in ('active', 'cancelled')),
  created_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists contributions_choir_idx
  on public.contributions (choir_id, kind, due_date);

create table if not exists public.contribution_assignments (
  id uuid primary key default gen_random_uuid(),
  contribution_id uuid not null references public.contributions(id) on delete cascade,
  choir_id uuid not null references public.choirs(id) on delete cascade,
  member_id uuid not null references public.choir_members(id) on delete cascade,
  amount_due numeric(14, 2) not null check (amount_due > 0),
  created_at timestamptz not null default now(),
  unique (contribution_id, member_id)
);

create index if not exists contribution_assignments_member_idx
  on public.contribution_assignments (member_id);
create index if not exists contribution_assignments_choir_idx
  on public.contribution_assignments (choir_id);

create table if not exists public.payment_allocations (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments(id) on delete cascade,
  assignment_id uuid not null references public.contribution_assignments(id) on delete cascade,
  choir_id uuid not null references public.choirs(id) on delete cascade,
  amount numeric(14, 2) not null check (amount > 0),
  allocated_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists payment_allocations_payment_idx
  on public.payment_allocations (payment_id);
create index if not exists payment_allocations_assignment_idx
  on public.payment_allocations (assignment_id);

create table if not exists public.contribution_audit (
  id bigint generated always as identity primary key,
  choir_id uuid,
  actor uuid,
  action text not null,
  entity text not null,
  entity_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists contribution_audit_choir_idx
  on public.contribution_audit (choir_id, created_at desc);

-- ------------------------------------------------------------ validation
-- An allocation must be for a completed payment of the same member and choir
-- and the same currency; it cannot use more than the payment holds or exceed
-- what the member owes. The rows are locked so two people allocating at the
-- same moment cannot go over.
create or replace function public.check_payment_allocation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
  asg record;
  con record;
  used numeric;
begin
  select * into pay from public.payments where id = new.payment_id for update;
  select * into asg from public.contribution_assignments
    where id = new.assignment_id for update;
  if pay.id is null or asg.id is null then
    raise exception 'Payment or contribution not found' using errcode = '23503';
  end if;
  select * into con from public.contributions where id = asg.contribution_id;

  if pay.status is distinct from 'completed' then
    raise exception 'Only a completed payment can be allocated' using errcode = '22023';
  end if;
  if pay.choir_id is distinct from asg.choir_id
     or pay.member_id is distinct from asg.member_id then
    raise exception 'The payment belongs to a different member' using errcode = '22023';
  end if;
  if pay.currency is distinct from con.currency then
    raise exception 'The payment and the contribution use different currencies'
      using errcode = '22023';
  end if;
  if con.status <> 'active' then
    raise exception 'This contribution is cancelled' using errcode = '22023';
  end if;

  select coalesce(sum(amount), 0) into used
  from public.payment_allocations
  where payment_id = new.payment_id and id <> new.id;
  if used + new.amount > pay.amount then
    raise exception 'The payment does not hold that much' using errcode = '22003';
  end if;

  select coalesce(sum(amount), 0) into used
  from public.payment_allocations
  where assignment_id = new.assignment_id and id <> new.id;
  if used + new.amount > asg.amount_due then
    raise exception 'That is more than the member owes' using errcode = '22003';
  end if;

  new.choir_id := asg.choir_id;
  new.allocated_by := coalesce(new.allocated_by, auth.uid());
  return new;
end;
$$;

drop trigger if exists payment_allocations_check on public.payment_allocations;
create trigger payment_allocations_check
  before insert or update on public.payment_allocations
  for each row execute function public.check_payment_allocation();

-- What is owed cannot be lowered below what has already been paid towards it.
create or replace function public.check_assignment_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  paid numeric;
begin
  if new.contribution_id <> old.contribution_id
     or new.member_id <> old.member_id
     or new.choir_id <> old.choir_id then
    raise exception 'An assignment cannot be moved' using errcode = '22023';
  end if;
  select coalesce(sum(amount), 0) into paid
  from public.payment_allocations where assignment_id = new.id;
  if new.amount_due < paid then
    raise exception 'The amount due cannot be less than what is already paid'
      using errcode = '22003';
  end if;
  return new;
end;
$$;

drop trigger if exists contribution_assignments_check on public.contribution_assignments;
create trigger contribution_assignments_check
  before update on public.contribution_assignments
  for each row execute function public.check_assignment_change();

-- ----------------------------------------------------------------- audit
create or replace function public.audit_contribution_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  row_data jsonb;
begin
  row_data := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  insert into public.contribution_audit (choir_id, actor, action, entity, entity_id, details)
  values (
    nullif(row_data->>'choir_id', '')::uuid,
    auth.uid(),
    lower(tg_op),
    tg_table_name,
    nullif(row_data->>'id', '')::uuid,
    case when tg_op = 'UPDATE'
      then jsonb_build_object('before', to_jsonb(old), 'after', to_jsonb(new))
      else row_data end
  );
  return null;
end;
$$;

drop trigger if exists contributions_audit on public.contributions;
create trigger contributions_audit
  after insert or update or delete on public.contributions
  for each row execute function public.audit_contribution_change();

drop trigger if exists contribution_assignments_audit on public.contribution_assignments;
create trigger contribution_assignments_audit
  after insert or update or delete on public.contribution_assignments
  for each row execute function public.audit_contribution_change();

drop trigger if exists payment_allocations_audit on public.payment_allocations;
create trigger payment_allocations_audit
  after insert or update or delete on public.payment_allocations
  for each row execute function public.audit_contribution_change();

-- -------------------------------------------------------------- security
alter table public.contributions enable row level security;
alter table public.contribution_assignments enable row level security;
alter table public.payment_allocations enable row level security;
alter table public.contribution_audit enable row level security;

-- Contributions: payment managers see and change all; a member sees the ones
-- they have been assigned.
drop policy if exists "contributions read" on public.contributions;
create policy "contributions read" on public.contributions
  for select using (
    public.choir_can(choir_id, 'manage_payments')
    or exists (
      select 1
      from public.contribution_assignments a
      join public.choir_members cm on cm.id = a.member_id
      where a.contribution_id = contributions.id and cm.user_id = auth.uid()
    )
  );

drop policy if exists "contributions write" on public.contributions;
create policy "contributions write" on public.contributions
  for all using (public.choir_can(choir_id, 'manage_payments'))
  with check (public.choir_can(choir_id, 'manage_payments'));

drop policy if exists "assignments read" on public.contribution_assignments;
create policy "assignments read" on public.contribution_assignments
  for select using (
    public.choir_can(choir_id, 'manage_payments')
    or exists (
      select 1 from public.choir_members cm
      where cm.id = contribution_assignments.member_id and cm.user_id = auth.uid()
    )
  );

drop policy if exists "assignments write" on public.contribution_assignments;
create policy "assignments write" on public.contribution_assignments
  for all using (public.choir_can(choir_id, 'manage_payments'))
  with check (public.choir_can(choir_id, 'manage_payments'));

drop policy if exists "allocations read" on public.payment_allocations;
create policy "allocations read" on public.payment_allocations
  for select using (
    public.choir_can(choir_id, 'manage_payments')
    or exists (
      select 1
      from public.contribution_assignments a
      join public.choir_members cm on cm.id = a.member_id
      where a.id = payment_allocations.assignment_id and cm.user_id = auth.uid()
    )
  );

drop policy if exists "allocations add" on public.payment_allocations;
create policy "allocations add" on public.payment_allocations
  for insert with check (public.choir_can(choir_id, 'manage_payments'));

drop policy if exists "allocations remove" on public.payment_allocations;
create policy "allocations remove" on public.payment_allocations
  for delete using (public.choir_can(choir_id, 'manage_payments'));

-- The audit trail can be read by payment managers and never written from the
-- app; only the triggers above write to it.
drop policy if exists "audit read" on public.contribution_audit;
create policy "audit read" on public.contribution_audit
  for select using (public.choir_can(choir_id, 'manage_payments'));

revoke insert, update, delete on public.contribution_audit from anon, authenticated;
grant select on public.contribution_audit to authenticated;

grant select, insert, update, delete on public.contributions to authenticated;
grant select, insert, update, delete on public.contribution_assignments to authenticated;
grant select, insert, delete on public.payment_allocations to authenticated;

-- ---------------------------------------------------------------- balances
-- One row per member per contribution: what is due and what has been paid
-- towards it. Only allocations of completed payments count, so a refunded or
-- failed payment stops counting by itself. security_invoker makes the view
-- obey the same row security as the tables.
create or replace view public.contribution_balances
with (security_invoker = true) as
select
  a.id as assignment_id,
  a.contribution_id,
  a.choir_id,
  a.member_id,
  c.kind,
  c.title,
  c.period_start,
  c.due_date,
  c.currency,
  c.status as contribution_status,
  a.amount_due as due,
  coalesce((
    select sum(pa.amount)
    from public.payment_allocations pa
    join public.payments p on p.id = pa.payment_id
    where pa.assignment_id = a.id and p.status = 'completed'
  ), 0) as paid
from public.contribution_assignments a
join public.contributions c on c.id = a.contribution_id;

grant select on public.contribution_balances to authenticated;

-- --------------------------------------------------------------- functions
-- Creates a contribution and its assignments in one step. p_assignments is a
-- JSON list of {"member_id": "...", "amount": 5000}; the app works out who is
-- included (everyone, chosen members or a group) and how much each owes.
create or replace function public.create_contribution(
  p_choir uuid,
  p_kind text,
  p_title text,
  p_description text,
  p_period date,
  p_due date,
  p_currency text,
  p_default numeric,
  p_assignments jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  cid uuid;
  item jsonb;
  people uuid[];
begin
  if auth.uid() is null or not public.choir_can(p_choir, 'manage_payments') then
    raise exception 'Not allowed to manage contributions for this choir'
      using errcode = '42501';
  end if;
  if p_assignments is null or jsonb_typeof(p_assignments) <> 'array'
     or jsonb_array_length(p_assignments) = 0 then
    raise exception 'Choose at least one member' using errcode = '22023';
  end if;

  insert into public.contributions (
    choir_id, kind, title, description, period_start, due_date,
    currency, default_amount, created_by
  ) values (
    p_choir, p_kind, trim(p_title), coalesce(p_description, ''),
    p_period, p_due, coalesce(nullif(p_currency, ''), 'TZS'), p_default, auth.uid()
  ) returning id into cid;

  for item in select * from jsonb_array_elements(p_assignments) loop
    insert into public.contribution_assignments (contribution_id, choir_id, member_id, amount_due)
    select cid, p_choir, cm.id, (item->>'amount')::numeric
    from public.choir_members cm
    where cm.id = (item->>'member_id')::uuid and cm.choir_id = p_choir;
    if not found then
      raise exception 'A chosen member is not in this choir' using errcode = '23503';
    end if;
  end loop;

  -- Tell the members it concerns. Skipped when notifications are not set up.
  begin
    select array_agg(cm.user_id) into people
    from public.contribution_assignments a
    join public.choir_members cm on cm.id = a.member_id
    where a.contribution_id = cid and cm.user_id is not null;
    perform public.notify_users(
      people, p_choir, 'contribution', trim(p_title), coalesce(p_description, ''), cid
    );
  exception when undefined_function or undefined_table then
    null;
  end;

  return cid;
end;
$$;

-- Adds more members to a contribution that already exists.
create or replace function public.add_contribution_members(
  p_contribution uuid,
  p_assignments jsonb
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  con record;
  item jsonb;
  added integer := 0;
begin
  select * into con from public.contributions where id = p_contribution;
  if con.id is null then
    raise exception 'Contribution not found' using errcode = '23503';
  end if;
  if auth.uid() is null or not public.choir_can(con.choir_id, 'manage_payments') then
    raise exception 'Not allowed to manage contributions for this choir'
      using errcode = '42501';
  end if;

  for item in select * from jsonb_array_elements(p_assignments) loop
    insert into public.contribution_assignments (contribution_id, choir_id, member_id, amount_due)
    select con.id, con.choir_id, cm.id, (item->>'amount')::numeric
    from public.choir_members cm
    where cm.id = (item->>'member_id')::uuid and cm.choir_id = con.choir_id
    on conflict (contribution_id, member_id) do nothing;
    if found then added := added + 1; end if;
  end loop;
  return added;
end;
$$;

revoke all on function public.check_payment_allocation() from public;
revoke all on function public.check_assignment_change() from public;
revoke all on function public.audit_contribution_change() from public;
revoke all on function public.create_contribution(uuid, text, text, text, date, date, text, numeric, jsonb) from public;
revoke all on function public.add_contribution_members(uuid, jsonb) from public;
grant execute on function public.create_contribution(uuid, text, text, text, date, date, text, numeric, jsonb) to authenticated;
grant execute on function public.add_contribution_members(uuid, jsonb) to authenticated;

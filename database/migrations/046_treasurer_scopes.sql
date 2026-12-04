-- 046: Treasurer scopes (choir, parish, decania, jimbo, taifa) and collecting
-- contributions from choirs as well as from individual members.
-- Needs migrations 022 (choir_can) and 045 (contributions).
--
-- Organisational units are worked out from where a choir is:
--   taifa    = country                         (member level 'national')
--   jimbo    = country + diocese               (member level 'diocese')
--   decania  = country + diocese + decania     (member level 'decania')
--   parish   = country + diocese + parish      (member level 'parish')
--   choir    = the choir itself                (member level 'choir')
-- A choir with the part empty belongs to no unit at that level.
--
-- A Treasurer (position 'treasurer' or 'assistant treasurer') is anchored at
-- their own choir and their member level says how wide their authority is: a
-- 'parish' Treasurer covers every choir in their parish, a 'diocese' (Jimbo)
-- Treasurer every choir in their diocese, and so on. A wider Treasurer also
-- covers every narrower level inside their unit. Global admins cover all.
--
-- Contributions can be asked of individual members (as in 045) or, from the
-- parish level up, of whole choirs. The two are kept in separate tables and
-- never copied into one another.

-- ------------------------------------------------------------ schema bits
alter table public.choirs add column if not exists decania text;

-- Members can now hold the 'decania' level.
do $$
declare
  c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.choir_members'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%level%'
  loop
    execute format('alter table public.choir_members drop constraint %I', c.conname);
  end loop;
end $$;

alter table public.choir_members
  add constraint choir_members_level_check
  check (level in ('national', 'diocese', 'decania', 'parish', 'choir'));

-- ------------------------------------------------------------ unit helpers
create or replace function public.level_rank(p_level text)
returns integer
language sql
immutable
as $$
  select case p_level
    when 'choir' then 0
    when 'parish' then 1
    when 'decania' then 2
    when 'diocese' then 3
    when 'national' then 4
    else -1
  end;
$$;

-- The unit a choir belongs to at a level, as comparable text; null when the
-- choir does not say enough about where it is.
create or replace function public.unit_key(p_choir uuid, p_level text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case p_level
    when 'choir' then 'choir:' || c.id::text
    when 'parish' then
      case when k.country <> '' and k.diocese <> '' and k.parish <> ''
        then 'parish:' || k.country || '|' || k.diocese || '|' || k.parish end
    when 'decania' then
      case when k.country <> '' and k.diocese <> '' and k.decania <> ''
        then 'decania:' || k.country || '|' || k.diocese || '|' || k.decania end
    when 'diocese' then
      case when k.country <> '' and k.diocese <> ''
        then 'diocese:' || k.country || '|' || k.diocese end
    when 'national' then
      case when k.country <> '' then 'national:' || k.country end
  end
  from public.choirs c
  cross join lateral (
    select lower(trim(coalesce(c.country, ''))) as country,
           lower(trim(coalesce(c.diocese, ''))) as diocese,
           lower(trim(coalesce(c.decania, ''))) as decania,
           lower(trim(coalesce(c.parish, ''))) as parish
  ) k
  where c.id = p_choir;
$$;

-- Does this person hold the Treasurer's authority over the unit at [p_level]
-- that [p_anchor] belongs to? Choir level is also given by the existing
-- manage_payments permission.
create or replace function public.treasury_authority(p_user uuid, p_anchor uuid, p_level text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if p_user is null or p_anchor is null or public.level_rank(p_level) < 0 then
    return false;
  end if;
  if exists (
    select 1 from public.users u
    where u.id = p_user and u.role in ('admin', 'superAdmin')
  ) then
    return true;
  end if;
  if p_level = 'choir' and public.choir_can_for(p_user, p_anchor, 'manage_payments') then
    return true;
  end if;
  return exists (
    select 1
    from public.choir_members m
    where m.user_id = p_user
      and m.status = 'active'
      and lower(trim(coalesce(m.metadata::jsonb ->> 'position', '')))
          in ('treasurer', 'assistant treasurer')
      and public.level_rank(m.level) >= public.level_rank(p_level)
      and public.unit_key(m.choir_id, m.level) is not null
      and public.unit_key(m.choir_id, m.level) = public.unit_key(p_anchor, m.level)
  );
end;
$$;

-- Is [p_choir] inside the unit of one of the signed-in person's wider
-- Treasurer roles (parish and above)? Choir-level access already exists.
create or replace function public.treasury_reaches_choir(p_choir uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.choir_members m
    where m.user_id = auth.uid()
      and m.status = 'active'
      and lower(trim(coalesce(m.metadata::jsonb ->> 'position', '')))
          in ('treasurer', 'assistant treasurer')
      and public.level_rank(m.level) > 0
      and public.unit_key(m.choir_id, m.level) is not null
      and public.unit_key(m.choir_id, m.level) = public.unit_key(p_choir, m.level)
  );
$$;

-- The levels the signed-in person may collect at, for the unit around
-- [p_anchor]: 'choir' and any wider level they hold and the choir belongs to.
create or replace function public.scope_levels_for(p_anchor uuid)
returns text[]
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  lvl text;
  result text[] := '{}';
begin
  foreach lvl in array array['choir', 'parish', 'decania', 'diocese', 'national'] loop
    if public.unit_key(p_anchor, lvl) is not null
       and public.treasury_authority(auth.uid(), p_anchor, lvl) then
      result := result || lvl;
    end if;
  end loop;
  return result;
end;
$$;

-- The choirs inside the unit at [p_level] around [p_anchor], for someone who
-- has authority over it.
create or replace function public.scope_choirs(p_anchor uuid, p_level text)
returns table (
  id uuid, name text, country text, diocese text, decania text, parish text,
  member_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed to see this unit' using errcode = '42501';
  end if;
  return query
    select c.id, c.name::text, c.country::text, c.diocese::text,
           c.decania::text, c.parish::text,
           (select count(*) from public.choir_members cm
              where cm.choir_id = c.id and cm.status = 'active')
    from public.choirs c
    where public.unit_key(c.id, p_level) is not null
      and public.unit_key(c.id, p_level) = public.unit_key(p_anchor, p_level)
    order by c.name;
end;
$$;

-- The active members of those choirs, with the name to show.
create or replace function public.scope_members(p_anchor uuid, p_level text)
returns table (
  member_id uuid, choir_id uuid, choir_name text, full_name text,
  registration_number text, role text, voice_part text
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed to see this unit' using errcode = '42501';
  end if;
  return query
    select cm.id, cm.choir_id, c.name::text,
           coalesce(nullif(u.full_name, ''), cm.registration_number)::text,
           cm.registration_number::text, cm.role::text,
           (cm.metadata::jsonb ->> 'voice_part')::text
    from public.choir_members cm
    join public.choirs c on c.id = cm.choir_id
    left join public.users u on u.id = cm.user_id
    where cm.status = 'active'
      and public.unit_key(c.id, p_level) is not null
      and public.unit_key(c.id, p_level) = public.unit_key(p_anchor, p_level)
    order by c.name, 4;
end;
$$;

-- -------------------------------------------------- extra read access
-- A wider Treasurer can read the money and the people of the choirs in their
-- unit. These add to the existing policies; nothing is removed.
drop policy if exists "Treasurers read unit payments" on public.payments;
create policy "Treasurers read unit payments" on public.payments
  for select using (public.treasury_reaches_choir(choir_id));

drop policy if exists "Treasurers record unit payments" on public.payments;
create policy "Treasurers record unit payments" on public.payments
  for insert with check (public.treasury_reaches_choir(choir_id));

drop policy if exists "Treasurers read unit members" on public.choir_members;
create policy "Treasurers read unit members" on public.choir_members
  for select using (public.treasury_reaches_choir(choir_id));

drop policy if exists "Treasurers read unit choirs" on public.choirs;
create policy "Treasurers read unit choirs" on public.choirs
  for select using (public.treasury_reaches_choir(id));

-- Asked through a function that bypasses row security, so reading people does
-- not loop back through the members' own policies.
create or replace function public.treasury_reaches_user(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.choir_members cm
    where cm.user_id = p_user and public.treasury_reaches_choir(cm.choir_id)
  );
$$;

grant execute on function public.treasury_reaches_user(uuid) to authenticated;

drop policy if exists "Treasurers read unit people" on public.users;
create policy "Treasurers read unit people" on public.users
  for select using (public.treasury_reaches_user(id));

-- ------------------------------------------------ contributions: scope
alter table public.contributions
  add column if not exists scope_level text not null default 'choir'
    check (scope_level in ('choir', 'parish', 'decania', 'diocese', 'national')),
  add column if not exists target text not null default 'members'
    check (target in ('members', 'choirs')),
  add column if not exists scope_key text;

update public.contributions
set scope_key = 'choir:' || choir_id::text
where scope_key is null;

alter table public.contributions
  drop constraint if exists contributions_target_scope_check;
alter table public.contributions
  add constraint contributions_target_scope_check
  check (target = 'members' or scope_level <> 'choir');

create index if not exists contributions_scope_idx
  on public.contributions (scope_level, scope_key);

-- ----------------------------------------- obligations of whole choirs
-- What a choir owes a wider unit. Separate from what members owe.
create table if not exists public.contribution_choir_assignments (
  id uuid primary key default gen_random_uuid(),
  contribution_id uuid not null references public.contributions(id) on delete cascade,
  choir_id uuid not null references public.choirs(id) on delete cascade,
  amount_due numeric(14, 2) not null check (amount_due > 0),
  created_at timestamptz not null default now(),
  unique (contribution_id, choir_id)
);

create index if not exists contribution_choir_assignments_choir_idx
  on public.contribution_choir_assignments (choir_id);

-- Money a choir has paid towards such an obligation. A payment is voided, not
-- deleted, so the history stays.
create table if not exists public.choir_contribution_payments (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null
    references public.contribution_choir_assignments(id) on delete cascade,
  choir_id uuid not null references public.choirs(id) on delete cascade,
  amount numeric(14, 2) not null check (amount > 0),
  method text not null default 'cash'
    check (method in ('cash', 'bankTransfer', 'mobilePayment', 'other')),
  reference text,
  notes text,
  paid_on date not null default current_date,
  status text not null default 'completed' check (status in ('completed', 'voided')),
  recorded_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists choir_contribution_payments_assignment_idx
  on public.choir_contribution_payments (assignment_id);

-- ------------------------------------------------------ authority checks
create or replace function public.contribution_authority(p_contribution uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select public.treasury_authority(auth.uid(), c.choir_id, c.scope_level)
    from public.contributions c where c.id = p_contribution
  ), false);
$$;

-- Who may see a contribution: those with authority over it, the members it is
-- asked of, and the Treasurers of the choirs it touches.
create or replace function public.can_see_contribution(p_contribution uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.contribution_authority(p_contribution)
    or exists (
      select 1
      from public.contribution_assignments a
      join public.choir_members cm on cm.id = a.member_id
      where a.contribution_id = p_contribution
        and (cm.user_id = auth.uid()
             or public.choir_can(a.choir_id, 'manage_payments'))
    )
    or exists (
      select 1 from public.contribution_choir_assignments a
      where a.contribution_id = p_contribution
        and public.choir_can(a.choir_id, 'manage_payments')
    );
$$;

create or replace function public.assignment_authority(p_assignment uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select public.contribution_authority(a.contribution_id)
           or public.choir_can(a.choir_id, 'manage_payments')
    from public.contribution_assignments a where a.id = p_assignment
  ), false);
$$;

-- ----------------------------------------------------- policies (rewrite)
drop policy if exists "contributions read" on public.contributions;
create policy "contributions read" on public.contributions
  for select using (public.can_see_contribution(id));

drop policy if exists "contributions write" on public.contributions;
drop policy if exists "contributions update" on public.contributions;
create policy "contributions update" on public.contributions
  for update using (public.contribution_authority(id));
drop policy if exists "contributions delete" on public.contributions;
create policy "contributions delete" on public.contributions
  for delete using (public.contribution_authority(id));
-- Contributions are only created through create_contribution().

drop policy if exists "assignments read" on public.contribution_assignments;
create policy "assignments read" on public.contribution_assignments
  for select using (
    public.contribution_authority(contribution_id)
    or public.choir_can(choir_id, 'manage_payments')
    or exists (
      select 1 from public.choir_members cm
      where cm.id = contribution_assignments.member_id and cm.user_id = auth.uid()
    )
  );

drop policy if exists "assignments write" on public.contribution_assignments;
drop policy if exists "assignments change" on public.contribution_assignments;
create policy "assignments change" on public.contribution_assignments
  for update using (public.contribution_authority(contribution_id));
drop policy if exists "assignments remove" on public.contribution_assignments;
create policy "assignments remove" on public.contribution_assignments
  for delete using (public.contribution_authority(contribution_id));

drop policy if exists "allocations read" on public.payment_allocations;
create policy "allocations read" on public.payment_allocations
  for select using (
    public.assignment_authority(assignment_id)
    or exists (
      select 1
      from public.contribution_assignments a
      join public.choir_members cm on cm.id = a.member_id
      where a.id = payment_allocations.assignment_id and cm.user_id = auth.uid()
    )
  );

drop policy if exists "allocations add" on public.payment_allocations;
create policy "allocations add" on public.payment_allocations
  for insert with check (public.assignment_authority(assignment_id));

drop policy if exists "allocations remove" on public.payment_allocations;
create policy "allocations remove" on public.payment_allocations
  for delete using (public.assignment_authority(assignment_id));

alter table public.contribution_choir_assignments enable row level security;
alter table public.choir_contribution_payments enable row level security;

drop policy if exists "choir assignments read" on public.contribution_choir_assignments;
create policy "choir assignments read" on public.contribution_choir_assignments
  for select using (
    public.contribution_authority(contribution_id)
    or public.choir_can(choir_id, 'manage_payments')
  );

drop policy if exists "choir assignments change" on public.contribution_choir_assignments;
create policy "choir assignments change" on public.contribution_choir_assignments
  for update using (public.contribution_authority(contribution_id));
drop policy if exists "choir assignments remove" on public.contribution_choir_assignments;
create policy "choir assignments remove" on public.contribution_choir_assignments
  for delete using (public.contribution_authority(contribution_id));

drop policy if exists "choir payments read" on public.choir_contribution_payments;
create policy "choir payments read" on public.choir_contribution_payments
  for select using (
    exists (
      select 1 from public.contribution_choir_assignments a
      where a.id = choir_contribution_payments.assignment_id
        and (public.contribution_authority(a.contribution_id)
             or public.choir_can(a.choir_id, 'manage_payments'))
    )
  );
-- Choir payments are recorded and voided through the functions below.

drop policy if exists "audit read" on public.contribution_audit;
create policy "audit read" on public.contribution_audit
  for select using (
    public.choir_can(choir_id, 'manage_payments')
    or public.treasury_reaches_choir(choir_id)
  );

grant select, update, delete on public.contributions to authenticated;
revoke insert on public.contributions from authenticated;
grant select, update, delete on public.contribution_assignments to authenticated;
revoke insert on public.contribution_assignments from authenticated;
grant select, update, delete on public.contribution_choir_assignments to authenticated;
grant select on public.choir_contribution_payments to authenticated;

-- --------------------------------------------------------- audit trail
drop trigger if exists contribution_choir_assignments_audit on public.contribution_choir_assignments;
create trigger contribution_choir_assignments_audit
  after insert or update or delete on public.contribution_choir_assignments
  for each row execute function public.audit_contribution_change();

drop trigger if exists choir_contribution_payments_audit on public.choir_contribution_payments;
create trigger choir_contribution_payments_audit
  after insert or update or delete on public.choir_contribution_payments
  for each row execute function public.audit_contribution_change();

-- ---------------------------------------------------------- validation
-- A member can only be asked for a contribution by a unit that contains
-- their choir, and a choir-level obligation only by a wider unit.
create or replace function public.check_assignment_scope()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  con record;
begin
  select * into con from public.contributions where id = new.contribution_id;
  if con.id is null then
    raise exception 'Contribution not found' using errcode = '23503';
  end if;
  if con.target <> 'members' then
    raise exception 'This contribution is asked of choirs, not members'
      using errcode = '22023';
  end if;
  if public.unit_key(new.choir_id, con.scope_level) is distinct from con.scope_key then
    raise exception 'That member is outside this contribution''s unit'
      using errcode = '22023';
  end if;
  return new;
end;
$$;

drop trigger if exists contribution_assignments_scope on public.contribution_assignments;
create trigger contribution_assignments_scope
  before insert on public.contribution_assignments
  for each row execute function public.check_assignment_scope();

create or replace function public.check_choir_assignment_scope()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  con record;
begin
  select * into con from public.contributions where id = new.contribution_id;
  if con.id is null then
    raise exception 'Contribution not found' using errcode = '23503';
  end if;
  if con.target <> 'choirs' then
    raise exception 'This contribution is asked of members, not choirs'
      using errcode = '22023';
  end if;
  if public.unit_key(new.choir_id, con.scope_level) is distinct from con.scope_key then
    raise exception 'That choir is outside this contribution''s unit'
      using errcode = '22023';
  end if;
  return new;
end;
$$;

drop trigger if exists contribution_choir_assignments_scope on public.contribution_choir_assignments;
create trigger contribution_choir_assignments_scope
  before insert on public.contribution_choir_assignments
  for each row execute function public.check_choir_assignment_scope();

-- What is owed cannot be lowered below what has been paid.
create or replace function public.check_choir_assignment_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  paid numeric;
begin
  if new.contribution_id <> old.contribution_id or new.choir_id <> old.choir_id then
    raise exception 'An assignment cannot be moved' using errcode = '22023';
  end if;
  select coalesce(sum(amount), 0) into paid
  from public.choir_contribution_payments
  where assignment_id = new.id and status = 'completed';
  if new.amount_due < paid then
    raise exception 'The amount due cannot be less than what is already paid'
      using errcode = '22003';
  end if;
  return new;
end;
$$;

drop trigger if exists contribution_choir_assignments_check on public.contribution_choir_assignments;
create trigger contribution_choir_assignments_check
  before update on public.contribution_choir_assignments
  for each row execute function public.check_choir_assignment_change();

-- ------------------------------------------------------------- balances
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
  ), 0) as paid,
  c.scope_level
from public.contribution_assignments a
join public.contributions c on c.id = a.contribution_id;

grant select on public.contribution_balances to authenticated;

create or replace view public.choir_contribution_balances
with (security_invoker = true) as
select
  a.id as assignment_id,
  a.contribution_id,
  a.choir_id,
  ch.name as choir_name,
  c.kind,
  c.title,
  c.period_start,
  c.due_date,
  c.currency,
  c.status as contribution_status,
  a.amount_due as due,
  coalesce((
    select sum(p.amount)
    from public.choir_contribution_payments p
    where p.assignment_id = a.id and p.status = 'completed'
  ), 0) as paid,
  c.scope_level
from public.contribution_choir_assignments a
join public.contributions c on c.id = a.contribution_id
join public.choirs ch on ch.id = a.choir_id;

grant select on public.choir_contribution_balances to authenticated;

-- ------------------------------------------------------------ functions
-- Creates a contribution and who owes it. p_scope is the level collecting
-- ('choir', 'parish', 'decania', 'diocese', 'national'); p_choir is the choir
-- the Treasurer acts from. p_target is 'members' or 'choirs' and p_assignments
-- lists {"member_id" | "choir_id": "...", "amount": 5000}.
drop function if exists public.create_contribution(uuid, text, text, text, date, date, text, numeric, jsonb);

create or replace function public.create_contribution(
  p_choir uuid,
  p_scope text,
  p_target text,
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
  key text;
  item jsonb;
  who uuid[];
begin
  if not public.treasury_authority(auth.uid(), p_choir, p_scope) then
    raise exception 'Not allowed to collect contributions at this level'
      using errcode = '42501';
  end if;
  key := public.unit_key(p_choir, p_scope);
  if key is null then
    raise exception 'This choir does not say enough about where it is for that level'
      using errcode = '22023';
  end if;
  if p_target not in ('members', 'choirs') then
    raise exception 'Choose members or choirs' using errcode = '22023';
  end if;
  if p_target = 'choirs' and p_scope = 'choir' then
    raise exception 'A choir cannot collect from choirs' using errcode = '22023';
  end if;
  if p_assignments is null or jsonb_typeof(p_assignments) <> 'array'
     or jsonb_array_length(p_assignments) = 0 then
    raise exception 'Choose at least one %', case p_target when 'choirs' then 'choir' else 'member' end
      using errcode = '22023';
  end if;

  insert into public.contributions (
    choir_id, kind, title, description, period_start, due_date, currency,
    default_amount, created_by, scope_level, target, scope_key
  ) values (
    p_choir, p_kind, trim(p_title), coalesce(p_description, ''), p_period, p_due,
    coalesce(nullif(p_currency, ''), 'TZS'), p_default, auth.uid(),
    p_scope, p_target, key
  ) returning id into cid;

  for item in select * from jsonb_array_elements(p_assignments) loop
    if p_target = 'members' then
      insert into public.contribution_assignments (contribution_id, choir_id, member_id, amount_due)
      select cid, cm.choir_id, cm.id, (item ->> 'amount')::numeric
      from public.choir_members cm
      where cm.id = (item ->> 'member_id')::uuid;
    else
      insert into public.contribution_choir_assignments (contribution_id, choir_id, amount_due)
      select cid, c.id, (item ->> 'amount')::numeric
      from public.choirs c
      where c.id = (item ->> 'choir_id')::uuid;
    end if;
    if not found then
      raise exception 'A chosen % does not exist', case p_target when 'choirs' then 'choir' else 'member' end
        using errcode = '23503';
    end if;
  end loop;

  -- Tell those it concerns. Skipped when notifications are not set up.
  begin
    if p_target = 'members' then
      select array_agg(cm.user_id) into who
      from public.contribution_assignments a
      join public.choir_members cm on cm.id = a.member_id
      where a.contribution_id = cid and cm.user_id is not null;
    else
      select array_agg(u) into who
      from public.contribution_choir_assignments a,
           lateral unnest(public.choir_audience(a.choir_id)) as u
      where a.contribution_id = cid
        and public.choir_can_for(u, a.choir_id, 'manage_payments');
    end if;
    perform public.notify_users(
      who, p_choir, 'contribution', trim(p_title), coalesce(p_description, ''), cid
    );
  exception when undefined_function or undefined_table then
    null;
  end;

  return cid;
end;
$$;

-- Adds more members (or choirs) to a contribution that already exists.
drop function if exists public.add_contribution_members(uuid, jsonb);

create or replace function public.add_contribution_assignees(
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
  if not public.contribution_authority(p_contribution) then
    raise exception 'Not allowed to change this contribution' using errcode = '42501';
  end if;

  for item in select * from jsonb_array_elements(p_assignments) loop
    if con.target = 'members' then
      insert into public.contribution_assignments (contribution_id, choir_id, member_id, amount_due)
      select con.id, cm.choir_id, cm.id, (item ->> 'amount')::numeric
      from public.choir_members cm
      where cm.id = (item ->> 'member_id')::uuid
      on conflict (contribution_id, member_id) do nothing;
    else
      insert into public.contribution_choir_assignments (contribution_id, choir_id, amount_due)
      select con.id, c.id, (item ->> 'amount')::numeric
      from public.choirs c
      where c.id = (item ->> 'choir_id')::uuid
      on conflict (contribution_id, choir_id) do nothing;
    end if;
    if found then added := added + 1; end if;
  end loop;
  return added;
end;
$$;

-- Records money a choir paid towards what it owes a wider unit.
create or replace function public.record_choir_contribution_payment(
  p_assignment uuid,
  p_amount numeric,
  p_method text,
  p_reference text,
  p_paid_on date,
  p_notes text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  asg record;
  con record;
  paid numeric;
  pid uuid;
begin
  select * into asg from public.contribution_choir_assignments
    where id = p_assignment for update;
  if asg.id is null then
    raise exception 'Obligation not found' using errcode = '23503';
  end if;
  select * into con from public.contributions where id = asg.contribution_id;
  if not public.contribution_authority(con.id) then
    raise exception 'Not allowed to record payments for this contribution'
      using errcode = '42501';
  end if;
  if con.status <> 'active' then
    raise exception 'This contribution is cancelled' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount' using errcode = '22023';
  end if;
  select coalesce(sum(amount), 0) into paid
  from public.choir_contribution_payments
  where assignment_id = asg.id and status = 'completed';
  if paid + p_amount > asg.amount_due then
    raise exception 'That is more than the choir owes' using errcode = '22003';
  end if;

  insert into public.choir_contribution_payments (
    assignment_id, choir_id, amount, method, reference, notes, paid_on, recorded_by
  ) values (
    asg.id, asg.choir_id, p_amount, coalesce(nullif(p_method, ''), 'cash'),
    nullif(trim(p_reference), ''), nullif(trim(p_notes), ''),
    coalesce(p_paid_on, current_date), auth.uid()
  ) returning id into pid;
  return pid;
end;
$$;

create or replace function public.void_choir_contribution_payment(p_payment uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  pay record;
  con_id uuid;
begin
  select p.* into pay from public.choir_contribution_payments p where p.id = p_payment;
  if pay.id is null then return false; end if;
  select a.contribution_id into con_id
  from public.contribution_choir_assignments a where a.id = pay.assignment_id;
  if not public.contribution_authority(con_id) then
    raise exception 'Not allowed to change this payment' using errcode = '42501';
  end if;
  update public.choir_contribution_payments set status = 'voided' where id = p_payment;
  return true;
end;
$$;

-- ---------------------------------------------------------------- grants
revoke all on function public.level_rank(text) from public;
revoke all on function public.unit_key(uuid, text) from public;
revoke all on function public.treasury_authority(uuid, uuid, text) from public;
revoke all on function public.treasury_reaches_choir(uuid) from public;
revoke all on function public.contribution_authority(uuid) from public;
revoke all on function public.can_see_contribution(uuid) from public;
revoke all on function public.assignment_authority(uuid) from public;
revoke all on function public.check_assignment_scope() from public;
revoke all on function public.check_choir_assignment_scope() from public;
revoke all on function public.check_choir_assignment_change() from public;

grant execute on function public.level_rank(text) to authenticated;
grant execute on function public.unit_key(uuid, text) to authenticated;
grant execute on function public.treasury_reaches_choir(uuid) to authenticated;
grant execute on function public.contribution_authority(uuid) to authenticated;
grant execute on function public.can_see_contribution(uuid) to authenticated;
grant execute on function public.assignment_authority(uuid) to authenticated;
grant execute on function public.scope_levels_for(uuid) to authenticated;
grant execute on function public.scope_choirs(uuid, text) to authenticated;
grant execute on function public.scope_members(uuid, text) to authenticated;
grant execute on function public.create_contribution(uuid, text, text, text, text, text, date, date, text, numeric, jsonb) to authenticated;
grant execute on function public.add_contribution_assignees(uuid, jsonb) to authenticated;
grant execute on function public.record_choir_contribution_payment(uuid, numeric, text, text, date, text) to authenticated;
grant execute on function public.void_choir_contribution_payment(uuid) to authenticated;

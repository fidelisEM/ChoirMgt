-- 064: money records can only be changed through the audited workflows.
-- Needs migrations 045, 046, 055 and 058.
--
-- Found in review: the audited functions (reverse, correct, void, reallocate)
-- are the intended way to change money records, but a payments manager who
-- called the API directly could still
--   * edit the amount, currency, date, payer or status of a confirmed payment;
--   * delete contributions, obligations, allocations, choir payments or
--     expenses (and, through cascades, erase what was paid);
--   * move an obligation to another member or contribution.
-- These guards close that at the database. They only stop people signed in
-- through the API (roles 'authenticated' and 'anon'); the functions that
-- implement the audited workflows run as the table owner, so they, and
-- cascades from deleting a whole choir, are unaffected. Nothing here changes
-- what a screen can already do.

create or replace function public.guard_payment_edit()
returns trigger
language plpgsql
as $$
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;
  if old.status in ('completed', 'refunded') and (
       new.amount is distinct from old.amount
    or new.currency is distinct from old.currency
    or new.member_id is distinct from old.member_id
    or new.user_id is distinct from old.user_id
    or new.choir_id is distinct from old.choir_id
    or new.payment_date is distinct from old.payment_date
    or new.status is distinct from old.status
  ) then
    raise exception 'A confirmed payment cannot be edited directly. Use Correct or Reverse, with a reason.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists payments_guard_edit on public.payments;
create trigger payments_guard_edit
  before update on public.payments
  for each row execute function public.guard_payment_edit();

-- No deleting of money records through the API: cancel, reverse or void.
create or replace function public.guard_record_delete()
returns trigger
language plpgsql
as $$
begin
  if current_user in ('authenticated', 'anon') then
    raise exception 'This record cannot be deleted. Cancel, reverse or void it instead, with a reason.'
      using errcode = '42501';
  end if;
  return old;
end;
$$;

do $$
declare
  t text;
begin
  foreach t in array array[
    'contributions', 'contribution_assignments', 'contribution_choir_assignments',
    'payment_allocations', 'choir_payment_allocations',
    'choir_contribution_payments', 'expenses'
  ] loop
    execute format('drop trigger if exists %I on public.%I', t || '_guard_delete', t);
    execute format(
      'create trigger %I before delete on public.%I for each row execute function public.guard_record_delete()',
      t || '_guard_delete', t);
  end loop;
end $$;

-- What a contribution is, and who owes it, cannot be rewired once people have
-- been asked.
create or replace function public.guard_contribution_edit()
returns trigger
language plpgsql
as $$
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;
  if (new.currency is distinct from old.currency
      or new.scope_level is distinct from old.scope_level
      or new.scope_key is distinct from old.scope_key
      or new.target is distinct from old.target)
     and (exists (select 1 from public.contribution_assignments where contribution_id = old.id)
          or exists (select 1 from public.contribution_choir_assignments where contribution_id = old.id)) then
    raise exception 'The currency and scope of a contribution cannot change once people have been asked to pay it.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists contributions_guard_edit on public.contributions;
create trigger contributions_guard_edit
  before update on public.contributions
  for each row execute function public.guard_contribution_edit();

create or replace function public.guard_assignment_edit()
returns trigger
language plpgsql
as $$
begin
  if current_user in ('authenticated', 'anon')
     and (new.contribution_id is distinct from old.contribution_id
          or new.member_id is distinct from old.member_id) then
    raise exception 'An obligation cannot be moved to another member or contribution.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists assignments_guard_edit on public.contribution_assignments;
create trigger assignments_guard_edit
  before update on public.contribution_assignments
  for each row execute function public.guard_assignment_edit();

revoke all on function public.guard_payment_edit() from public;
revoke all on function public.guard_record_delete() from public;
revoke all on function public.guard_contribution_edit() from public;
revoke all on function public.guard_assignment_edit() from public;

-- Hygiene: these were granted to signed-in users but never revoked from
-- everyone else, so a signed-out caller could reach them. They return nothing
-- without a signed-in user, but there is no reason to leave them callable.
revoke all on function public.scope_levels_for(uuid) from public, anon;
revoke all on function public.scope_choirs(uuid, text) from public, anon;
revoke all on function public.scope_members(uuid, text) from public, anon;
revoke all on function public.treasury_reaches_user(uuid) from public, anon;
revoke all on function public.add_contribution_assignees(uuid, jsonb) from public, anon;
grant execute on function public.scope_levels_for(uuid) to authenticated;
grant execute on function public.scope_choirs(uuid, text) to authenticated;
grant execute on function public.scope_members(uuid, text) to authenticated;
grant execute on function public.treasury_reaches_user(uuid) to authenticated;
grant execute on function public.add_contribution_assignees(uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';

-- 059: in-app notifications for payments and contributions.
-- Needs migrations 037 (notifications), 045 and 055/056.
--
-- The database tells people when something happens to their money, whichever
-- screen made the change:
--   * a payment was recorded for you, or was reversed (with the reason);
--   * an official receipt was issued for a payment of yours;
--   * you were asked to pay a contribution;
--   * your choir was asked to pay a contribution (its treasurer is told).
-- A failed notification never blocks the payment itself.

create or replace function public.money_text(p_currency text, p_amount numeric)
returns text
language sql
immutable
as $$
  select coalesce(p_currency, '') || ' '
         || to_char(coalesce(p_amount, 0), 'FM999G999G999G990D00')
$$;

create or replace function public.notify_payment_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  payer uuid;
begin
  begin
    payer := coalesce(new.user_id,
      (select cm.user_id from public.choir_members cm where cm.id = new.member_id));
    if payer is null or payer = auth.uid() then return new; end if;

    if new.status = 'completed'
       and (tg_op = 'INSERT' or old.status is distinct from 'completed') then
      perform public.notify_users(array[payer], new.choir_id, 'payment_recorded',
        'Payment received', public.money_text(new.currency, new.amount), new.id);
    elsif tg_op = 'UPDATE' and new.status = 'refunded'
          and old.status is distinct from 'refunded' then
      perform public.notify_users(array[payer], new.choir_id, 'payment_reversed',
        'Payment reversed',
        public.money_text(new.currency, new.amount)
          || coalesce(': ' || nullif(new.reversal_reason, ''), ''),
        new.id);
    end if;
  exception when others then
    null;
  end;
  return new;
end;
$$;

drop trigger if exists payments_notify on public.payments;
create trigger payments_notify
  after insert or update of status on public.payments
  for each row execute function public.notify_payment_change();

create or replace function public.notify_receipt_issued()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  payer uuid;
  pay record;
begin
  begin
    if new.kind <> 'member' or new.payment_id is null then return new; end if;
    select p.user_id, p.member_id, p.currency, p.amount into pay
    from public.payments p where p.id = new.payment_id;
    payer := coalesce(pay.user_id,
      (select cm.user_id from public.choir_members cm where cm.id = pay.member_id));
    if payer is null or payer = auth.uid() then return new; end if;
    perform public.notify_users(array[payer], new.choir_id, 'receipt_issued',
      'Your receipt is ready',
      new.receipt_no || ' · ' || public.money_text(pay.currency, pay.amount),
      new.payment_id);
  exception when others then
    null;
  end;
  return new;
end;
$$;

drop trigger if exists receipts_notify on public.payment_receipts;
create trigger receipts_notify
  after insert on public.payment_receipts
  for each row execute function public.notify_receipt_issued();

create or replace function public.notify_member_asked()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  con record;
  who uuid;
begin
  begin
    select c.title, c.currency, c.status, c.due_date into con
    from public.contributions c where c.id = new.contribution_id;
    if con.status is distinct from 'active' then return new; end if;
    select cm.user_id into who from public.choir_members cm where cm.id = new.member_id;
    if who is null or who = auth.uid() then return new; end if;
    perform public.notify_users(array[who], new.choir_id, 'contribution_asked',
      con.title,
      public.money_text(con.currency, new.amount_due)
        || coalesce(' · due ' || to_char(con.due_date, 'DD Mon YYYY'), ''),
      new.contribution_id);
  exception when others then
    null;
  end;
  return new;
end;
$$;

drop trigger if exists assignments_notify on public.contribution_assignments;
create trigger assignments_notify
  after insert on public.contribution_assignments
  for each row execute function public.notify_member_asked();

create or replace function public.notify_choir_asked()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  con record;
  who uuid[];
begin
  begin
    select c.title, c.currency, c.status, c.due_date into con
    from public.contributions c where c.id = new.contribution_id;
    if con.status is distinct from 'active' then return new; end if;
    select array_agg(u) into who
    from unnest(public.choir_audience(new.choir_id)) as u
    where u is distinct from auth.uid()
      and public.choir_can_for(u, new.choir_id, 'manage_payments');
    perform public.notify_users(who, new.choir_id, 'contribution_asked',
      con.title,
      'Your choir was asked for ' || public.money_text(con.currency, new.amount_due)
        || coalesce(' · due ' || to_char(con.due_date, 'DD Mon YYYY'), ''),
      new.contribution_id);
  exception when others then
    null;
  end;
  return new;
end;
$$;

drop trigger if exists choir_assignments_notify on public.contribution_choir_assignments;
create trigger choir_assignments_notify
  after insert on public.contribution_choir_assignments
  for each row execute function public.notify_choir_asked();

revoke all on function public.money_text(text, numeric) from public;
revoke all on function public.notify_payment_change() from public;
revoke all on function public.notify_receipt_issued() from public;
revoke all on function public.notify_member_asked() from public;
revoke all on function public.notify_choir_asked() from public;

notify pgrst, 'reload schema';

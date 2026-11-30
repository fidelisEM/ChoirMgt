-- 066: the arrears report and reminders by how late people are.
-- Needs migrations 037, 045, 046, 055 and 059.
--
-- For a choir, or a wider unit the person is Treasurer of, and one currency:
-- everyone (members, and choirs asked directly) who still owes on an active
-- contribution, grouped by how late they are, counting from the OLDEST
-- contribution they have not fully paid that is past its due date:
--
--   current   nothing past its due date yet (or no due date)
--   d1_30     1 to 30 days late
--   d31_90    31 to 90 days late
--   d91       more than 90 days late
--
-- Amounts come from the same balances as everywhere else (payments and
-- allocations), per currency, never added across currencies.
--
-- remind_arrears tells the people in one group, in the app, how much they
-- still owe. Someone told in the last 7 days is skipped, so a treasurer who
-- presses the button twice does not send the same person two messages. People
-- without an account are counted, not guessed at.

create table if not exists public.arrears_reminders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.users(id) on delete cascade,
  choir_id uuid references public.choirs(id) on delete cascade,
  currency text not null,
  amount numeric(14, 2) not null,
  bucket text not null,
  sent_by uuid references public.users(id) on delete set null,
  sent_at timestamptz not null default now()
);

create index if not exists arrears_reminders_user_idx
  on public.arrears_reminders (user_id, sent_at desc);

alter table public.arrears_reminders enable row level security;
revoke insert, update, delete on public.arrears_reminders from anon, authenticated;
-- No policies: only the functions below read or write it.

create or replace function public.arrears_bucket(p_oldest_due date, p_as_of date)
returns text
language sql
immutable
as $$
  select case
    when p_oldest_due is null or p_oldest_due >= p_as_of then 'current'
    when p_as_of - p_oldest_due <= 30 then 'd1_30'
    when p_as_of - p_oldest_due <= 90 then 'd31_90'
    else 'd91'
  end
$$;

create or replace function public.arrears_report(
  p_anchor uuid, p_level text, p_currency text, p_as_of date default current_date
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
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed to see this report' using errcode = '42501';
  end if;
  my_key := public.unit_key(p_anchor, p_level);
  if p_level = 'choir' then
    ids := array[p_anchor];
  else
    select coalesce(array_agg(c.id), '{}') into ids
    from public.choirs c
    where my_key is not null and public.unit_key(c.id, p_level) = my_key;
  end if;

  with
  mem as (
    select b.member_id, cm.user_id, ch.name as choir,
           coalesce(nullif(u.full_name, ''), cm.registration_number, '') as name,
           sum(b.due - b.paid) as owed,
           count(*) as contributions,
           min(b.due_date) filter (where b.due_date is not null) as oldest_due
    from public.contribution_balances b
    join public.choir_members cm on cm.id = b.member_id
    left join public.users u on u.id = cm.user_id
    join public.choirs ch on ch.id = b.choir_id
    where b.choir_id = any (ids) and b.contribution_status = 'active'
      and b.currency = p_currency and b.due > b.paid
    group by b.member_id, cm.user_id, ch.name,
             coalesce(nullif(u.full_name, ''), cm.registration_number, '')
  ),
  mem_b as (
    select m.*, public.arrears_bucket(m.oldest_due, p_as_of) as bucket,
           greatest(p_as_of - m.oldest_due, 0) as days_late
    from mem m
  ),
  chr as (
    select b.choir_id, b.choir_name as name,
           sum(b.due - b.paid) as owed,
           count(*) as contributions,
           min(b.due_date) filter (where b.due_date is not null) as oldest_due
    from public.choir_contribution_balances b
    where b.choir_id = any (ids) and b.contribution_status = 'active'
      and b.currency = p_currency and b.due > b.paid
    group by b.choir_id, b.choir_name
  ),
  chr_b as (
    select c.*, public.arrears_bucket(c.oldest_due, p_as_of) as bucket,
           greatest(p_as_of - c.oldest_due, 0) as days_late
    from chr c
  ),
  buckets(bucket) as (values ('current'), ('d1_30'), ('d31_90'), ('d91'))
  select jsonb_build_object(
    'currency', p_currency,
    'as_of', p_as_of,
    'level', p_level,
    'buckets', (
      select jsonb_agg(jsonb_build_object(
        'bucket', k.bucket,
        'members', (select count(*) from mem_b where bucket = k.bucket),
        'member_amount', coalesce((select sum(owed) from mem_b where bucket = k.bucket), 0),
        'choirs', (select count(*) from chr_b where bucket = k.bucket),
        'choir_amount', coalesce((select sum(owed) from chr_b where bucket = k.bucket), 0)
      )) from buckets k),
    'members', coalesce((
      select jsonb_agg(jsonb_build_object(
        'member_id', m.member_id, 'name', m.name, 'choir', m.choir,
        'owed', m.owed, 'contributions', m.contributions,
        'oldest_due', m.oldest_due, 'days_late', m.days_late,
        'bucket', m.bucket, 'reachable', m.user_id is not null
      ) order by m.days_late desc, m.owed desc)
      from (select * from mem_b order by days_late desc, owed desc limit 1000) m
    ), '[]'::jsonb),
    'choirs', coalesce((
      select jsonb_agg(jsonb_build_object(
        'choir_id', c.choir_id, 'name', c.name, 'owed', c.owed,
        'contributions', c.contributions, 'oldest_due', c.oldest_due,
        'days_late', c.days_late, 'bucket', c.bucket
      ) order by c.days_late desc, c.owed desc) from chr_b c
    ), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

-- Tells the members and choirs in one group what they still owe. Returns how
-- many were told, how many were skipped because they were told in the last
-- 7 days, and how many cannot be told because they have no account.
create or replace function public.remind_arrears(
  p_anchor uuid, p_level text, p_currency text, p_bucket text,
  p_as_of date default current_date
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  ids uuid[];
  my_key text;
  r record;
  who uuid[];
  sent integer := 0;
  skipped integer := 0;
  unreachable integer := 0;
  text_in text;
begin
  if not public.treasury_authority(auth.uid(), p_anchor, p_level) then
    raise exception 'Not allowed to send reminders here' using errcode = '42501';
  end if;
  if p_bucket not in ('current', 'd1_30', 'd31_90', 'd91') then
    raise exception 'Unknown group' using errcode = '22023';
  end if;
  if p_bucket = 'current' then
    raise exception 'Nothing is late in this group yet' using errcode = '22023';
  end if;

  my_key := public.unit_key(p_anchor, p_level);
  if p_level = 'choir' then
    ids := array[p_anchor];
  else
    select coalesce(array_agg(c.id), '{}') into ids
    from public.choirs c
    where my_key is not null and public.unit_key(c.id, p_level) = my_key;
  end if;

  for r in
    select cm.user_id, b.choir_id,
           sum(b.due - b.paid) as owed,
           min(b.due_date) filter (where b.due_date is not null) as oldest_due
    from public.contribution_balances b
    join public.choir_members cm on cm.id = b.member_id
    where b.choir_id = any (ids) and b.contribution_status = 'active'
      and b.currency = p_currency and b.due > b.paid
    group by cm.id, cm.user_id, b.choir_id
    having public.arrears_bucket(min(b.due_date) filter (where b.due_date is not null), p_as_of) = p_bucket
  loop
    if r.user_id is null then
      unreachable := unreachable + 1;
    elsif exists (select 1 from public.arrears_reminders x
                  where x.user_id = r.user_id and x.sent_at > now() - interval '7 days') then
      skipped := skipped + 1;
    else
      text_in := 'You still owe ' || public.money_text(p_currency, r.owed)
        || ', the oldest due ' || to_char(r.oldest_due, 'DD Mon YYYY');
      perform public.notify_users(array[r.user_id], r.choir_id, 'contribution',
        'Payment reminder', text_in, null);
      insert into public.arrears_reminders (user_id, choir_id, currency, amount, bucket, sent_by)
      values (r.user_id, r.choir_id, p_currency, r.owed, p_bucket, auth.uid());
      sent := sent + 1;
    end if;
  end loop;

  for r in
    select b.choir_id,
           sum(b.due - b.paid) as owed,
           min(b.due_date) filter (where b.due_date is not null) as oldest_due
    from public.choir_contribution_balances b
    where b.choir_id = any (ids) and b.contribution_status = 'active'
      and b.currency = p_currency and b.due > b.paid
    group by b.choir_id
    having public.arrears_bucket(min(b.due_date) filter (where b.due_date is not null), p_as_of) = p_bucket
  loop
    select array_agg(u) into who
    from unnest(public.choir_audience(r.choir_id)) as u
    where public.choir_can_for(u, r.choir_id, 'manage_payments');
    if who is null then
      unreachable := unreachable + 1;
    elsif exists (select 1 from public.arrears_reminders x
                  where x.choir_id = r.choir_id and x.user_id is null
                    and x.sent_at > now() - interval '7 days') then
      skipped := skipped + 1;
    else
      perform public.notify_users(who, r.choir_id, 'contribution', 'Payment reminder',
        'Your choir still owes ' || public.money_text(p_currency, r.owed)
          || ', the oldest due ' || to_char(r.oldest_due, 'DD Mon YYYY'),
        null);
      insert into public.arrears_reminders (user_id, choir_id, currency, amount, bucket, sent_by)
      values (null, r.choir_id, p_currency, r.owed, p_bucket, auth.uid());
      sent := sent + 1;
    end if;
  end loop;

  return jsonb_build_object('sent', sent, 'skipped', skipped, 'unreachable', unreachable);
end;
$$;

revoke all on function public.arrears_bucket(date, date) from public;
revoke all on function public.arrears_report(uuid, text, text, date) from public;
revoke all on function public.remind_arrears(uuid, text, text, text, date) from public;
grant execute on function public.arrears_report(uuid, text, text, date) to authenticated;
grant execute on function public.remind_arrears(uuid, text, text, text, date) to authenticated;

notify pgrst, 'reload schema';

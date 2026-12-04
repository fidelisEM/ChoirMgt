-- 051: send a reminder to everyone who still owes on a contribution.
-- Needs migrations 037 (notifications), 045 and 046.
--
-- Each person who still owes gets a notification saying how much. For a
-- contribution asked of choirs, the people who manage payments in each choir
-- that still owes are told. Returns how many notifications were sent.

create or replace function public.send_contribution_reminders(p_contribution uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  con record;
  r record;
  sent integer := 0;
  heading text;
  who uuid[];
  tail text;
begin
  select * into con from public.contributions where id = p_contribution;
  if con.id is null then
    raise exception 'Contribution not found' using errcode = '23503';
  end if;
  if not public.contribution_authority(p_contribution) then
    raise exception 'Not allowed to send reminders for this contribution'
      using errcode = '42501';
  end if;
  if con.status <> 'active' then
    raise exception 'This contribution is cancelled' using errcode = '22023';
  end if;

  heading := 'Reminder: ' || con.title;
  tail := case when con.due_date is null then ''
               else ' (pay by ' || to_char(con.due_date, 'DD Mon YYYY') || ')' end;

  begin
    if con.target = 'members' then
      for r in
        select cm.user_id, (b.due - b.paid) as owed
        from public.contribution_balances b
        join public.choir_members cm on cm.id = b.member_id
        where b.contribution_id = p_contribution
          and b.due > b.paid
          and cm.user_id is not null
      loop
        perform public.notify_users(
          array[r.user_id], con.choir_id, 'contribution', heading,
          'You still owe ' || con.currency || ' '
            || to_char(r.owed, 'FM999G999G999G990') || tail,
          con.id
        );
        sent := sent + 1;
      end loop;
    else
      for r in
        select b.choir_id, (b.due - b.paid) as owed
        from public.choir_contribution_balances b
        where b.contribution_id = p_contribution and b.due > b.paid
      loop
        select array_agg(u) into who
        from unnest(public.choir_audience(r.choir_id)) as u
        where public.choir_can_for(u, r.choir_id, 'manage_payments');
        perform public.notify_users(
          who, r.choir_id, 'contribution', heading,
          'Your choir still owes ' || con.currency || ' '
            || to_char(r.owed, 'FM999G999G999G990') || tail,
          con.id
        );
        sent := sent + 1;
      end loop;
    end if;
  exception when undefined_function or undefined_table then
    raise exception 'Notifications are not set up yet (migration 037)'
      using errcode = '55000';
  end;

  return sent;
end;
$$;

revoke all on function public.send_contribution_reminders(uuid) from public;
grant execute on function public.send_contribution_reminders(uuid) to authenticated;

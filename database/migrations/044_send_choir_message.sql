-- 044: send an in-app message to chosen members of a choir.
-- Needs migration 037 (app_notifications and notify_users).
--
-- The caller must be allowed to send messages in that choir, and only people
-- who are members of it receive anything. Returns how many people were
-- notified.

create or replace function public.send_choir_message(
  p_choir uuid,
  p_users uuid[],
  p_subject text,
  p_body text
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  who uuid[];
begin
  if auth.uid() is null
     or not public.choir_can_for(auth.uid(), p_choir, 'send_messages') then
    raise exception 'Not allowed to send messages for this choir'
      using errcode = '42501';
  end if;

  if coalesce(trim(p_body), '') = '' then
    raise exception 'The message is empty' using errcode = '22023';
  end if;

  select coalesce(array_agg(distinct cm.user_id), '{}')
    into who
  from public.choir_members cm
  where cm.choir_id = p_choir
    and cm.user_id = any (p_users)
    and cm.user_id <> auth.uid();

  perform public.notify_users(
    who, p_choir, 'message', coalesce(trim(p_subject), ''), trim(p_body), null
  );

  return coalesce(array_length(who, 1), 0);
end;
$$;

revoke all on function public.send_choir_message(uuid, uuid[], text, text)
  from public;
grant execute on function public.send_choir_message(uuid, uuid[], text, text)
  to authenticated;

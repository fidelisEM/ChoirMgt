-- Replies on member requests: the officer's answer, the member's follow-up,
-- and the new status "responded".
--
-- A member sees only the replies on their own requests. A leader sees the
-- replies on the requests they may handle (public.can_handle_member_request,
-- 023), so welfare and prayer requests stay with the people who manage
-- members and are never visible to other members.

alter table public.member_requests
  drop constraint if exists member_requests_status_check;
alter table public.member_requests
  add constraint member_requests_status_check
  check (status in ('pending', 'in_review', 'responded', 'resolved', 'rejected'));

create table if not exists public.member_request_messages (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.member_requests(id) on delete cascade,
  sender_id uuid not null references public.users(id) on delete cascade,
  from_staff boolean not null default false,
  body text not null,
  created_at timestamptz not null default now()
);

create index if not exists member_request_messages_request_idx
  on public.member_request_messages (request_id, created_at);

alter table public.member_request_messages enable row level security;

drop policy if exists "See replies on requests you may see" on public.member_request_messages;
create policy "See replies on requests you may see" on public.member_request_messages
  for select using (
    exists (
      select 1 from public.member_requests r
      where r.id = member_request_messages.request_id
        and (r.user_id = auth.uid()
             or public.can_handle_member_request(r.choir_id, r.type))
    )
  );

-- A member follows up on their own request until it is closed; an officer
-- who may handle that kind of request answers it.
drop policy if exists "Send a reply" on public.member_request_messages;
create policy "Send a reply" on public.member_request_messages
  for insert with check (
    sender_id = auth.uid()
    and exists (
      select 1 from public.member_requests r
      where r.id = member_request_messages.request_id
        and (
          (not from_staff and r.user_id = auth.uid()
             and r.status in ('pending', 'in_review', 'responded'))
          or (from_staff and public.can_handle_member_request(r.choir_id, r.type))
        )
    )
  );

-- Keep the request's status in step with the conversation.
create or replace function public.member_request_after_reply()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.from_staff then
    update public.member_requests
    set status = case when status in ('pending', 'in_review') then 'responded' else status end,
        handled_by = new.sender_id,
        handled_at = now()
    where id = new.request_id;
  else
    update public.member_requests
    set status = case when status = 'responded' then 'pending' else status end
    where id = new.request_id;
  end if;
  return new;
end;
$$;

drop trigger if exists member_request_after_reply on public.member_request_messages;
create trigger member_request_after_reply
  after insert on public.member_request_messages
  for each row execute function public.member_request_after_reply();

notify pgrst, 'reload schema';

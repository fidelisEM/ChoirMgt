-- Phase 3: member support. Prayer intentions, welfare needs and feedback get a
-- kind (subtype), an urgent flag, an option to hide the sender's name from the
-- leaders' screens (feedback), and an officer who has taken the case. Leaders
-- also keep private notes on a case that the member never sees.

alter table public.member_requests
  add column if not exists subtype text,
  add column if not exists priority text not null default 'normal',
  add column if not exists is_anonymous boolean not null default false,
  add column if not exists assigned_to uuid references public.users(id);

alter table public.member_requests
  drop constraint if exists member_requests_priority_check;
alter table public.member_requests
  add constraint member_requests_priority_check
  check (priority in ('normal', 'urgent'));

create index if not exists member_requests_assigned_idx
  on public.member_requests (assigned_to);

-- Private notes: only the people who may handle that kind of request can read
-- or write them. A member never can, not even on their own request.
create table if not exists public.member_request_notes (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.member_requests(id) on delete cascade,
  author_id uuid not null references public.users(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now()
);

create index if not exists member_request_notes_request_idx
  on public.member_request_notes (request_id, created_at);

alter table public.member_request_notes enable row level security;

drop policy if exists "Handlers read case notes" on public.member_request_notes;
create policy "Handlers read case notes" on public.member_request_notes
  for select using (
    exists (
      select 1 from public.member_requests r
      where r.id = member_request_notes.request_id
        and r.user_id <> auth.uid()
        and public.can_handle_member_request(r.choir_id, r.type)
    )
  );

drop policy if exists "Handlers write case notes" on public.member_request_notes;
create policy "Handlers write case notes" on public.member_request_notes
  for insert with check (
    author_id = auth.uid()
    and exists (
      select 1 from public.member_requests r
      where r.id = member_request_notes.request_id
        and r.user_id <> auth.uid()
        and public.can_handle_member_request(r.choir_id, r.type)
    )
  );

-- Welfare and prayer stay with the people who manage members (023). Here that
-- is made explicit for a person's own case: nobody handles their own request.
drop policy if exists "Staff see member requests" on public.member_requests;
create policy "Staff see member requests" on public.member_requests
  for select using (
    user_id <> auth.uid()
    and public.can_handle_member_request(choir_id, type)
  );

drop policy if exists "Staff answer member requests" on public.member_requests;
create policy "Staff answer member requests" on public.member_requests
  for update using (
    user_id <> auth.uid()
    and public.can_handle_member_request(choir_id, type)
  );

notify pgrst, 'reload schema';

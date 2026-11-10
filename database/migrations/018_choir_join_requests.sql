-- Join requests: a signed-in user asks to join a choir, and the choir's admin or
-- leader approves or rejects it. Approving adds the person to choir_members from
-- the app (the same insert the "Add member" screen already does).

create table if not exists public.choir_join_requests (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid not null references public.choirs(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  message text,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'cancelled')),
  created_at timestamptz not null default now(),
  reviewed_by uuid references public.users(id) on delete set null,
  reviewed_at timestamptz
);

-- A person can have only one open request per choir.
create unique index if not exists choir_join_requests_one_pending
  on public.choir_join_requests (choir_id, user_id)
  where status = 'pending';

create index if not exists choir_join_requests_choir_status
  on public.choir_join_requests (choir_id, status);

alter table public.choir_join_requests enable row level security;

drop policy if exists "View own or managed join requests" on public.choir_join_requests;
create policy "View own or managed join requests" on public.choir_join_requests
  for select using (
    user_id = auth.uid()
    or public.is_users_table_admin()
    or exists (
      select 1 from public.choirs c
      where c.id = choir_join_requests.choir_id
        and (c.admin_id = auth.uid() or c.leader_id = auth.uid())
    )
  );

-- You can only ask for yourself, and a new request always starts as pending.
drop policy if exists "Users request to join" on public.choir_join_requests;
create policy "Users request to join" on public.choir_join_requests
  for insert with check (user_id = auth.uid() and status = 'pending');

-- Staff approve or reject.
drop policy if exists "Staff review join requests" on public.choir_join_requests;
create policy "Staff review join requests" on public.choir_join_requests
  for update using (
    public.is_users_table_admin()
    or exists (
      select 1 from public.choirs c
      where c.id = choir_join_requests.choir_id
        and (c.admin_id = auth.uid() or c.leader_id = auth.uid())
    )
  );

-- The person who asked can withdraw a request that is still pending.
drop policy if exists "Users cancel own pending request" on public.choir_join_requests;
create policy "Users cancel own pending request" on public.choir_join_requests
  for update using (user_id = auth.uid() and status = 'pending')
  with check (user_id = auth.uid() and status = 'cancelled');

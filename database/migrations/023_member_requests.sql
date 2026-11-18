-- Requests members send to their choir's leaders: a wrong payment or
-- attendance record, a profile detail they cannot change themselves, and
-- (later) prayer intentions, welfare needs and feedback.
--
-- A member sees and creates only their own. The people who may act on a
-- request are the ones who manage that kind of record (public.choir_can, 022).
create table if not exists public.member_requests (
  id uuid primary key default gen_random_uuid(),
  choir_id uuid references public.choirs(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  type text not null check (type in (
    'profile_correction', 'payment_correction', 'attendance_correction',
    'prayer', 'welfare', 'feedback'
  )),
  subject text not null default '',
  message text not null default '',
  -- The payment or attendance record the request is about, when there is one.
  ref_id uuid,
  status text not null default 'pending'
    check (status in ('pending', 'in_review', 'resolved', 'rejected')),
  response text,
  created_at timestamptz not null default now(),
  handled_by uuid references public.users(id),
  handled_at timestamptz
);

create index if not exists member_requests_choir_status_idx
  on public.member_requests (choir_id, status);
create index if not exists member_requests_user_idx
  on public.member_requests (user_id);

alter table public.member_requests enable row level security;

drop policy if exists "Members send their own requests" on public.member_requests;
create policy "Members send their own requests" on public.member_requests
  for insert with check (user_id = auth.uid() and status = 'pending');

drop policy if exists "Members see their own requests" on public.member_requests;
create policy "Members see their own requests" on public.member_requests
  for select using (user_id = auth.uid());

-- Who handles what: profile corrections by whoever manages members, payment
-- corrections by whoever manages payments, attendance corrections by whoever
-- takes attendance. Welfare, prayer and feedback by whoever manages members.
create or replace function public.can_handle_member_request(p_choir uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case p_type
    when 'payment_correction' then public.choir_can(p_choir, 'manage_payments')
    when 'attendance_correction' then public.choir_can(p_choir, 'take_attendance')
    else public.choir_can(p_choir, 'manage_members')
  end;
$$;

revoke all on function public.can_handle_member_request(uuid, text) from public;
grant execute on function public.can_handle_member_request(uuid, text) to authenticated;

drop policy if exists "Staff see member requests" on public.member_requests;
create policy "Staff see member requests" on public.member_requests
  for select using (public.can_handle_member_request(choir_id, type));

drop policy if exists "Staff answer member requests" on public.member_requests;
create policy "Staff answer member requests" on public.member_requests
  for update using (public.can_handle_member_request(choir_id, type));

notify pgrst, 'reload schema';

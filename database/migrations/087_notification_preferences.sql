-- 087: People choose which kinds of in-app notification they receive.
-- Needs migration 037 (app_notifications, notify_users) and 084. Run it
-- BEFORE deploying the app that uses it. Nobody's existing notifications or
-- settings change; everyone keeps receiving everything until they switch a
-- category off.
--
-- Every in-app notification is written through notify_users(), so the choice
-- is applied there, in one place: a person who switched a category off is
-- simply not given those notifications. Notifications about you and your
-- membership (join requests and decisions, member requests, role changes,
-- choir requests) are essential and cannot be switched off.
--
-- Categories a person can switch off: events, payments, messages,
-- community, projects.

create table if not exists public.notification_preferences (
  user_id uuid not null references public.users(id) on delete cascade,
  category text not null check (category in ('events', 'payments', 'messages', 'community', 'projects')),
  enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  primary key (user_id, category)
);

alter table public.notification_preferences enable row level security;

drop policy if exists "See own notification preferences" on public.notification_preferences;
create policy "See own notification preferences" on public.notification_preferences
  for select to authenticated using (user_id = auth.uid());
drop policy if exists "Add own notification preferences" on public.notification_preferences;
create policy "Add own notification preferences" on public.notification_preferences
  for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "Change own notification preferences" on public.notification_preferences;
create policy "Change own notification preferences" on public.notification_preferences
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "Remove own notification preferences" on public.notification_preferences;
create policy "Remove own notification preferences" on public.notification_preferences
  for delete to authenticated using (user_id = auth.uid());

-- Which category a kind of notification belongs to; null means essential.
create or replace function public.notification_category(p_kind text)
returns text
language sql
immutable
as $$
  select case
    when p_kind in ('event', 'event_cancelled', 'event_changed', 'programme') then 'events'
    when p_kind in ('contribution', 'contribution_asked', 'payment_recorded', 'payment_reversed',
                    'receipt_issued', 'payment_claim', 'claim_rejected') then 'payments'
    when p_kind in ('message', 'community_announcement') then 'messages'
    when p_kind in ('community_comment', 'community_reply', 'community_reaction') then 'community'
    when p_kind like 'project\_%' then 'projects'
    else null
  end;
$$;

create or replace function public.notify_users(
  p_users uuid[], p_choir uuid, p_kind text, p_title text, p_body text, p_ref uuid
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.app_notifications (user_id, choir_id, kind, title, body, ref_id)
  select distinct u, p_choir, p_kind, p_title, p_body, p_ref
  from unnest(p_users) as u
  where u is not null
    and not exists (
      select 1 from public.notification_preferences np
      where np.user_id = u
        and np.category = public.notification_category(p_kind)
        and not np.enabled
    );
$$;

revoke all on function public.notify_users(uuid[], uuid, text, text, text, uuid) from public;
grant execute on function public.notification_category(text) to authenticated;

notify pgrst, 'reload schema';

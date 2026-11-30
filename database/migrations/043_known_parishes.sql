-- Parishes the app learns.
--
-- Built-in parish lists cover only a few dioceses. Whenever a choir is
-- registered (or its parish changed) with a parish, that parish is
-- remembered here under its country and diocese, and offered to the next choir
-- from the same diocese. Only choirs that administrators registered feed the
-- list, so it stays tidy. Nobody can write to it directly.

create table if not exists public.church_parishes (
  id uuid primary key default gen_random_uuid(),
  country text not null,
  diocese text not null,
  name text not null,
  created_at timestamptz not null default now()
);

create unique index if not exists church_parishes_unique_idx
  on public.church_parishes (lower(country), lower(diocese), lower(name));

alter table public.church_parishes enable row level security;

drop policy if exists "Read known parishes" on public.church_parishes;
create policy "Read known parishes" on public.church_parishes
  for select to authenticated using (true);

-- The choir form shows these notices in place of a parish list; they must
-- never be saved as if they were parishes.
create or replace function public.is_parish_notice(p text)
returns boolean
language sql
immutable
as $$
  select p like 'Parish data for this diocese%'
      or p like 'Please select "Enter a custom Diocese"%'
      or p like 'Or contact support to request parish data%';
$$;

create or replace function public.remember_parish()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(btrim(new.country), '') <> ''
     and coalesce(btrim(new.diocese), '') <> ''
     and coalesce(btrim(new.parish), '') <> ''
     and not public.is_parish_notice(btrim(new.parish)) then
    insert into public.church_parishes (country, diocese, name)
    values (btrim(new.country), btrim(new.diocese), btrim(new.parish))
    on conflict do nothing;
  end if;
  return new;
end;
$$;

drop trigger if exists choirs_remember_parish on public.choirs;
create trigger choirs_remember_parish
  after insert or update of country, diocese, parish on public.choirs
  for each row execute function public.remember_parish();

-- Start with the parishes of the choirs already registered.
insert into public.church_parishes (country, diocese, name)
select distinct btrim(country), btrim(diocese), btrim(parish)
from public.choirs
where coalesce(btrim(country), '') <> ''
  and coalesce(btrim(diocese), '') <> ''
  and coalesce(btrim(parish), '') <> ''
  and not public.is_parish_notice(btrim(parish))
on conflict do nothing;

notify pgrst, 'reload schema';

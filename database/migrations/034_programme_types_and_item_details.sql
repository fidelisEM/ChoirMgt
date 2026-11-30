-- A service programme has a type (Sunday Mass, Wedding...), and each part of
-- it keeps the composer and key of the song chosen for it.
alter table public.service_programmes
  add column if not exists service_type text not null default 'sunday_mass';

alter table public.programme_items
  add column if not exists composer text not null default '',
  add column if not exists musical_key text not null default '';

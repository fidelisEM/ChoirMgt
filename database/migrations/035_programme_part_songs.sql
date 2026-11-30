-- A part of a programme can have more than one song. The songs are kept as a
-- list on the part; the old single-song columns still hold the first one.
alter table public.programme_items
  add column if not exists songs jsonb not null default '[]'::jsonb;

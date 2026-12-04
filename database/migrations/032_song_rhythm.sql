-- The time signature of a song in the choir's own list (2/4, 3/8...).
alter table public.choir_songs
  add column if not exists rhythm text not null default '';

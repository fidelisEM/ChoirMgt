-- Each song in a choir's own list gets a number (shown as KTB-001) and can be
-- archived instead of deleted.
alter table public.choir_songs
  add column if not exists song_no integer,
  add column if not exists archived boolean not null default false;

-- Number the songs already there, oldest first.
with numbered as (
  select id, row_number() over (partition by choir_id order by created_at, id) as n
  from public.choir_songs
  where song_no is null
)
update public.choir_songs s
set song_no = numbered.n
from numbered
where s.id = numbered.id;

create or replace function public.assign_song_no()
returns trigger
language plpgsql
as $$
begin
  if new.song_no is null then
    select coalesce(max(song_no), 0) + 1 into new.song_no
    from public.choir_songs
    where choir_id = new.choir_id;
  end if;
  return new;
end;
$$;

drop trigger if exists choir_songs_assign_no on public.choir_songs;
create trigger choir_songs_assign_no
  before insert on public.choir_songs
  for each row execute function public.assign_song_no();

create unique index if not exists choir_songs_no_idx
  on public.choir_songs (choir_id, song_no);

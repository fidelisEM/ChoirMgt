-- A choir's member count, kept right by the database.
--
-- choirs.member_count was only ever filled in by the sample data, so every
-- choir listed "0 members" however many people had joined. From here it is
-- recounted whenever someone is added to a choir, removed, or moved.

-- Fix the numbers that are already there.
update public.choirs c
set member_count = (
  select count(*) from public.choir_members m where m.choir_id = c.id
);

create or replace function public.sync_choir_member_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op in ('INSERT', 'UPDATE') then
    update public.choirs c
    set member_count = (
      select count(*) from public.choir_members m where m.choir_id = c.id
    )
    where c.id = new.choir_id;
  end if;
  if tg_op = 'DELETE'
     or (tg_op = 'UPDATE' and old.choir_id is distinct from new.choir_id) then
    update public.choirs c
    set member_count = (
      select count(*) from public.choir_members m where m.choir_id = c.id
    )
    where c.id = old.choir_id;
  end if;
  return null;
end;
$$;

drop trigger if exists choir_members_sync_count on public.choir_members;
create trigger choir_members_sync_count
  after insert or delete or update of choir_id on public.choir_members
  for each row execute function public.sync_choir_member_count();

notify pgrst, 'reload schema';

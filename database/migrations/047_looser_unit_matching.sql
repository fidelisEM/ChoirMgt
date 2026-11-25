-- 047: match places more loosely when grouping choirs into parish, decania,
-- jimbo and taifa units. Replaces unit_key from migration 046.
--
-- Two choirs are in the same unit when their place names are the same after
-- ignoring capital letters, extra spaces and punctuation ("St. Mary's  Parish"
-- and "st marys parish" still differ, but "St. Mary" and "st  mary" now match).
-- A part that is empty still means the choir belongs to no unit at that level.

create or replace function public.norm_place(p text)
returns text
language sql
immutable
as $$
  select trim(regexp_replace(lower(coalesce(p, '')), '[^[:alnum:]]+', ' ', 'g'));
$$;

create or replace function public.unit_key(p_choir uuid, p_level text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case p_level
    when 'choir' then 'choir:' || c.id::text
    when 'parish' then
      case when k.country <> '' and k.diocese <> '' and k.parish <> ''
        then 'parish:' || k.country || '|' || k.diocese || '|' || k.parish end
    when 'decania' then
      case when k.country <> '' and k.diocese <> '' and k.decania <> ''
        then 'decania:' || k.country || '|' || k.diocese || '|' || k.decania end
    when 'diocese' then
      case when k.country <> '' and k.diocese <> ''
        then 'diocese:' || k.country || '|' || k.diocese end
    when 'national' then
      case when k.country <> '' then 'national:' || k.country end
  end
  from public.choirs c
  cross join lateral (
    select public.norm_place(c.country) as country,
           public.norm_place(c.diocese) as diocese,
           public.norm_place(c.decania) as decania,
           public.norm_place(c.parish) as parish
  ) k
  where c.id = p_choir;
$$;

grant execute on function public.norm_place(text) to authenticated;

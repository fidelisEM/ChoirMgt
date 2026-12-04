-- 048: for global admins, list the choirs that are NOT inside a unit, with the
-- place names stored for them, so it is clear why a choir was left out.
-- Needs migrations 046 and 047.

create or replace function public.scope_excluded_choirs(p_anchor uuid, p_level text)
returns table (
  id uuid, name text, country text, diocese text, decania text, parish text
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not exists (
    select 1 from public.users u
    where u.id = auth.uid() and u.role in ('admin', 'superAdmin')
  ) then
    raise exception 'Only an admin can see this' using errcode = '42501';
  end if;
  return query
    select c.id, c.name::text, c.country::text, c.diocese::text,
           c.decania::text, c.parish::text
    from public.choirs c
    where public.unit_key(c.id, p_level) is distinct from public.unit_key(p_anchor, p_level)
    order by c.name
    limit 300;
end;
$$;

revoke all on function public.scope_excluded_choirs(uuid, text) from public;
grant execute on function public.scope_excluded_choirs(uuid, text) to authenticated;

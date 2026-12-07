-- 095: The member history also records level changes, and who added or removed
-- a member.
-- Needs migration 078. Safe to run again. Nothing already recorded changes,
-- and what happened before this was not recorded cannot be filled in.
--
-- Level is what makes a treasurer a parish or national treasurer, so without it
-- an appointment could not be traced.

create or replace function public.audit_member_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  why text := nullif(btrim(coalesce(current_setting('app.change_reason', true), '')), '');
  o jsonb := coalesce(old.metadata::jsonb, '{}'::jsonb);
  n jsonb := coalesce(new.metadata::jsonb, '{}'::jsonb);
begin
  if new.status::text is distinct from old.status::text then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'status', old.status::text, new.status::text, why);
  end if;
  if new.role::text is distinct from old.role::text then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'role', old.role::text, new.role::text, why);
  end if;
  if new.level::text is distinct from old.level::text then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'level', old.level::text, new.level::text, why);
  end if;
  if new.registration_number is distinct from old.registration_number then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'member_id', old.registration_number, new.registration_number, why);
  end if;
  if (n -> 'voice_part') is distinct from (o -> 'voice_part') then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'voice_part', o ->> 'voice_part', n ->> 'voice_part', why);
  end if;
  if (n -> 'extra_roles') is distinct from (o -> 'extra_roles') then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'extra_roles', (o -> 'extra_roles')::text, (n -> 'extra_roles')::text, why);
  end if;
  if (n -> 'position') is distinct from (o -> 'position') then
    insert into public.choir_member_audit (choir_id, member_id, changed_by, field, old_value, new_value, reason)
    values (new.choir_id, new.id, auth.uid(), 'position', o ->> 'position', n ->> 'position', why);
  end if;
  return new;
end;
$$;

create or replace function public.audit_member_added_or_removed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.choir_members%rowtype;
  what text;
begin
  if tg_op = 'DELETE' then
    m := old;
  else
    m := new;
  end if;
  what := concat_ws(', ',
    'role ' || m.role::text,
    'level ' || m.level::text,
    'position ' || nullif(m.metadata::jsonb ->> 'position', ''));
  insert into public.choir_member_audit
    (choir_id, member_id, changed_by, field, old_value, new_value)
  values (
    m.choir_id, m.id, auth.uid(),
    case when tg_op = 'DELETE' then 'removed' else 'added' end,
    case when tg_op = 'DELETE' then what end,
    case when tg_op = 'INSERT' then what end);
  return null;
end;
$$;
revoke all on function public.audit_member_added_or_removed() from public, anon, authenticated;

drop trigger if exists choir_members_audit_added_removed on public.choir_members;
create trigger choir_members_audit_added_removed
  after insert or delete on public.choir_members
  for each row execute function public.audit_member_added_or_removed();

notify pgrst, 'reload schema';

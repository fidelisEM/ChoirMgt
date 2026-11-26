-- 049: make each choir's admin and leader a member of it.
--
-- Choirs made with the Create choir form had their admin and leader recorded
-- on the choir but never added to its members, so they were missing from
-- member lists, attendance and contributions. This adds the missing member
-- rows. Anyone who is already a member is left alone, and nobody is added
-- twice. The member ID is issued by the existing trigger when the choir has
-- an acronym and code; otherwise a temporary unique number is used until it
-- does.

insert into public.choir_members (user_id, choir_id, registration_number, status, role, level)
select
  w.user_id,
  w.choir_id,
  'M-' || substr(md5(random()::text || w.user_id::text || w.choir_id::text), 1, 10),
  'active',
  w.role,
  'choir'
from (
  select c.admin_id as user_id, c.id as choir_id, 'admin'::text as role
  from public.choirs c
  where c.admin_id is not null
  union
  select c.leader_id, c.id, 'leader'
  from public.choirs c
  where c.leader_id is not null
    and c.leader_id is distinct from c.admin_id
) w
where exists (select 1 from public.users u where u.id = w.user_id)
  and not exists (
    select 1 from public.choir_members m
    where m.user_id = w.user_id and m.choir_id = w.choir_id
  );

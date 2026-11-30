-- The seven accounts that were created without a name.
-- Step 1: look for a real name anywhere the database kept one. Run this and
-- read the result; nothing here changes data.
select
  u.email,
  u.full_name                         as profile_name,
  a.raw_user_meta_data                as sign_up_data,
  a.raw_user_meta_data ->> 'full_name'    as meta_full_name,
  a.raw_user_meta_data ->> 'name'         as meta_name,
  a.raw_user_meta_data ->> 'display_name' as meta_display_name
from public.users u
left join auth.users a on a.id = u.id
where u.email in (
  'emily@gmail.com', 'agness@gmail.com', 'momburifidelis@gmail.com',
  'd@gmail.com', 'itintern@honeyguide.org', 'neemachase@gmail.com',
  'florida@gmail.com'
);

-- Step 2: only for a name that step 1 actually showed, or one the person
-- confirmed themselves. Put the verified name in place of each 'Verified name'
-- and delete the lines you have no name for.
--
-- update public.users u
-- set full_name = v.name
-- from (values
--   ('agness@gmail.com',  'Verified name'),
--   ('neemachase@gmail.com', 'Verified name')
-- ) as v(email, name)
-- where u.email = v.email and coalesce(u.full_name, '') = '';

-- One-off repair for innovatefidelis@gmail.com.
--
-- The auth account was recreated, so auth.users.id (new) no longer matches the
-- old public.users.id. RLS helpers such as is_users_table_admin() compare
-- auth.uid() with public.users.id, so this superAdmin was treated as a normal
-- user and payment inserts failed with 42501.
--
-- Moves the profile and every reference (choirs.admin_id, choirs.leader_id,
-- choir_members.user_id) from the old ID to the login ID, in one transaction.
-- Run once in the Supabase SQL editor. Row counts are checked at the end and
-- the script aborts (rolling everything back) if anything is off.

BEGIN;

DO $$
DECLARE
  old_id uuid := '5492b90e-9a7d-4495-af10-f790659d7852';
  new_id uuid := '06e427d4-9ebd-41e2-9fa4-d9fcc5b0e6e4';
  mail   text := 'innovatefidelis@gmail.com';
  n bigint;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = new_id AND email = mail) THEN
    RAISE EXCEPTION 'auth user % / % not found; nothing changed', new_id, mail;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = old_id AND email = mail) THEN
    RAISE EXCEPTION 'public.users row % not found (already repaired?)', old_id;
  END IF;
  IF EXISTS (SELECT 1 FROM public.users WHERE id = new_id) THEN
    RAISE EXCEPTION 'public.users already has a row for %', new_id;
  END IF;

  -- 1. Copy the profile under the new ID (temporary email avoids a unique clash).
  CREATE TEMP TABLE _profile ON COMMIT DROP AS
    SELECT * FROM public.users WHERE id = old_id;
  UPDATE _profile SET id = new_id, email = email || '.migrating';
  INSERT INTO public.users SELECT * FROM _profile;

  -- 2. Repoint references.
  UPDATE public.choirs        SET admin_id  = new_id WHERE admin_id  = old_id;
  UPDATE public.choirs        SET leader_id = new_id WHERE leader_id = old_id;
  UPDATE public.choir_members SET user_id   = new_id WHERE user_id   = old_id;

  -- 3. Drop the old profile and restore the real email on the new one.
  DELETE FROM public.users WHERE id = old_id;
  UPDATE public.users SET email = mail WHERE id = new_id;

  -- 4. Verify nothing still points at the old ID.
  SELECT (SELECT count(*) FROM public.choirs WHERE admin_id = old_id OR leader_id = old_id)
       + (SELECT count(*) FROM public.choir_members WHERE user_id = old_id)
       + (SELECT count(*) FROM public.users WHERE id = old_id)
    INTO n;
  IF n <> 0 THEN
    RAISE EXCEPTION 'old ID still referenced in % rows; rolled back', n;
  END IF;
END $$;

COMMIT;

-- Check afterwards: should return one row, role superAdmin.
SELECT id, email, role FROM public.users WHERE email = 'innovatefidelis@gmail.com';

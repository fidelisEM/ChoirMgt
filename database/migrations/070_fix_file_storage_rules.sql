-- 070: fixes the rules for the two private file folders added in 058/061/068.
-- Needs migrations 058, 061 and 068.
--
-- Found when a member tried to attach a picture to a payment report:
--   1. A member could not add a picture. The storage service reads a file back
--      when it saves it, and the read rule only allowed treasurers (and the
--      picture's own report, which does not exist yet at that moment), so the
--      save was refused. A person can now always read the files they added
--      themselves, and treasurers still read all of their choir's.
--   2. The rules turned the first folder name into a choir id for EVERY file
--      in storage, so a file in some other folder could in principle make a
--      read of it fail. Each rule now looks at the folder only after checking
--      which bucket the file is in (CASE guarantees that order).
-- The app no longer asks storage to replace an existing file, which would need
-- a third rule nobody should have.

do $$
begin
  -- ------------------------------------------------- receipt files (expenses)
  drop policy if exists "expense receipts add" on storage.objects;
  create policy "expense receipts add" on storage.objects
    for insert to authenticated
    with check (
      case when bucket_id = 'expense-receipts' then
        public.payment_authority(((storage.foldername(name))[1])::uuid)
        or public.treasury_reaches_choir(((storage.foldername(name))[1])::uuid)
      else false end
    );

  drop policy if exists "expense receipts read" on storage.objects;
  create policy "expense receipts read" on storage.objects
    for select to authenticated
    using (
      case when bucket_id = 'expense-receipts' then
        public.payment_authority(((storage.foldername(name))[1])::uuid)
        or public.treasury_reaches_choir(((storage.foldername(name))[1])::uuid)
      else false end
    );
exception when others then
  raise notice 'Could not update the expense receipt file rules: %', sqlerrm;
end $$;

do $$
begin
  -- ----------------------------------------------- payment proofs (members)
  drop policy if exists "payment proofs add" on storage.objects;
  create policy "payment proofs add" on storage.objects
    for insert to authenticated
    with check (
      case when bucket_id = 'payment-proofs' then
        exists (
          select 1 from public.choir_members cm
          where cm.user_id = auth.uid()
            and cm.choir_id::text = (storage.foldername(name))[1]
        )
      else false end
    );

  drop policy if exists "payment proofs read" on storage.objects;
  begin
    create policy "payment proofs read" on storage.objects
      for select to authenticated
      using (
        case when bucket_id = 'payment-proofs' then
          owner_id = auth.uid()::text
          or exists (
            select 1 from public.payment_claims pc
            where pc.proof_path = name and pc.user_id = auth.uid()
          )
          or public.payment_authority(((storage.foldername(name))[1])::uuid)
          or public.treasury_reaches_choir(((storage.foldername(name))[1])::uuid)
        else false end
      );
  exception when undefined_column then
    -- An older storage schema keeps the uploader in "owner".
    create policy "payment proofs read" on storage.objects
      for select to authenticated
      using (
        case when bucket_id = 'payment-proofs' then
          owner = auth.uid()
          or exists (
            select 1 from public.payment_claims pc
            where pc.proof_path = name and pc.user_id = auth.uid()
          )
          or public.payment_authority(((storage.foldername(name))[1])::uuid)
          or public.treasury_reaches_choir(((storage.foldername(name))[1])::uuid)
        else false end
      );
  end;
exception when others then
  raise notice 'Could not update the payment proof file rules: %', sqlerrm;
end $$;

notify pgrst, 'reload schema';

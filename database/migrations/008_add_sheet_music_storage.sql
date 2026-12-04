-- Sheet-music library storage.
-- Run this migration in the Supabase SQL editor before releasing the PDF
-- upload feature. Files are public to allow library viewing/downloading;
-- only authenticated users may write into their own folder.

INSERT INTO storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
VALUES (
  'sheet-music',
  'sheet-music',
  true,
  10485760,
  ARRAY['application/pdf']
)
ON CONFLICT (id) DO UPDATE
SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "Public can read sheet music" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can upload own sheet music" ON storage.objects;
DROP POLICY IF EXISTS "Users can update own sheet music" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete own sheet music" ON storage.objects;

CREATE POLICY "Public can read sheet music"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'sheet-music');

CREATE POLICY "Authenticated users can upload own sheet music"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'sheet-music'
  AND owner = auth.uid()
);

CREATE POLICY "Users can update own sheet music"
ON storage.objects
FOR UPDATE
TO authenticated
USING (bucket_id = 'sheet-music' AND owner = auth.uid())
WITH CHECK (bucket_id = 'sheet-music' AND owner = auth.uid());

CREATE POLICY "Users can delete own sheet music"
ON storage.objects
FOR DELETE
TO authenticated
USING (bucket_id = 'sheet-music' AND owner = auth.uid());

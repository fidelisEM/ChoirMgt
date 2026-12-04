-- Adds MIDI file support to the music library and makes sure the music
-- table always generates a real UUID for `id` when one isn't supplied.
--
-- Context: the old background sync's fallback data used client-generated
-- string IDs like "swh_pw_001", which Postgres rejected with
-- "invalid input syntax for type uuid" on every insert. The application
-- code has been changed to never send a client-generated id for
-- web-sourced music (MusicService.addMusic already omits `id` from the
-- payload when it's empty) -- this migration makes sure the column itself
-- has a safe default so that omission actually produces a valid row.
--
-- Run this in the Supabase SQL editor (or via `supabase db push`) after
-- migration 008.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

ALTER TABLE music
  ADD COLUMN IF NOT EXISTS midi_url text;

ALTER TABLE music
  ALTER COLUMN id SET DEFAULT gen_random_uuid();

-- The sheet-music bucket (created in migration 008) only allowed PDFs.
-- MIDI files downloaded via the web-search "Download & Save" flow need to
-- be uploadable to the same bucket.
UPDATE storage.buckets
SET allowed_mime_types = ARRAY['application/pdf', 'audio/midi', 'audio/x-midi']
WHERE id = 'sheet-music';

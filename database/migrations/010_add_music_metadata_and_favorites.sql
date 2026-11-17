-- Adds the song metadata and favorites fields the redesigned Music Library
-- page needs (musical key, tempo, season, voice part, a distinct author
-- field from composer, and a real persisted favorite flag -- previously
-- "favorite" was just a UI snackbar with no backing column).

ALTER TABLE music
  ADD COLUMN IF NOT EXISTS musical_key text,
  ADD COLUMN IF NOT EXISTS tempo integer,
  ADD COLUMN IF NOT EXISTS season text,
  ADD COLUMN IF NOT EXISTS voice_part text,
  ADD COLUMN IF NOT EXISTS author text,
  ADD COLUMN IF NOT EXISTS is_favorite boolean NOT NULL DEFAULT false;

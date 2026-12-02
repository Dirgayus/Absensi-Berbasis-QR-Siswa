-- Run in the Supabase SQL Editor.
-- The existing sessions table has an update trigger that writes updated_at.
ALTER TABLE absensi_qr.sessions
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

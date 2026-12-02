-- Run once in the Supabase SQL Editor for the live schema.
ALTER TABLE absensi_qr.students
  ADD COLUMN IF NOT EXISTS parent_name TEXT,
  ADD COLUMN IF NOT EXISTS parent_phone TEXT;

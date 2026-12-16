-- Run in the Supabase SQL Editor after reviewing the target project.
-- Adds only optional columns and a non-cascading teacher relation.
BEGIN;

ALTER TABLE absensi_qr.classes
  ADD COLUMN IF NOT EXISTS homeroom_teacher_id BIGINT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'fk_classes_homeroom_teacher'
      AND conrelid = 'absensi_qr.classes'::regclass
  ) THEN
    ALTER TABLE absensi_qr.classes
      ADD CONSTRAINT fk_classes_homeroom_teacher
      FOREIGN KEY (homeroom_teacher_id)
      REFERENCES absensi_qr.teachers(id)
      ON DELETE SET NULL;
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_classes_homeroom_teacher
  ON absensi_qr.classes(homeroom_teacher_id);

ALTER TABLE absensi_qr.students
  ADD COLUMN IF NOT EXISTS gender VARCHAR(20),
  ADD COLUMN IF NOT EXISTS birth_place TEXT,
  ADD COLUMN IF NOT EXISTS birth_date DATE,
  ADD COLUMN IF NOT EXISTS address TEXT,
  ADD COLUMN IF NOT EXISTS phone VARCHAR(50),
  ADD COLUMN IF NOT EXISTS email VARCHAR(150);

COMMIT;

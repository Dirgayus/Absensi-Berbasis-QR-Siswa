-- Run manually in the Supabase SQL Editor after migrate_class_hierarchy.sql.
-- Replaces the legacy global class-name uniqueness rule with the scoped
-- major/year rule used by the class hierarchy.
BEGIN;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_indexes
    WHERE schemaname = 'absensi_qr'
      AND tablename = 'classes'
      AND indexname = 'uq_active_classes_major_year_name'
      AND indexdef ILIKE '%major_id%'
      AND indexdef ILIKE '%academic_year_id%'
      AND indexdef ILIKE '%lower%'
      AND indexdef ILIKE '%name%'
      AND indexdef ILIKE '%is_active%'
  ) THEN
    RAISE EXCEPTION
      'Expected scoped unique index uq_active_classes_major_year_name is missing; run migrate_class_hierarchy.sql first.';
  END IF;
END $$;

ALTER TABLE absensi_qr.classes
  DROP CONSTRAINT IF EXISTS classes_name_academic_year_id_key;

DROP INDEX IF EXISTS absensi_qr.classes_name_academic_year_id_key;

COMMIT;

SELECT indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'absensi_qr'
  AND tablename = 'classes'
  AND indexname IN (
    'classes_name_academic_year_id_key',
    'uq_active_classes_major_year_name'
  )
ORDER BY indexname;

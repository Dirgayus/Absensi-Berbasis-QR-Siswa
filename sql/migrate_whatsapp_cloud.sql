-- WhatsApp Cloud API support: explicit consent, durable template payloads,
-- delivery status tracking, and one notification per attendance.
-- Review and run manually in Supabase SQL Editor; this is never run by the API.
BEGIN;

ALTER TABLE absensi_qr.students
  ADD COLUMN IF NOT EXISTS parent_whatsapp_opt_in BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE absensi_qr.whatsapp_notifications
  ADD COLUMN IF NOT EXISTS template_parameters JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS attempt_count SMALLINT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS last_attempt_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS delivered_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP;

DO $$
BEGIN
  IF EXISTS (
    SELECT attendance_id
    FROM absensi_qr.whatsapp_notifications
    WHERE attendance_id IS NOT NULL
    GROUP BY attendance_id
    HAVING COUNT(*) > 1
  ) THEN
    RAISE EXCEPTION
      'Duplicate WhatsApp notifications exist for an attendance; reconcile them before applying this migration';
  END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS uq_whatsapp_notifications_attendance_id
  ON absensi_qr.whatsapp_notifications (attendance_id)
  WHERE attendance_id IS NOT NULL;

ALTER TABLE absensi_qr.whatsapp_notifications
  DROP CONSTRAINT IF EXISTS whatsapp_notifications_status_check;

ALTER TABLE absensi_qr.whatsapp_notifications
  ADD CONSTRAINT whatsapp_notifications_status_check
  CHECK (status IN ('pending', 'sending', 'sent', 'delivered', 'failed'));

COMMIT;

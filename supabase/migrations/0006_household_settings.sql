-- ==============================================================================
-- MultiSynk: configurações da casa compartilhadas (ex.: % da sobra a guardar) — v15
-- Run on the Supabase SQL Editor AFTER 0005_fiorino_pending.sql.
-- ==============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS household_settings (
  household_id    uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  key             text NOT NULL,
  reserve_percent real NOT NULL DEFAULT 0.30,
  updated_at      bigint NOT NULL DEFAULT 0,
  deleted         boolean NOT NULL DEFAULT false,
  updated_by      uuid,
  sync_seq        bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, key)
);

ALTER TABLE household_settings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "household access" ON household_settings;
CREATE POLICY "household access" ON household_settings FOR ALL
  USING (is_member(household_id)) WITH CHECK (is_member(household_id));
DROP TRIGGER IF EXISTS sync_guard ON household_settings;
CREATE TRIGGER sync_guard BEFORE INSERT OR UPDATE ON household_settings
  FOR EACH ROW EXECUTE FUNCTION sync_row_guard();
CREATE INDEX IF NOT EXISTS idx_household_settings_sync ON household_settings (household_id, sync_seq);

COMMIT;

-- ==============================================================================
-- MultiSynk: eventos semanais fixos no planejamento da semana — schema local v17
-- Run on the Supabase SQL Editor AFTER 0007_week_and_savings.sql.
-- ==============================================================================

BEGIN;

ALTER TABLE week_items ADD COLUMN IF NOT EXISTS weekly     integer NOT NULL DEFAULT 0;
ALTER TABLE week_items ADD COLUMN IF NOT EXISTS until      text;
ALTER TABLE week_items ADD COLUMN IF NOT EXISTS done_dates text;
ALTER TABLE week_items ADD COLUMN IF NOT EXISTS skip_dates text;

COMMIT;

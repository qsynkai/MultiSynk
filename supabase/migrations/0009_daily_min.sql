-- ==============================================================================
-- MultiSynk: ganho mínimo do casal por dia (seg–sáb), usado na análise do mês — v18
-- Run on the Supabase SQL Editor AFTER 0008_week_recurring.sql.
-- ==============================================================================

BEGIN;
ALTER TABLE household_settings ADD COLUMN IF NOT EXISTS daily_min real NOT NULL DEFAULT 0;
COMMIT;

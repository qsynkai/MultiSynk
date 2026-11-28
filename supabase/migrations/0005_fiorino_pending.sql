-- ==============================================================================
-- MultiSynk: Fiorino — parte do ganho a prazo (ex.: Lalamove) — schema local v14
-- Run on the Supabase SQL Editor AFTER 0004_store.sql.
-- ==============================================================================

BEGIN;

ALTER TABLE fiorino_entries ADD COLUMN IF NOT EXISTS pending_amount real NOT NULL DEFAULT 0;
ALTER TABLE fiorino_entries ADD COLUMN IF NOT EXISTS pending_source text;
ALTER TABLE fiorino_entries ADD COLUMN IF NOT EXISTS available_on   text;
ALTER TABLE fiorino_entries ADD COLUMN IF NOT EXISTS received_at    text;

COMMIT;

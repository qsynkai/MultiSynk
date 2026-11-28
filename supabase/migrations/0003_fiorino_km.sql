-- ==============================================================================
-- MultiSynk: Fiorino — km rodados e combustível por dia (schema local v12)
-- Run this on the Supabase SQL Editor AFTER 0002_schema_v11_sync.sql.
-- Until it runs, the app keeps working; km/consumo just stay on each phone.
-- ==============================================================================

BEGIN;

ALTER TABLE fiorino_entries ADD COLUMN IF NOT EXISTS km         real;
ALTER TABLE fiorino_entries ADD COLUMN IF NOT EXISTS fuel_spent real;

ALTER TABLE fiorino_config  ADD COLUMN IF NOT EXISTS km_per_liter real NOT NULL DEFAULT 10.0;
ALTER TABLE fiorino_config  ADD COLUMN IF NOT EXISTS fuel_price   real NOT NULL DEFAULT 6.20;

COMMIT;

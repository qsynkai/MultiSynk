-- ==============================================================================
-- MultiSynk: planejamento da semana + transferências para a caixinha — v16
-- Run on the Supabase SQL Editor AFTER 0006_household_settings.sql.
-- ==============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS week_items (
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  id           text NOT NULL,
  date         text NOT NULL,
  title        text NOT NULL,
  kind         text NOT NULL DEFAULT 'tarefa',
  time         text,
  notes        text,
  done         integer NOT NULL DEFAULT 0,
  created_by   text,
  created_at   text NOT NULL,
  updated_at   bigint NOT NULL DEFAULT 0,
  deleted      boolean NOT NULL DEFAULT false,
  updated_by   uuid,
  sync_seq     bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, id)
);

CREATE TABLE IF NOT EXISTS savings_transfers (
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  id           text NOT NULL,
  date         text NOT NULL,
  amount       real NOT NULL,
  note         text,
  updated_at   bigint NOT NULL DEFAULT 0,
  deleted      boolean NOT NULL DEFAULT false,
  updated_by   uuid,
  sync_seq     bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, id)
);

DO $$
DECLARE
  t text;
BEGIN
  FOR t IN SELECT unnest(ARRAY['week_items', 'savings_transfers'])
  LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('DROP POLICY IF EXISTS "household access" ON %I', t);
    EXECUTE format(
      'CREATE POLICY "household access" ON %I FOR ALL USING (is_member(household_id)) WITH CHECK (is_member(household_id))', t
    );
    EXECUTE format('DROP TRIGGER IF EXISTS sync_guard ON %I', t);
    EXECUTE format(
      'CREATE TRIGGER sync_guard BEFORE INSERT OR UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION sync_row_guard()', t
    );
    EXECUTE format('CREATE INDEX IF NOT EXISTS idx_%s_sync ON %I (household_id, sync_seq)', t, t);
  END LOOP;
END
$$;

COMMIT;

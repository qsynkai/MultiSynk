-- ==============================================================================
-- MultiSynk: Loja (roupas e bijuterias) dentro do Studio — schema local v13
-- Run on the Supabase SQL Editor AFTER 0003_fiorino_km.sql.
-- ==============================================================================

BEGIN;

-- Studio expenses tagged by business: null/'atendimento', 'loja', 'compartilhado'
ALTER TABLE studio_entries ADD COLUMN IF NOT EXISTS business text;

CREATE TABLE IF NOT EXISTS store_products (
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  id           text NOT NULL,
  name         text NOT NULL,
  kind         text NOT NULL DEFAULT 'Roupa',
  size         text,
  color        text,
  cost         real NOT NULL DEFAULT 0,
  price        real NOT NULL DEFAULT 0,
  stock        integer NOT NULL DEFAULT 0,
  notes        text,
  created_at   text NOT NULL,
  updated_at   bigint NOT NULL DEFAULT 0,
  deleted      boolean NOT NULL DEFAULT false,
  updated_by   uuid,
  sync_seq     bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, id)
);

CREATE TABLE IF NOT EXISTS store_sales (
  household_id     uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  id               text NOT NULL,
  group_id         text NOT NULL,
  date             text NOT NULL,
  product_id       text,
  name             text NOT NULL,
  quantity         integer NOT NULL DEFAULT 1,
  unit_price       real NOT NULL,
  unit_cost        real NOT NULL DEFAULT 0,
  discount         real NOT NULL DEFAULT 0,
  pay              text NOT NULL DEFAULT 'pix',
  installments     integer NOT NULL DEFAULT 1,
  fee_percent      real NOT NULL DEFAULT 0,
  client_name      text,
  from_appointment integer NOT NULL DEFAULT 0,
  paid_at          text,
  updated_at       bigint NOT NULL DEFAULT 0,
  deleted          boolean NOT NULL DEFAULT false,
  updated_by       uuid,
  sync_seq         bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, id)
);

CREATE TABLE IF NOT EXISTS store_config (
  household_id            uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  key                     text NOT NULL,
  markup                  real NOT NULL DEFAULT 2.2,
  min_margin              real NOT NULL DEFAULT 0.30,
  fee_debit               real NOT NULL DEFAULT 0.0199,
  fee_credit              real NOT NULL DEFAULT 0.0499,
  fee_credit_installments real NOT NULL DEFAULT 0.0899,
  reserve_percent         real NOT NULL DEFAULT 0.10,
  shared_percent          real NOT NULL DEFAULT 0,
  round_to_90             integer NOT NULL DEFAULT 1,
  updated_at              bigint NOT NULL DEFAULT 0,
  deleted                 boolean NOT NULL DEFAULT false,
  updated_by              uuid,
  sync_seq                bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, key)
);

DO $$
DECLARE
  t text;
BEGIN
  FOR t IN SELECT unnest(ARRAY['store_products', 'store_sales', 'store_config'])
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

-- ==============================================================================
-- MultiSynk: Schema v11 sync — add missing columns and tables
-- Run this on the Supabase SQL Editor AFTER 0001_household_sync.sql
-- ==============================================================================

BEGIN;

-- ── 1. Missing columns ──────────────────────────────────────────────────────

-- transactions.studio_entry_id (added in local schema v11)
ALTER TABLE transactions ADD COLUMN IF NOT EXISTS studio_entry_id text;

-- receivables.linked_transaction_id (added in local schema v11)
ALTER TABLE receivables ADD COLUMN IF NOT EXISTS linked_transaction_id text;

-- fixed_expenses.payment_method and card_id (added in local schema v10)
ALTER TABLE fixed_expenses ADD COLUMN IF NOT EXISTS payment_method text;
ALTER TABLE fixed_expenses ADD COLUMN IF NOT EXISTS card_id text;

-- ── 2. Missing tables ───────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS fixed_expense_payments (
  household_id     uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  id               text NOT NULL,
  fixed_expense_id text NOT NULL,
  year             integer NOT NULL,
  month            integer NOT NULL,
  paid_at          text NOT NULL,
  updated_at       bigint NOT NULL DEFAULT 0,
  deleted          boolean NOT NULL DEFAULT false,
  updated_by       uuid,
  sync_seq         bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, id)
);

CREATE TABLE IF NOT EXISTS card_bill_payments (
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  id           text NOT NULL,
  card_id      text NOT NULL,
  year         integer NOT NULL,
  month        integer NOT NULL,
  amount       real,
  paid_at      text NOT NULL,
  updated_at   bigint NOT NULL DEFAULT 0,
  deleted      boolean NOT NULL DEFAULT false,
  updated_by   uuid,
  sync_seq     bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, id)
);

-- ── 3. RLS + triggers on new tables ─────────────────────────────────────────

DO $$
DECLARE
  t text;
BEGIN
  FOR t IN SELECT unnest(ARRAY['fixed_expense_payments', 'card_bill_payments'])
  LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format(
      'CREATE POLICY "household access" ON %I FOR ALL USING (is_member(household_id)) WITH CHECK (is_member(household_id))', t
    );
    EXECUTE format(
      'CREATE TRIGGER sync_guard BEFORE INSERT OR UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION sync_row_guard()', t
    );
    EXECUTE format('CREATE INDEX idx_%s_sync ON %I (household_id, sync_seq)', t, t);
  END LOOP;
END
$$;

COMMIT;

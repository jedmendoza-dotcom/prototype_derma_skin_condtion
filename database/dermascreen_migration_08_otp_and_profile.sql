-- DermaScreen migration 08: Gmail OTP verification (register + forgot password),
-- password reuse history, and Facebook-style user profile avatar/bio.
-- Safe to run multiple times (idempotent). Run as db_admin or postgres.

BEGIN;

SET LOCAL search_path TO skin_classification_schema, public;

-- 1. User profile avatar & short bio columns
ALTER TABLE skin_classification_schema.users
    ADD COLUMN IF NOT EXISTS avatar_path VARCHAR(255),
    ADD COLUMN IF NOT EXISTS bio         VARCHAR(240);

GRANT UPDATE (email, avatar_path, bio)
    ON skin_classification_schema.users TO app_rw_group;

-- 2. Gmail OTP store (single-use hashed 6-digit codes with 3-attempt limit)
CREATE TABLE IF NOT EXISTS skin_classification_schema.email_otps (
    otp_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id     BIGINT REFERENCES skin_classification_schema.users (user_id) ON DELETE CASCADE,
    email       VARCHAR(254) NOT NULL,
    purpose     VARCHAR(20)  NOT NULL CHECK (purpose IN ('register', 'reset')),
    code_hash   TEXT         NOT NULL,
    expires_at  TIMESTAMPTZ  NOT NULL,
    attempts    SMALLINT     NOT NULL DEFAULT 0 CHECK (attempts BETWEEN 0 AND 5),
    status      VARCHAR(20)  NOT NULL DEFAULT 'active'
                CHECK (status IN ('active', 'used', 'cancelled', 'expired')),
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS email_otps_lookup_idx
    ON skin_classification_schema.email_otps (lower(email), purpose, status, created_at DESC);

ALTER TABLE skin_classification_schema.email_otps ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE (attempts, status)
    ON skin_classification_schema.email_otps TO app_rw_group;

DROP POLICY IF EXISTS email_otps_select ON skin_classification_schema.email_otps;
CREATE POLICY email_otps_select ON skin_classification_schema.email_otps
    FOR SELECT TO app_rw_group
    USING (skin_classification_schema.app_role() IN ('auth', 'administrator')
           OR user_id = skin_classification_schema.app_user_id());

DROP POLICY IF EXISTS email_otps_insert ON skin_classification_schema.email_otps;
CREATE POLICY email_otps_insert ON skin_classification_schema.email_otps
    FOR INSERT TO app_rw_group
    WITH CHECK (skin_classification_schema.app_role() IN ('auth', 'administrator')
                OR user_id = skin_classification_schema.app_user_id());

DROP POLICY IF EXISTS email_otps_update ON skin_classification_schema.email_otps;
CREATE POLICY email_otps_update ON skin_classification_schema.email_otps
    FOR UPDATE TO app_rw_group
    USING (skin_classification_schema.app_role() IN ('auth', 'administrator')
           OR user_id = skin_classification_schema.app_user_id())
    WITH CHECK (skin_classification_schema.app_role() IN ('auth', 'administrator')
                OR user_id = skin_classification_schema.app_user_id());

-- 3. Password history (prevents reusing recent passwords on reset/change)
CREATE TABLE IF NOT EXISTS skin_classification_schema.password_history (
    history_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id       BIGINT NOT NULL REFERENCES skin_classification_schema.users (user_id) ON DELETE CASCADE,
    password_hash TEXT   NOT NULL,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS password_history_user_idx
    ON skin_classification_schema.password_history (user_id, created_at DESC);

ALTER TABLE skin_classification_schema.password_history ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT
    ON skin_classification_schema.password_history TO app_rw_group;

DROP POLICY IF EXISTS password_history_select ON skin_classification_schema.password_history;
CREATE POLICY password_history_select ON skin_classification_schema.password_history
    FOR SELECT TO app_rw_group
    USING (user_id = skin_classification_schema.app_user_id()
           OR skin_classification_schema.app_role() IN ('auth', 'administrator'));

DROP POLICY IF EXISTS password_history_insert ON skin_classification_schema.password_history;
CREATE POLICY password_history_insert ON skin_classification_schema.password_history
    FOR INSERT TO app_rw_group
    WITH CHECK (user_id = skin_classification_schema.app_user_id()
                OR skin_classification_schema.app_role() IN ('auth', 'administrator'));

-- Seed initial password_history entries for existing local accounts
INSERT INTO skin_classification_schema.password_history (user_id, password_hash)
SELECT u.user_id, u.password_hash
FROM skin_classification_schema.users u
WHERE u.password_hash IS NOT NULL
  AND NOT EXISTS (
      SELECT 1 FROM skin_classification_schema.password_history ph WHERE ph.user_id = u.user_id
  );

COMMIT;

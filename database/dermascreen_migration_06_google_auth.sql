-- DermaScreen migration 06: support Google OAuth 2.0 Sign-In for patient accounts.
-- Safe to run more than once (idempotent). Run as db_admin or postgres.

BEGIN;

ALTER TABLE skin_classification_schema.users
    ADD COLUMN IF NOT EXISTS email VARCHAR(254),
    ADD COLUMN IF NOT EXISTS google_sub VARCHAR(64),
    ADD COLUMN IF NOT EXISTS auth_provider VARCHAR(20) NOT NULL DEFAULT 'local';

-- Google-authenticated accounts do not require a local password, phone, or age at sign-up.
ALTER TABLE skin_classification_schema.users
    ALTER COLUMN password_hash DROP NOT NULL,
    ALTER COLUMN contact_number DROP NOT NULL,
    ALTER COLUMN age DROP NOT NULL;

ALTER TABLE skin_classification_schema.users
    DROP CONSTRAINT IF EXISTS users_contact_chk,
    ADD CONSTRAINT users_contact_chk
        CHECK (contact_number IS NULL OR contact_number ~ '^(09[0-9]{9}|\+639[0-9]{9})$');

ALTER TABLE skin_classification_schema.users
    DROP CONSTRAINT IF EXISTS users_age_chk,
    ADD CONSTRAINT users_age_chk
        CHECK (age IS NULL OR age BETWEEN 1 AND 120);

CREATE UNIQUE INDEX IF NOT EXISTS users_google_sub_uq
    ON skin_classification_schema.users (google_sub)
    WHERE google_sub IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS users_email_uq
    ON skin_classification_schema.users (lower(email))
    WHERE email IS NOT NULL;

GRANT UPDATE (email, google_sub, auth_provider)
    ON skin_classification_schema.users TO app_rw_group;

COMMIT;

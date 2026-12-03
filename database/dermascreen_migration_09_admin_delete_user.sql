-- DermaScreen migration 09: allow administrators to permanently delete other user accounts
-- via Row-Level Security while blocking self-deletion and preserving reviewer integrity.
-- Safe to run multiple times (idempotent). Run as db_admin or postgres.

BEGIN;

SET LOCAL search_path TO skin_classification_schema, public;

GRANT DELETE ON skin_classification_schema.users TO app_rw_group;

DROP POLICY IF EXISTS users_delete ON skin_classification_schema.users;
CREATE POLICY users_delete ON skin_classification_schema.users
    FOR DELETE TO app_rw_group
    USING (
        skin_classification_schema.app_role() = 'administrator'
        AND user_id <> skin_classification_schema.app_user_id()
    );

COMMIT;

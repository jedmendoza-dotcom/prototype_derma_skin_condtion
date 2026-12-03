# IT 108 Final Defense & Rubric Study Guide: DermaScreen

**Caraga State University – Cabadbaran Campus · College of Engineering and Information Technology**  
**IT 108 – Advanced Database Management System · Project Presentation / Final Examination (1st Sem. A.Y. 2026–2027)**

* **Project Title:** DermaScreen: AI-Assisted Skin Condition Screening and Clinical Review System
* **Database:** PostgreSQL 18.6 (`dermascreen`, schema `skin_classification_schema`) + FastAPI REST API
* **Group Members:** **Jed B Mendoza** (Programmer), **John Hope Maribao** (Designer), **Charles Arocha** (Planner), **Ivan Guquib** (Planner)

---

## Official IT 108 Rubric Summary (100 Points Total)

| # | Criteria | Weight | Where It Connects in DermaScreen |
| :-: | :--- | :-: | :--- |
| **1** | Database Design and Normalization | **15** | 13 normalized tables (1NF/2NF/3NF), 5 ENUM types, surrogate `BIGINT`/`SMALLINT` PKs, FKs (`CASCADE`/`RESTRICT`/`SET NULL`), `CHECK` & unique constraints |
| **2** | SQL and Advanced Database Implementation | **15** | Schema + migrations `02–08`, `JOIN`s, `EXISTS` subqueries, CTE (`WITH specs` in migration `07`), 2 views (`v_scan_summary`, `v_condition_stats`), 5 functions, 7 triggers |
| **3** | Data Integrity and Transaction Management | **10** | Multi-column `CHECK` constraints, `with conn.transaction():` in `db.py`, `COMMIT`/`ROLLBACK` demos, ACID enforcement, `409 Conflict` & partial unique indexes |
| **4** | Database Security | **10** | 5 PostgreSQL roles (`db_admin`, `app_service`, `report_reader`, `app_rw_group`, `report_ro_group`), `REVOKE`/`GRANT`, RLS on all 13 tables, Argon2id, `%s` SQL |
| **5** | Query Performance and Optimization | **10** | 40 indexes (PK, unique, composite `(user_id, scanned_at DESC)`, expression `lower(username)`, partial unique), verified `EXPLAIN ANALYZE` plans |
| **6** | Backup, Recovery, and Maintenance | **10** | `pg_dump` / `pg_restore` workflow (`C:\Program Files\PostgreSQL\18\bin\pg_dump.exe`), separate test DB restore, RPO/RTO recovery plan, `VACUUM ANALYZE` *(create `.dump` file before defense!)* |
| **7** | FAST API/Backend–PostgreSQL Integration | **15** | FastAPI + `psycopg3` (`db_for()`), Pydantic validation mirroring `CHECK` constraints, full CRUD JSON APIs, multi-table transactions |
| **8** | Documentation and Version Control | **5** | `SECURITY.md`, SQL scripts (`schema`, `security`, `security_test`, migrations `02–08`), `CSC_106` & `IT_110` docs, GitHub repo *(push untracked files before defense!)* |
| **9** | Presentation, Demonstration, and Defense | **10** | Live PostgreSQL + FastAPI demo, query/security/transaction justification, clear member ownership |
| | **TOTAL** | **100** | **Grading Scale:** Excellent `90–100%` · Proficient `80–89%` · Developing `60–79%` · Beginning `< 60%` |

---

## Criterion 1: Database Design and Normalization (15 pts)

### Implemented Schema (`skin_classification_schema` — 13 Tables, 5 ENUM Types)
1. `users` (`user_id` PK) — `patient`, `medical_reviewer`, `administrator` (`user_role` ENUM), Argon2id `password_hash`, `google_sub`, `email`, `avatar_path`, `bio`, `failed_attempts`, `locked_until`, `privacy_consent_at`.
2. `auth_sessions` (`session_id` PK, `user_id` FK `ON DELETE CASCADE`) — SHA-256 `token_hash` (UNIQUE), `remember_me`, `expires_at`, `revoked_at`.
3. `login_attempts` (`attempt_id` PK, `user_id` FK `ON DELETE SET NULL`) — Login audit trail (`username_tried`, `ip_address`, `was_successful`).
4. `email_otps` (`otp_id` PK, `user_id` FK `ON DELETE CASCADE`) — Argon2-hashed 6-digit OTPs (`register`/`reset`).
5. `password_history` (`history_id` PK, `user_id` FK `ON DELETE CASCADE`) — Prevents recent password reuse.
6. `skin_conditions` (`condition_id` PK) — 50 seeded conditions (`code` UNIQUE, `name` UNIQUE, `category`, `description`, `common_signs TEXT[]`, `reference_url`, `reference_source`).
7. `model_versions` (`model_id` PK) — ML model registry (`name`, `version`, `training_data`, `accuracy`, `is_active`).
8. `scan_records` (`scan_id` PK, `user_id` FK `ON DELETE CASCADE`) — Intake fields, `image_path`, `image_sha256`, `image_quality`, `quality_issue`, `quality_score`, `retake_count`, `result_basis`, `result_method`, `status` (`scan_status` ENUM).
9. `reported_symptoms` (`symptom_id` PK, `scan_id` FK `ON DELETE CASCADE`) — Normalized per-symptom rows (`UNIQUE (scan_id, symptom)`).
10. `classification_results` (`result_id` PK, `scan_id` FK `CASCADE`, `condition_id` FK `RESTRICT`, `model_id` FK `RESTRICT`) — Top-3 predictions (`UNIQUE (scan_id, condition_id)`, `UNIQUE (scan_id, rank)`).
11. `guidance_recommendations` (`guidance_id` PK, `condition_id` FK `CASCADE`, `created_by` FK `SET NULL`) — Care advice per `(condition_id, severity)`.
12. `medical_reviews` (`review_id` PK, `scan_id` FK `CASCADE` UNIQUE, `reviewer_id` FK `RESTRICT`, `final_condition_id` FK `RESTRICT`) — Clinician confirmation/correction/rejection.
13. `audit_logs` (`log_id` PK, `user_id` FK `SET NULL`) — Append-only trail with `JSONB details` and `INET ip_address`.

### Normalization (1NF -> 2NF -> 3NF)
* **1NF:** Atomic attributes and PKs on all tables; multi-symptom entries extracted from `scan_records` into `reported_symptoms`. (`skin_conditions.common_signs` uses `TEXT[]` deliberately as static display tags.)
* **2NF:** Child/associative rows (`classification_results`, `guidance_recommendations`) depend on the complete entity/candidate key.
* **3NF:** Condition descriptions (`skin_conditions`), model metadata (`model_versions`), and user profiles (`users`) are stored once and referenced by FK IDs, avoiding transitive dependencies and update anomalies.

---

## Criterion 2: SQL and Advanced Database Implementation (15 pts)

| Feature | Where Implemented | Purpose |
| :--- | :--- | :--- |
| **DDL & Migrations** | `dermascreen_schema.sql` + migrations `02`, `03`, `05`, `06`, `07`, `08` | Idempotent table/ENUM creation and incremental column/table evolution. |
| **`JOIN`s** | `v_scan_summary` (5-table `LEFT JOIN`), `results.py`, `admin.py` | Joins scans, rank-1 predictions, conditions, medical reviews, and audit users. |
| **Subqueries** | `admin.py` `overview` (4 scalar counts); `dermascreen_security.sql` (`EXISTS` in child RLS); migration `08` (`NOT EXISTS`) | Single-round-trip KPI aggregation and parent-scoped RLS inheritance. |
| **CTEs (`WITH`)** | `dermascreen_migration_07_complete_system.sql` (`WITH specs(...) AS (VALUES ...) INSERT ... ON CONFLICT DO UPDATE`) | Cleanly seeds/upserts clinical guidance across 9 conditions by joining `specs` to `skin_conditions.code`. |
| **Views** | `v_scan_summary` (`security_invoker = true`) & `v_condition_stats` | De-identifies patient usernames for `medical_reviewer` and aggregates monthly totals for `report_reader`. |
| **Functions & Triggers** | 5 functions (`set_updated_at`, `app_user_id`, `app_role`, `protect_user_columns`, `check_reviewer_role`) + 7 triggers | Auto-updates `updated_at`, enforces reviewer role on `medical_reviews`, and blocks user self-promotion/counter tampering. |

---

## Criterion 3: Data Integrity and Transaction Management (10 pts)

* **Constraints:** `CHECK` constraints (`age 1..120`, `itch_score 0..10`, PH phone regex, `scan_allergy_detail_chk`, `scan_basis_chk`, `medical_reviews_final_chk`) and partial unique index `model_versions_one_active_uq` (`WHERE is_active`).
* **Transaction Management (`db.py`):** Every query runs inside `with conn.transaction():`—commits on clean completion and rolls back atomically on any exception. In `scans.py`, multi-table scan creation (`scan_records` -> `reported_symptoms` -> `classification_results` -> `audit_logs`) rolls back DB changes and unlinks the image file on failure.
* **Live `COMMIT` / `ROLLBACK` Demo Script:**
  ```sql
  -- Successful COMMIT
  BEGIN;
  SELECT set_config('app.current_user_id', '43', true);
  SELECT set_config('app.current_role', 'patient', true);
  UPDATE skin_classification_schema.scan_records SET notes = 'Applied cream' WHERE scan_id = 1;
  INSERT INTO skin_classification_schema.audit_logs (user_id, action, entity, entity_id)
  VALUES (43, 'scan.note_updated', 'scan', 1);
  COMMIT;

  -- Failed ROLLBACK (violates scan_itch_chk -> rolls back audit insert too)
  BEGIN;
  INSERT INTO skin_classification_schema.audit_logs (user_id, action) VALUES (43, 'test.rollback');
  UPDATE skin_classification_schema.scan_records SET itch_score = 99 WHERE scan_id = 1;
  ROLLBACK;
  ```
* **Conflict Handling:** Duplicate review (`medical_reviews_one_per_scan_uq`) and deleting reviewed scans (`status <> 'reviewed'`) return `409 Conflict`.

---

## Criterion 4: Database Security (10 pts)

* **Roles (`dermascreen_security.sql`):** `db_admin` (schema owner), `app_service` (`app_rw_group`, owns 0 tables, `NOBYPASSRLS`, timeout `30s`), `report_reader` (`report_ro_group`, `SELECT`-only on `v_condition_stats`, timeout `15s`).
* **`REVOKE` / `GRANT`:** `REVOKE ALL ON DATABASE ... FROM PUBLIC`; column-level `UPDATE` on `users` and `scan_records`; `INSERT`/`SELECT`-only on `classification_results` and `audit_logs`.
* **RLS & Security Proofs:** RLS enabled on all 13 tables (`dermascreen_security.sql` + migration `08`). Fails closed when `app.current_*` is unset. Verified by 57 checks in `evidence/test_output.txt` and SQL injection test `evidence/injection_output.txt`.

---

## Criterion 5: Query Performance and Optimization (10 pts)

* **40 Indexes:** Expression index `users_username_uq (lower(username))`, partial unique indexes (`users_email_uq`, `users_google_sub_uq`, `model_versions_one_active_uq`), composite timeline indexes (`scan_records_user_time_idx (user_id, scanned_at DESC)`, `email_otps_lookup_idx`, `login_attempts_*`, `audit_logs_*`).
* **Live `EXPLAIN ANALYZE` Findings:**
  * `scan_records` user history: **Index Scan** via `scan_records_user_time_idx` (`Execution Time: 0.119 ms`)—avoids sorting because the index is already ordered `(user_id, scanned_at DESC)`.
  * `users` lookup on 12 rows: PostgreSQL chooses `Seq Scan` (`3.473 ms`) because 1 heap page is cheaper than index+heap on tiny tables; switches to `Index Scan using users_username_uq` as rows grow.
  * `v_scan_summary` 5-table join: Hash Joins (`Execution Time: 4.965 ms`).

---

## Criterion 6: Backup, Recovery, and Maintenance (10 pts)

* **Backup (`pg_dump`):**
  ```powershell
  & "C:\Program Files\PostgreSQL\18\bin\pg_dump.exe" -U postgres -d dermascreen -F c -b -v -f "D:\Prototype_dermaskin_condition\prototype_derma_condition\database\dermascreen_backup.dump"
  ```
* **Restore Test into Separate DB (`dermascreen_restore_test`):**
  ```powershell
  & "C:\Program Files\PostgreSQL\18\bin\createdb.exe" -U postgres dermascreen_restore_test
  & "C:\Program Files\PostgreSQL\18\bin\pg_restore.exe" -U postgres -d dermascreen_restore_test -v "D:\Prototype_dermaskin_condition\prototype_derma_condition\database\dermascreen_backup.dump"
  ```
* **Recovery & Maintenance:** Pair DB `.dump` with `backend/uploads/` backups; run `VACUUM (ANALYZE)` to refresh planner stats; prune expired `auth_sessions` and `email_otps`. *(Action item: create `dermascreen_backup.dump` and test restoring into `dermascreen_restore_test` before defense!)*

---

## Criterion 7: FastAPI / Backend–PostgreSQL Integration (15 pts)

* FastAPI connects through `db_for(user_id, role)` (`psycopg3`), validates input in `schemas.py`, executes parameterized CRUD across `main.py`, `scans.py`, `results.py`, `reviews.py`, and `admin.py`, and returns JSON responses verified via Swagger UI (`/docs`) and `GET /health`.

---

## Criterion 8: Documentation and Version Control (5 pts)

* Scripts (`schema`, `security`, `security_test`, `seed_04`, migrations `02–08`), `SECURITY.md`, `LAB_ACTIVITY_10_REPORT.md`, `CSC_106_FINAL_PROJECT_OUTPUT.pdf`/`.docx`, `IT_110_FINAL_DEFENSE_RUBRIC_GUIDE.pdf`, and `IT_108_FINAL_DEFENSE_RUBRIC_GUIDE.pdf`.
* **Action Item:** Commit and push all untracked migrations (`06–08`), backend/frontend files, and docs to GitHub (`https://github.com/jedmendoza-dotcom/prototype_derma_skin_condtion.git`) before defense.

---

## Criterion 9: Presentation, Demonstration, and Defense (10 pts)

* **Demo Flow:** Show 13 tables/views/triggers -> run `COMMIT` vs `ROLLBACK` -> run `EXPLAIN ANALYZE` -> show `evidence/test_output.txt` (57 RLS checks) -> run CRUD in FastAPI `/docs` or Flutter Web and verify DB rows -> demonstrate `pg_dump` / `pg_restore` into `dermascreen_restore_test`.

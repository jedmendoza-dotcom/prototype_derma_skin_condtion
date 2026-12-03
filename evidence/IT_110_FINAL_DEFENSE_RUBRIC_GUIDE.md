# IT 110 Final Defense & Rubric Study Guide: DermaScreen

**College of Engineering and Information Technology · IT 110 – Web Systems and Technologies**  
**Project Presentation / Final Examination (1st Sem. A.Y. 2026–2027)**

* **Project Title:** DermaScreen: AI-Assisted Skin Condition Screening and Clinical Review System
* **Group Members:** **Jed B Mendoza** (Programmer), **John Hope Maribao** (Designer), **Charles Arocha** (Planner), **Ivan Guquib** (Planner)
* **GitHub Repository:** `https://github.com/jedmendoza-dotcom/prototype_derma_skin_condtion.git`

---

## Official Rubric Summary (100 Points Total)

| # | Criteria | Weight | Target Mastery Focus in DermaScreen |
| :-: | :--- | :-: | :--- |
| **1** | Functional Requirements and System Completeness | **15** | 3 user roles (`patient`, `medical_reviewer`, `administrator`), 50-condition catalog, symptom + photo screening, records/notes, clinical review queue, admin governance |
| **2** | System Architecture and End-to-End Integration | **15** | Strict 3-tier flow: `Flutter Web -> FastAPI -> PostgreSQL -> REST API -> Flutter Web` with `db_for()` transaction-scoped RLS context |
| **3** | CRUD and Data Processing | **10** | Full Create, Read, Update, Delete across scans, notes, profiles, reviews, users, conditions, and models + search/category filtering |
| **4** | Authentication, Authorization, and Security | **10** | Argon2id hashing, CAPTCHA, Gmail OTP, Google OAuth 2.0, JWT + rotating refresh tokens, 5-attempt/3-min lockout, PostgreSQL RLS, parameterized SQL |
| **5** | User Interface, Usability, and Accessibility | **10** | Responsive Flutter Web/Mobile layout (`1280px` / `700px` / `400px`), light/dark themes, loading spinners, empty states, validation & error banners |
| **6** | Specialized Feature / Service Integration | **10** | TFLite 3-backbone ML ensemble + symptom rules, Pillow image quality & EXIF stripping, Gmail SMTP OTP/alerts, Google OAuth, reporting view |
| **7** | Testing, Error Handling, and Deployment | **10** | 21 Python unit tests, 7 Flutter widget tests, 57 DB RLS checks (`evidence/test_output.txt`), SQL injection test, clean HTTP error handling, local/cloud env config |
| **8** | Documentation, Development Methodology, and Git/GitHub | **10** | `CSC_106_FINAL_PROJECT_OUTPUT.pdf`/`.docx`, `LAB_ACTIVITY_10_REPORT.md`, `SECURITY.md`, SQL migrations `02–08`, GitHub commit hygiene *(action needed before defense!)* |
| **9** | Presentation, Demonstration, and Defense | **10** | Clear role-owned walkthrough, live demo of all 3 roles, accurate architectural & code-level Q&A |
| | **TOTAL** | **100** | **Grading Scale:** Excellent `90–100%` · Proficient `80–89%` · Developing `60–79%` · Beginning `< 60%` |

---

## Criterion 1: Functional Requirements and System Completeness (15 pts)

### What the Panel Evaluates
The system solves the stated problem for real target users, enforces all user roles within clear scope, and runs major features end-to-end without critical errors.

### Where It Connects in DermaScreen
* **Problem Addressed:** Preliminary dermatology triage for common skin conditions in warm, humid climates—replacing unverified self-diagnosis with structured symptom intake, photo quality checks, non-diagnostic screening guidance, red-flag alerts, and clinician verification.
* **Three Distinct Roles & Workflows:**
  1. **Patient** (`lib/screens/home_page.dart`, `scan_page.dart`, `result_page.dart`, `history_page.dart`, `profile_dialog.dart`):
     * Browse/search/filter **50 seeded skin conditions** (`GET /conditions`).
     * Register with RA 10173 privacy consent + CAPTCHA + 6-digit Gmail OTP (`RegisterPage`).
     * Submit 7-field symptom intake + quality-checked skin photo (`POST /scans/check-photo`, `POST /scans`).
     * View top-3 screening results, green matched signs, severity-matched advice, `"Seek urgent medical care if"` red flags, non-diagnosis disclaimer, and DermNet NZ references (`GET /scans/{id}/result`).
     * Maintain personal screening records, edit follow-up notes (`PATCH /scans/{id}/note`), and delete unreviewed records (`DELETE /scans/{id}`).
  2. **Medical Reviewer** (`lib/screens/reviewer_page.dart`, `backend/reviews.py`):
     * Inspect de-identified screening queue (`Pending`, `Reviewed`, `All`) via `GET /reviews/queue` and `GET /reviews/{scan_id}`.
     * Submit `confirmed`, `corrected`, or `rejected` decision with `final_condition_id` and clinical comments (`POST /reviews/{scan_id}`).
  3. **Administrator** (`lib/screens/admin_page.dart`, `backend/admin.py`):
     * Manage 4 dashboard sections: **Overview** (metrics + top conditions), **Users & Staff** (create user/staff, activate/deactivate, change role), **Scans & Models** (inspect all scans, switch active `model_versions`), and **Reports & Security** (`v_condition_stats`, `login_attempts`, `audit_logs`), plus catalog management endpoints (`POST/PATCH /admin/conditions`).

### Study Talking Points & Likely Panel Q&A
* **Q: Is DermaScreen a medical diagnosis tool?**  
  **A:** *No.* `results.py` embeds an explicit `DISCLAIMER` ("This is a screening result, not a medical diagnosis...") and `RED_FLAGS` list, and `ResultPage` highlights that it is a preliminary triage aid that supports—rather than replaces—a licensed physician.
* **Q: What happens if a non-patient (e.g., Admin) tries to submit a scan?**  
  **A:** PostgreSQL RLS and `GRANT` policies allow `INSERT` on `scan_records` only for `app_role() = 'patient'`. In `scans.py`, PostgreSQL raises `InsufficientPrivilege` and FastAPI cleans up the file and returns HTTP `403`.
* **Defense Note:** 5 seeded condition image filenames (`corns_calluses.jpg`, `sunburn.jpg`, `stretch_marks.jpg`, `alopecia.jpg`, `diabetic_foot_ulcer.jpg`) are not yet in `assets/images/conditions/` and fall back gracefully to `SmartImage` placeholders.

---

## Criterion 2: System Architecture and End-to-End Integration (15 pts)

### What the Panel Evaluates
True 3-tier round-trip integration: `Flutter Web -> FastAPI -> PostgreSQL -> REST API -> Flutter Web`, with clean separation of concerns (no direct DB connection from the browser).

### Where It Connects in DermaScreen
1. **Presentation Layer (Flutter Web/Mobile):**
   * `lib/services/auth_service.dart` configures `baseUrl` (`http://localhost:8000` on web/desktop, `http://10.0.2.2:8000` on Android emulator, or `--dart-define=API_BASE_URL=...` for production).
   * Feature services (`scan_service.dart`, `result_service.dart`, `review_service.dart`, `admin_service.dart`, `condition_service.dart`) send JSON or `multipart/form-data` HTTP requests with `Authorization: Bearer <access_token>`.
2. **Application / REST API Layer (FastAPI):**
   * `backend/main.py` configures CORS (`CORS_ALLOW_LOCALHOST`, `CORS_ORIGINS`), validates JWTs in `current_user()`, and mounts routers from `scans.py`, `results.py`, `reviews.py`, and `admin.py`.
   * Request bodies are validated by Pydantic models in `backend/schemas.py`.
3. **Data Layer (PostgreSQL 18.6):**
   * `backend/db.py` provides `db_for(user_id, app_role)` which connects as `app_service` (never `postgres` or `db_admin` at runtime) and sets transaction-local session variables: `set_config('app.current_user_id', ..., true)` and `set_config('app.current_role', ..., true)`.
   * `db_report_reader()` optionally connects as the read-only `report_reader` role for `GET /admin/reports`.
4. **Round-Trip Return:** PostgreSQL returns rows filtered by RLS -> FastAPI serializes JSON responses -> Flutter parses models (`ScreeningResult`, `RecordItem`, `ReviewQueueItem`, `AdminOverview`) and updates widget state (`setState`).

### Study Talking Points & Likely Panel Q&A
* **Q: Why can't Flutter connect directly to PostgreSQL?**  
  **A:** Browser/mobile clients cannot hold database credentials safely, and direct connections would bypass server-side Argon2id hashing, image quality/EXIF stripping, TFLite inference, rate limiting, and audit logging.
* **Q: Why does `db_for()` use `set_config(..., true)` (transaction-local)?**  
  **A:** Passing `true` scopes `app.current_user_id` and `app.current_role` to the single transaction only, preventing one user's identity from leaking into another request if connections are pooled.

---

## Criterion 3: CRUD and Data Processing (10 pts)

### What the Panel Evaluates
Create, Read, Update, and Delete work end-to-end with database persistence, validation, search/filtering, and workflow rules.

### Where It Connects in DermaScreen

| Operation | Patient | Medical Reviewer | Administrator |
| :--- | :--- | :--- | :--- |
| **Create** | Register (`POST /auth/register`), Submit scan (`POST /scans`) | Submit review (`POST /reviews/{scan_id}`) | Create user/staff (`POST /admin/users`), Add condition (`POST /admin/conditions`) |
| **Read** | Browse/search/filter 50 conditions (`GET /conditions`), Own history (`GET /scans`), Result (`GET /scans/{id}/result`), Profile & avatar (`GET /auth/me`, `/auth/avatar`) | Filter queue `pending`/`reviewed`/`all` (`GET /reviews/queue`), Case details & photo (`GET /reviews/{id}`, `/scans/{id}/image`) | Overview KPIs (`GET /admin/overview`), All scans (`/admin/scans`), Models (`/admin/models`), Login attempts (`/admin/login-attempts`), Monthly stats (`/admin/reports`) |
| **Update** | Edit profile/bio (`PATCH /auth/profile`), Upload avatar (`POST /auth/avatar`), Change password (`POST /auth/password`), Edit follow-up note (`PATCH /scans/{id}/note`) | Update own existing review (`POST /reviews/{scan_id}`) | Toggle user active (`PATCH /admin/users/{id}/active`), Change role (`PATCH /admin/users/{id}/role`), Activate model (`PATCH /admin/models/{id}/activate`), Update condition (`PATCH /admin/conditions/{id}`) |
| **Delete** | Delete **unreviewed** own scan + image file (`DELETE /scans/{scan_id}`) | *Blocked* | *Soft-deactivate only* (`is_active = false`); audit/user/scan DELETE is blocked by PostgreSQL privileges |

* **Search, Filtering & Processing:** `HomePage` filters 50 conditions in real time by category chip and keyword; `ReviewerPage` filters by `pending`/`reviewed`/`all`; `scans.py` populates normalized `reported_symptoms` rows from intake answers and description keywords.

### Study Talking Points & Likely Panel Q&A
* **Q: Why can't an Administrator delete users or reviewed scans?**  
  **A:** For clinical audit integrity (`SECURITY.md`): deactivating users via `is_active` preserves foreign keys and `audit_logs`, and once a clinician marks a scan `reviewed`, `DELETE /scans/{scan_id}` returns `409 Conflict` so patients cannot erase reviewed medical records.

---

## Criterion 4: Authentication, Authorization, and Security (10 pts)

### What the Panel Evaluates
Secure registration/login/logout, role-based access control, protected routes, password/credential security, input validation, and injection protection.

### Where It Connects in DermaScreen
* **Password & Token Security (`security.py`, `auth_store.py`, `auth_service.dart`):**
  * **Argon2id hashing** with constant-time dummy verification (`burn_time()`).
  * **JWT Access Tokens** (`HS256`, 15-minute expiry, memory-only in Flutter) + **Refresh Tokens** (SHA-256 hashed in `auth_sessions.token_hash`, rotated on `/auth/refresh`, 7-day expiry with Remember Me, revoked on `/auth/logout`).
  * **Password History (`password_history`):** Prevents reusing recent passwords.
* **Brute-Force & Bot Protection:** 5 failed logins -> 3-minute lockout (`423 Locked`), IP rate limits (`20` failed logins / 3 min; `10` registrations / hr), server-signed distorted PNG CAPTCHA (`GET /auth/captcha`), and Argon2-hashed 6-digit Gmail OTPs (`10`-min TTL, `3` max attempts, `60s` cooldown).
* **Database-Level Authorization (`dermascreen_security.sql`):**
  * `app_service` (`app_rw_group`), `report_reader` (`report_ro_group`), `db_admin` (owner). `app_service` owns zero tables.
  * **Row-Level Security (RLS)** on all tables; `protect_user_columns()` trigger prevents role/lockout self-escalation; `v_scan_summary` uses `security_invoker = true` to hide patient usernames from reviewers.
  * **SQL Injection Defense:** Parameterized `%s` queries throughout (`test_injection.py`).

### Study Talking Points & Likely Panel Q&A
* **Q: What happens if a hacker steals a JWT or bypasses the Flutter UI?**  
  **A:** Every protected FastAPI endpoint checks the JWT via `current_user()`, verifies the session is active in `auth_sessions`, verifies the app role, and passes `(user_id, role)` into PostgreSQL RLS.
* **Q: What if the backend forgets to call `set_config`?**  
  **A:** It **fails closed**: `app_user_id()` and `app_role()` return `NULL`, and every RLS policy denies all rows (`evidence/test_output.txt` Section 2).

---

## Criterion 5: User Interface, Usability, and Accessibility (10 pts)

### What the Panel Evaluates
Flutter Web UI is responsive, consistent, easy to understand, and properly shows loading, success, empty, validation, and error states.

### Where It Connects in DermaScreen
* **Responsive Layout & Theme (`app_shell.dart`, `home_page.dart`, `glass_app_bar.dart`, `core/theme.dart`):**
  * 3-column desktop (`>= 1140px`), 2-column medium (`>= 700px`), and mobile (`400px`) layouts with Light/Dark mode persisted via `SharedPreferences`.
* **5 UI States:**
  1. **Loading:** `CircularProgressIndicator` in `ResultPage`, `HistoryPage`, `ReviewerPage`, `AdminPage`, and button spinners.
  2. **Success:** Step 3 confirmation in `ScanPage`, portal sign-in SnackBar, profile/note/model update confirmations.
  3. **Empty:** Friendly empty cards in `ReviewerPage` and `HistoryPage`.
  4. **Validation:** Real-time `FormField` & `Validators` (`lib/core/validators.dart`), red error banners (`"Please answer everything marked with *"`), phone & password rules.
  5. **Error:** `423` lockout countdown timer in `LoginPage`, `422 retake_required` photo advice in `ScanPage`, retry buttons on network failure.

---

## Criterion 6: Specialized Feature / Service Integration (10 pts)

### What the Panel Evaluates
Correct end-to-end integration of specialized features (ML, file upload, notifications/email, OAuth, reporting) through the system architecture.

### Where It Connects in DermaScreen
1. **ML + Symptom-Rule Hybrid Engine (`predictor.py`, `symptom_rules.py`, `results.py`):** `EffNetB0+V2B0+DenseNet121` v4.0 (`dermascreen.tflite`, 7 classes) with 2-view TTA blended `0.4 * model + 0.6 * rules` (English/Filipino/Cebuano keywords); `rules_only` fallback capped at `0.55`; `< 0.40` flagged `inconclusive`.
2. **File Upload, Quality Analysis & Privacy (`image_quality.py`, `scan_rules.py`, `scans.py`):** Validates JPEG/PNG/WebP `<= 8 MB`, `>= 300 px`, brightness `45–225`, Laplacian sharpness `>= 30`, enforces `1` retake before `description_only`, strips EXIF/GPS metadata, and computes SHA-256 duplicate check; also handles `512x512` avatars (`/auth/avatar`).
3. **Email OTP & Security Alerts (`mailer.py`, `otp_store.py`):** Sends 6-digit OTPs and password-changed alerts via Gmail SMTP.
4. **Google OAuth 2.0 (`google_auth.py`, `POST /auth/google`):** Verifies Google ID tokens via `oauth2.googleapis.com/tokeninfo`.
5. **De-Identified Reporting (`v_condition_stats` + `report_reader`):** Aggregates monthly rank-1 predictions and average confidence without exposing patient PII.

---

## Criterion 7: Testing, Error Handling, and Deployment (10 pts)

### What the Panel Evaluates
Evidence of unit, API, integration, browser, security, and acceptance testing; proper error handling; and deployment readiness.

### Where It Connects in DermaScreen
* **Verified Test Suites:**
  * **Backend Unit Tests (21 tests — `OK`):** `test_photo_rules.py` (13) + `test_rules.py` (8).
  * **Flutter Widget Tests (7 tests — `All tests passed!`):** `test/widget_test.dart`.
  * **Database Security & RLS Tests (57 checks):** `database/dermascreen_security_test.sql` + `evidence/test_output.txt`.
  * **SQL Injection Proof:** `backend/test_injection.py` + `evidence/injection_output.txt`.
  * **API & Live Browser Check:** `evidence/LAB_ACTIVITY_10_REPORT.md`, `CSC_106_FINAL_PROJECT_OUTPUT.pdf`.
* **Error Handling:** Global `psycopg.OperationalError` -> sanitized `503`; structured `422` field errors; clear `401`/`403`/`409`/`423`/`429` responses.
* **Deployment Readiness:** `.env.example` documents `DB_SSLMODE=require`, `CORS_ORIGINS`, `JWT_SECRET`, `SMTP_*`; Flutter Web builds to `build/web` with `--dart-define=API_BASE_URL=...`. *(Verify whether panel expects a live cloud URL or local workstation demo.)*

---

## Criterion 8: Documentation, Development Methodology, and Git/GitHub (10 pts)

### What the Panel Evaluates
Complete technical documentation, clear development methodology with phase/iteration artifacts, and progressive, meaningful GitHub commits.

### Where It Connects in DermaScreen
* **Documentation:** `README.md`, `backend/README.md`, `SECURITY.md`, `evidence/LAB_ACTIVITY_10_REPORT.md`, `evidence/CSC_106_FINAL_PROJECT_OUTPUT.pdf`/`.docx`.
* **Iterative Artifacts:** Database migrations `02`–`08` and ML training notebooks `v1`–`v3` (`MobileNetV2 v0.1` -> `EfficientNetB0 v2.0/v3.0` -> `3-backbone ensemble v4.0`).
* **CRITICAL ACTION ITEM FOR GIT/GITHUB:** Currently `git log` has only 3 commits and major newer files (`admin.py`, `reviews.py`, `mailer.py`, `otp_store.py`, `google_auth.py`, `admin_page.dart`, `reviewer_page.dart`, `forgot_password_page.dart`, `profile_dialog.dart`, migrations `06–08`, `evidence/CSC_106_*`) are untracked locally. **Commit and push them in logical, descriptive commits before defense day!**

---

## Criterion 9: Presentation, Demonstration, and Defense (10 pts)

### Recommended Member Ownership Split

| Member | Role | Defense Sections & Demo Ownership |
| :--- | :--- | :--- |
| **Jed B Mendoza** | Programmer | Architecture (`Flutter -> FastAPI -> PostgreSQL`), Security & RLS (`db_for`, Argon2id, JWT, SQL injection), ML & Photo Quality Pipeline (`predictor.py`, `image_quality.py`), Live Backend/DB Demo |
| **John Hope Maribao** | Designer | UI/UX Walkthrough (`HomePage`, `ScanPage`, `ResultPage`, `ReviewerPage`, `AdminPage`), Responsive desktop/mobile viewports, Dark/Light mode, Loading/Empty/Error states |
| **Charles Arocha** | Planner | Problem Statement & Scope, Functional & Non-Functional Requirements (`FR-01`–`FR-14`, `NFR-01`–`NFR-06`), Use Case Diagram & Specifications (`UC-01`–`UC-11`) |
| **Ivan Guquib** | Planner | Actor Table, Traceability Matrix, Feature Inventory, Testing & System Check Results (21 backend tests, 7 widget tests, 57 RLS checks, `CSC_106` Appendix C findings) |

### 10-Minute Live Demo Flow
1. **Startup (1 min):** Show `GET /health` and `/docs`.
2. **Public Portal (1.5 min):** Search `"Melasma"`, filter category chips, show Medical Notice & red flags, toggle Dark Mode.
3. **Auth (1.5 min):** Show `Sign in` (`HumanCheck` CAPTCHA, Forgot password) and sign in as `patient_demo`.
4. **Patient Screening (2.5 min):** Complete `ScanPage`, demo photo quality check, submit, open `ResultPage` + edit note in `HistoryPage`.
5. **Medical Reviewer (1.5 min):** Sign in as `reviewer_demo`, show hidden patient username in `ReviewerPage`, submit `confirmed`/`corrected`, verify delete lock on patient side.
6. **Administrator (2 min):** Sign in as `admin_demo`, show **Overview**, **Users & Staff**, **Scans & Models**, and **Reports & Security**.

### Pre-Defense Checklist
- [ ] Commit and push untracked source files, migrations `06–08`, and documentation to GitHub in logical commits.
- [ ] Confirm local vs. cloud deployment expectation (`--dart-define=API_BASE_URL`, `CORS_ORIGINS`, `DB_SSLMODE=require`).
- [ ] Set `OTP_DEV_PREVIEW=true` (offline demo) or configure Gmail App Password (`SMTP_USER`, `SMTP_PASS`) in `backend/.env`.
- [ ] Prepare dummy accounts (`patient_demo`, `reviewer_demo`, `admin_demo`) and sample images (1 clear + 1 small/blurry).
- [ ] Capture screenshots `S2`–`S6` after signing in and fill in Group Number, Section, and Instructor on the CSC 106 Title Page.

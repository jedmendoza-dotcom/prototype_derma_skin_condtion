# DermaScreen — ML-Assisted Skin Condition Screening Portal

DermaScreen is a three-tier clinical web application built for **IT 110 – Web Systems and Technologies** (1st Sem. A.Y. 2026–2027) using **Flutter Web**, **FastAPI**, and **PostgreSQL**. It assists patients with guided photo + symptom skin screening, supports medical reviewer verification, and gives administrators full user, model, catalog, and security oversight.

> **Clinical Notice:** DermaScreen provides AI-assisted triage and reference information only. It is **not** a medical diagnosis and does not replace consultation with a licensed dermatologist or physician.

---

## Team Members & Roles

- **Jed B. Mendoza** — Programmer
- **John Hope Maribao** — Designer
- **Charles Arocha** — Planner
- **Ivan Guquib** — Planner

---

## System Architecture

```text
Flutter Web (Dart / Material 3)
        │  HTTPS / REST JSON + Bearer JWT + Multipart Upload
        ▼
FastAPI Backend (Python + Uvicorn)
  ├─ Auth, CAPTCHA, Gmail OTP, Argon2id & JWT Rotation
  ├─ Pillow Image Quality Gate + EXIF Metadata Stripping
  ├─ TFLite CNN Ensemble (dermascreen.tflite) + Clinical Symptom Rules
  └─ Transaction-Scoped PostgreSQL Sessions (db_for / db_report_reader)
        │  psycopg + Parameterized SQL + set_config('app.current_*')
        ▼
PostgreSQL Database (skin_classification_schema)
  └─ 13 RLS-Protected Tables · 2 Views · 5 Functions · 7 Triggers · 40 Indexes
```

---

## Implemented Features by Role

| Role | Key Capabilities |
|---|---|
| **Patient** | Browse searchable Skin Conditions Atlas (`GET /conditions`), view emergency red flags, register with Gmail OTP + CAPTCHA, sign in with lockout protection, submit 2-step photo + symptom screenings (`/scans`), view ranked AI + rule predictions, guidance, PH dermatology clinics, submit feedback, and track/export/delete personal history (`/history`). |
| **Medical Reviewer** | Access clinical review queue (`/reviews`), inspect patient screenings and predictions, submit clinical confirmation/adjustment notes, and track completed reviews. |
| **Administrator** | View system metrics & prediction breakdowns (`/admin/overview`), create/enable/disable/change roles/delete staff & patient accounts (`DELETE /admin/users/{id}`), create & edit Skin Conditions (`GET/POST/PATCH /admin/conditions`), activate/switch ML model versions (`/admin/models`), inspect security audit & login attempt logs, and view de-identified monthly reports via `v_condition_stats` (`/admin/reports`). |

---

## Security Highlights

- **Password & Token Security:** Argon2id hashing (`argon2-cffi`) with timing-attack mitigation, 15-minute HS256 JWT access tokens, and SHA-256 rotated refresh tokens.
- **Abuse Protection:** Pillow-generated CAPTCHA (`POST /auth/captcha`), 5-attempt / 3-minute account lockout, IP rate limiting, Gmail OTP verification (`POST /auth/register/*`, `/auth/forgot/*`), and strict Pydantic + SQL input validation.
- **Database Hardening:** Least-privilege DB roles (`app_service`, `report_reader`, `db_admin`), Row-Level Security (RLS) across all 13 tables, `protect_user_columns()` trigger blocking privilege escalation, and parameterized SQL (`backend/test_injection.py`, `database/dermascreen_security_test.sql`). See [SECURITY.md](SECURITY.md).

---

## Local Setup & Run

### 1. Database (PostgreSQL)
Apply the schema, security setup, seed, and migrations in order:
1. `database/dermascreen_schema.sql`
2. `database/dermascreen_security.sql`
3. `database/dermascreen_migration_02_intake.sql`
4. `database/dermascreen_migration_03_results.sql`
5. `database/dermascreen_seed_04_conditions.sql`
6. `database/dermascreen_migration_05_crud.sql`
7. `database/dermascreen_migration_06_google_auth.sql`
8. `database/dermascreen_migration_07_complete_system.sql`
9. `database/dermascreen_migration_08_otp_and_profile.sql`
10. `database/dermascreen_migration_09_admin_delete_user.sql`

### 2. Backend (FastAPI)
```bash
cd backend
python -m venv .venv
# Windows: .venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env   # Fill DB, JWT, and SMTP credentials
uvicorn main:app --reload --port 8000
```
API docs: `http://localhost:8000/docs` | Health check: `http://localhost:8000/health`

### 3. Frontend (Flutter Web)
```bash
flutter pub get
flutter run -d chrome
```
Or build for static hosting with a custom backend URL (see [DEPLOYMENT.md](DEPLOYMENT.md)):
```bash
flutter build web --release --dart-define=API_BASE_URL=https://your-api-url
```

---

## Testing & Verification

- **Backend unit tests** (image quality & rule/ML blending):
  ```bash
  python -m unittest backend/test_photo_rules.py backend/test_rules.py
  ```
- **SQL injection verification**:
  ```bash
  python backend/test_injection.py
  ```
- **Flutter static analysis & widget tests**:
  ```bash
  flutter analyze
  flutter test
  ```
- **Database RLS verification (57 checks)**: `database/dermascreen_security_test.sql` (logged in [evidence/test_output.txt](evidence/test_output.txt)).

---

## Key Documentation & Artifacts

- [SECURITY.md](SECURITY.md) — Least-privilege DB roles, RLS matrix, and audit rationale
- [DEPLOYMENT.md](DEPLOYMENT.md) — Container & cloud hosting guide (`backend/Dockerfile`, `render.yaml`)
- [evidence/METHODOLOGY_SPRINT_LOG.md](evidence/METHODOLOGY_SPRINT_LOG.md) — Agile Iterative sprint & milestone records
- [evidence/LAB_ACTIVITY_10_REPORT.md](evidence/LAB_ACTIVITY_10_REPORT.md) — Database & security verification report
- [backend/README.md](backend/README.md) — Backend endpoint & configuration quick reference

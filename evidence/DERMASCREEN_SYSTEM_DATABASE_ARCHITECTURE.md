# DermaScreen — System Architecture, ML Pipeline, Tech Stack & Database Manual

**Course:** IT 110 – Web Systems and Technologies (1st Sem. A.Y. 2026–2027)  
**Group Members:**
- **Jed B. Mendoza** — Programmer
- **John Hope Maribao** — Designer
- **Charles Arocha** — Planner
- **Ivan Guquib** — Planner

---

## 1. Programming & Query Languages

| Layer | Language | Version / Standard | Purpose |
|---|---|---|---|
| **Frontend (Web & Android)** | **Dart** | `^3.13.5` (Flutter `3.50.0`) | Material 3 UI, REST clients, form validation, secure token persistence, accessibility |
| **Backend API & ML** | **Python** | `3.12` | FastAPI endpoints, authentication/OTP, Pillow image gate, TFLite + rule inference, ML training |
| **Database** | **SQL / PL/pgSQL** | PostgreSQL (`skin_classification_schema`) | Normalized 13-table schema, RLS policies, triggers, functions, views, migrations `02`–`09` |
| **Config & Build** | **YAML / Dockerfile / Gradle / HTML** | — | Render blueprint (`render.yaml`), container (`backend/Dockerfile`), Android APK & Web bundling |

---

## 2. Libraries & Packages Used

### A. Frontend — Flutter / Dart (`pubspec.yaml`)
- `flutter` (Material 3 SDK) & `cupertino_icons: ^1.0.8`
- `http: ^1.6.0` — REST JSON requests and multipart image uploads
- `flutter_secure_storage: ^11.2.0` — encrypted storage for JWT refresh tokens & role metadata
- `shared_preferences: ^2.5.6` — Light/Dark theme persistence
- `image_picker: ^1.2.4` — device camera/gallery photo capture for skin scans & user avatars
- `url_launcher: ^6.3.3` — launching external DermNet NZ reference URLs & clinic links
- `flutter_test` & `flutter_lints: ^6.0.0` — widget testing & static lint checks

### B. Backend — Python (`backend/requirements.txt`)
- `fastapi>=0.110` & `uvicorn[standard]>=0.29` — ASGI REST API & OpenAPI documentation
- `psycopg[binary]>=3.1` — parameterized PostgreSQL queries inside transaction-scoped RLS contexts
- `PyJWT>=2.8` — HS256 JWT access token signing/verification
- `argon2-cffi>=23.1` — Argon2id hashing for user passwords and 6-digit Gmail OTPs
- `python-dotenv>=1.0` — `.env` environment variable loading
- `python-multipart>=0.0.9` — multipart form & image file upload parsing
- `Pillow>=10.3` — image verification, EXIF/GPS metadata stripping, resizing, and CAPTCHA image rendering
- `numpy>=1.26` — Laplacian variance sharpness, brightness computation, and model tensor normalization
- `ai-edge-litert>=2.0` — LiteRT/TFLite runtime executing `backend/models/dermascreen.tflite`
- Python stdlib: `smtplib`/`email` (`mailer.py`), `hmac`, `hashlib`, `secrets`, `unittest`

### C. Machine Learning Training (`ml/train_ensemble.py`, `ml/train_local.py`)
- `tensorflow` / `tensorflow.keras` — `EfficientNetB0`, `EfficientNetV2B0`, `DenseNet121`, `TFLiteConverter`
- `scikit-learn` — `accuracy_score`, `classification_report`, `confusion_matrix`
- `pandas`, `numpy`, `Pillow`, `matplotlib` — dataset curation, deduplication, and evaluation plots

---

## 3. Tools Used

- **SDKs & Runtimes:** Flutter `3.50.0` (Web + Android APK build), Python `3.12` (`.venv`), Android Gradle (`9.3.1` / AGP `9.1.1`)
- **Database Engine:** PostgreSQL (`skin_classification_schema`), `psql` / pgAdmin, `dermascreen_security_test.sql` (57 security checks)
- **External Email Service:** Gmail SMTP (`smtp.gmail.com:465`) for registration/reset/staff OTP & security notices
- **DevOps & Version Control:** Git & GitHub, Docker (`backend/Dockerfile`), Render Blueprint (`render.yaml`), `flutter test`, `flutter analyze`, Python `unittest`

---

## 4. Machine Learning & Hybrid Triage Engine

- **Unified 3-Backbone CNN Ensemble (`backend/models/dermascreen.tflite`, ~70.8 MB):**
  - Accepts `224×224×3` RGB inputs normalized to `[-1, 1]`.
  - Blends **EfficientNetB0** (`0.5` weight, fine-tuned) + **EfficientNetV2B0** (`0.1` weight) + **DenseNet121** (`0.4` weight) via custom `BatchNorm -> Dropout -> Dense(256, swish, L2) -> BatchNorm -> Dropout -> Softmax` heads.
- **7 Predicted Classes (`backend/models/labels.json`):** `acne`, `eczema`, `folliculitis`, `psoriasis`, `scabies`, `tinea`, `urticaria`.
- **Training Data & Metrics (`ml/out/metrics.json`):** Trained on `2,174` deduplicated images from **SCIN + DermNet + Fitzpatrick17k**; achieves **60.1%** single-view accuracy, **59.8%** 2x TTA accuracy, and **87.3% Top-3 accuracy**.
- **Runtime Pipeline:**
  1. **Photo Quality Gate (`image_quality.py`):** Validates JPEG/PNG/WEBP (`<= 8 MB`, shortest side `>= 300 px`), checks Laplacian blur (`BLUR_MIN = 30`) and brightness (`45–225`), strips EXIF/GPS metadata, and allows 1 retake before `description_only` fallback.
  2. **2-View TTA (`predictor.py`):** Averages CNN predictions over original and horizontally mirrored image.
  3. **Hybrid Formula (`symptom_rules.py`):**
     $$\text{Confidence} = 0.4 \times P_{\text{CNN}} + 0.6 \times P_{\text{Rules}}$$
     (Capped at `RULES_ONLY_CAP = 0.55` without a usable image; filtered by `RESULT_MIN_CONF = 0.40`.)

---

## 5. System Architecture & Integration Flow

```mermaid
flowchart LR
    subgraph Client["1. Presentation Tier (Flutter Web & Android APK)"]
        UI["Patient · Reviewer · Admin UI"]
        Vault["Camera & Secure Token Storage"]
        Svc["HTTP API Service (Bearer JWT)"]
        UI --> Vault --> Svc
    end
    subgraph API["2. Application & AI Tier (FastAPI + Python)"]
        Auth["Security Gate (Argon2id, JWT, CAPTCHA, OTP)"]
        AI["Pillow Photo Check + EXIF Strip + 40% CNN / 60% Rules"]
        DBConn["Safe DB Connector (db_for RLS Context)"]
    end
    subgraph Data["3. Data & External Services"]
        PG[("PostgreSQL (13 RLS Tables, 2 Views)")]
        Disk[("dermascreen.tflite & uploads/")]
        SMTP["Gmail SMTP (6-Digit OTP & Alerts)"]
    end
    Svc -- "Request (JSON + Photo)" --> Auth
    Auth -- "Response (JSON Results)" --> Svc
    Auth --> AI --> DBConn
    DBConn -- "SQL + RLS" --> PG
    AI -- "Load / Save" --> Disk
    Auth -- "Send OTP" --> SMTP
```

```mermaid
flowchart TD
    S1["1. Patient Register & Login (CAPTCHA + Gmail OTP + JWT)"] --> S2["2. Symptom Form + Photo Upload & Blur Check"]
    S2 --> S3["3. Strip GPS + Hybrid AI (40% TFLite CNN + 60% Rules)"]
    S3 --> S4["4. Save to PostgreSQL + View Top Matches & Clinics"]
    S4 --> S5["5. Patient History (Notes, CSV, Delete Unreviewed)"]
    S4 -. "Review Queue (Username Hidden)" .-> S6["6. Medical Reviewer: Confirm / Correct / Reject"]
    S4 -. "Admin Oversight" .-> S7["7. Admin: Users w/ OTP & Delete, Conditions CRUD, Models & Reports"]
```

---

## 6. Database Schema, Security & ERD (PostgreSQL)

- **Schema:** `skin_classification_schema` (**13 tables, 2 views, 5 functions, 5 custom ENUMs, 7 triggers**)
- **Least-Privilege Database Roles:**
  - `db_admin`: Schema/table owner (migrations & DDL only).
  - `app_service` (`app_rw_group`): Backend runtime role; `NOLOGIN`/least-privilege DML constrained by Row-Level Security (`app.current_user_id` & `app.current_role` via `set_config(..., true)` per transaction).
  - `report_reader` (`report_ro_group`): Read-only analytics role (`v_condition_stats`, `skin_conditions`, `guidance_recommendations`) with zero PII access.
- **Database Integrity & Security Triggers:**
  - `protect_user_columns()` (`BEFORE UPDATE ON users`): prevents non-admins from changing `role` or `is_active`, and prevents non-auth paths from resetting `failed_attempts`, `locked_until`, or `last_login_at`.
  - `check_reviewer_role()` (`BEFORE INSERT OR UPDATE ON medical_reviews`): ensures `reviewer_id` is an active `medical_reviewer`.
  - `set_updated_at()` on `users`, `skin_conditions`, `scan_records`, `guidance_recommendations`.
- **Views:** `v_scan_summary` (`security_invoker = true`, keeps patient `username` hidden from medical reviewers) and `v_condition_stats` (de-identified monthly stats).
- **Migrations (`database/`):** `schema` -> `security` -> `02` (intake) -> `03` (results/refs) -> `04` (conditions seed) -> `05` (scan delete RLS) -> `06` (Google auth columns) -> `07` (ensemble & guidance seed) -> `08` (Gmail OTP, password history, avatar/bio) -> `09` (admin user delete RLS).

```mermaid
erDiagram
    USERS ||--o{ AUTH_SESSIONS : "1:N (CASCADE)"
    USERS ||--o{ LOGIN_ATTEMPTS : "1:N (SET NULL)"
    USERS ||--o{ EMAIL_OTPS : "1:N (CASCADE)"
    USERS ||--o{ PASSWORD_HISTORY : "1:N (CASCADE)"
    USERS ||--o{ SCAN_RECORDS : "1:N (CASCADE)"
    USERS ||--o{ MEDICAL_REVIEWS : "1:N reviewer (RESTRICT)"
    USERS ||--o{ AUDIT_LOGS : "1:N (SET NULL)"

    SCAN_RECORDS ||--o{ REPORTED_SYMPTOMS : "1:N (CASCADE)"
    SCAN_RECORDS ||--o{ CLASSIFICATION_RESULTS : "1:N (CASCADE)"
    SCAN_RECORDS ||--o| MEDICAL_REVIEWS : "1:1 (CASCADE)"

    SKIN_CONDITIONS ||--o{ CLASSIFICATION_RESULTS : "1:N (RESTRICT)"
    SKIN_CONDITIONS ||--o{ GUIDANCE_RECOMMENDATIONS : "1:N (CASCADE)"
    SKIN_CONDITIONS ||--o{ MEDICAL_REVIEWS : "1:N final (RESTRICT)"
    MODEL_VERSIONS ||--o{ CLASSIFICATION_RESULTS : "1:N (RESTRICT)"
```

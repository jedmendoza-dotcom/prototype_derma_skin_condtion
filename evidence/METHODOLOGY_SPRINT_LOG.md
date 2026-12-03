# DermaScreen Development Methodology & Sprint Log

**Methodology Selected:** **Agile Iterative Development (Scrum-Inspired Sprints)**  
**Course:** IT 110 – Web Systems and Technologies (1st Sem. A.Y. 2026–2027)  
**Team Members & Roles:**
- **Jed B. Mendoza** — Programmer (Full-Stack Flutter Web, FastAPI, PostgreSQL RLS, ML Integration)
- **John Hope Maribao** — Designer (UI/UX Layout, Responsive Theme, Clinical Feed Cards & Accessibility)
- **Charles Arocha** — Planner (Requirements Analysis, Triage Workflow, Testing & Documentation)
- **Ivan Guquib** — Planner (Database Planning, Backlog Prioritization, Clinical Reference Mapping)

---

## 1. Methodology Rationale

Skin screening software requires rapid validation of clinical intake rules, image-quality thresholds, database privacy policies, and machine learning accuracy before moving to the next capability. An **Agile Iterative** workflow allowed the team to ship working vertical slices (`Flutter Web -> FastAPI -> PostgreSQL`) every sprint, test security and accuracy early, and refine the model and schema incrementally.

---

## 2. Product Backlog & Sprint Execution Log

| Sprint | Milestone / Focus | Key Deliverables & Code/Database Artifacts | Verification & Outcome |
|---|---|---|---|
| **Sprint 1** | Core Schema, Auth & RBAC Foundation | • Normalized PostgreSQL schema (`database/dermascreen_schema.sql`)<br>• Least-privilege DB roles (`app_service`, `report_reader`, `db_admin`) & RLS on all tables (`database/dermascreen_security.sql`)<br>• FastAPI auth (`/auth/login`, `/auth/register`, `/auth/refresh`, `/auth/logout`) with Argon2id + JWT (`backend/main.py`, `backend/security.py`, `backend/auth_store.py`)<br>• Flutter login/register shell & responsive navigation (`lib/screens/app_shell.dart`, `lib/widgets/glass_app_bar.dart`) | 57 database security assertions passing (`database/dermascreen_security_test.sql`); SQL injection check passing (`backend/test_injection.py`) |
| **Sprint 2** | 2-Step Screening Intake & Photo Quality Gate | • Intake schema extension (`database/dermascreen_migration_02_intake.sql`)<br>• Pillow blur/brightness/resolution validator & EXIF stripping (`backend/image_quality.py`, `backend/scan_rules.py`)<br>• Screening upload & symptom form (`backend/scans.py`, `lib/screens/scan_page.dart`)<br>• 1-retake fallback to symptom-only mode | 21 backend unit tests passing (`backend/test_photo_rules.py`, `backend/test_rules.py`) |
| **Sprint 3** | ML Training, Hybrid Inference & Results Pipeline | • Iterative TFLite model training (`DermaScreen_train_model.ipynb` -> `v2` -> `v3`) producing `backend/models/dermascreen.tflite` (7 classes in `backend/models/labels.json`)<br>• Rule + CNN blend (`0.4 * model + 0.6 * rules` in `backend/symptom_rules.py`, `backend/predictor.py`)<br>• Results endpoints, safety disclaimers, & PH dermatology directory (`database/dermascreen_migration_03_results.sql`, `database/dermascreen_seed_04_conditions.sql`, `backend/results.py`, `lib/screens/result_page.dart`) | `predictor.available() == True`; results ranked with minimum confidence threshold (`RESULT_MIN_CONF = 0.40`) |
| **Sprint 4** | Patient History CRUD, Feedback & Clinical Portal UI | • History persistence, resolution tracking, CSV/JSON export & soft/hard delete (`database/dermascreen_migration_05_crud.sql`, `lib/screens/history_page.dart`)<br>• Facebook-inspired responsive Light/Dark clinical feed & emergency red flags (`lib/screens/home_page.dart`) | Flutter widget & validator tests passing (`test/widget_test.dart`) |
| **Sprint 5** | Medical Reviewer Queue, Admin Dashboard, OTP & Profiles | • Reviewer clinical triage queue (`backend/reviews.py`, `lib/screens/reviewer_page.dart`)<br>• Admin overview, user/role management, model switching, audit & login attempt logs, de-identified `v_condition_stats` reporting (`backend/admin.py`, `lib/screens/admin_page.dart`, `database/dermascreen_migration_07_complete_system.sql`)<br>• Google token auth scaffold (`database/dermascreen_migration_06_google_auth.sql`, `backend/google_auth.py`) & Gmail OTP registration/reset + user avatar/profile (`database/dermascreen_migration_08_otp_and_profile.sql`, `backend/mailer.py`, `backend/otp_store.py`, `lib/screens/forgot_password_page.dart`, `lib/screens/profile_dialog.dart`) | End-to-end PostgreSQL integration verified; live SMTP mailer verified configured |
| **Sprint 6** | Rubric Hardening, Accessibility, Deployment Packaging & Final Defense Prep | • Wired Admin Skin Conditions CRUD UI (`GET/POST/PATCH /admin/conditions` in `backend/admin.py`, `lib/services/admin_service.dart`, `lib/screens/admin_page.dart`)<br>• Added Admin permanent account deletion with RLS self-delete guard & FK integrity (`database/dermascreen_migration_09_admin_delete_user.sql`, `DELETE /admin/users/{id}`)<br>• Eliminated placeholder condition image 404s via asset manifest check (`lib/widgets/smart_image.dart`)<br>• Added screen-reader `Semantics` labels across navigation, clinical feed, screening intake, and admin dashboard<br>• Added container & PaaS deployment manifests (`backend/Dockerfile`, `render.yaml`, `DEPLOYMENT.md`) and updated `.gitignore` & `README.md` | `flutter analyze`, `flutter test`, `flutter build web --release`, `flutter build apk --release`, and backend unit tests re-verified cleanly |

---

## 3. Roles & Ownership Matrix (For Defense)

| Team Member | Role | Primary Ownership During Live Demo |
|---|---|---|
| **Jed B. Mendoza** | Programmer | Architecture (`Flutter Web -> FastAPI -> PostgreSQL`), JWT/Argon2id/RLS security, TFLite + rule blending engine, Admin/Reviewer APIs |
| **John Hope Maribao** | Designer | Responsive Light/Dark layout, clinical feed & cards, CAPTCHA & accessible `Semantics` UI, loading/empty/error states |
| **Charles Arocha** | Planner | User problem statement, functional scope, patient screening & OTP flows, QA & security test verification |
| **Ivan Guquib** | Planner | PostgreSQL 13-table data model, clinical conditions catalog & DermNet references, sprint tracking & documentation |

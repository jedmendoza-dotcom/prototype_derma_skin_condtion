# DermaScreen Deployment Guide

This guide covers deploying the full **Flutter Web -> FastAPI -> PostgreSQL** stack to a publicly accessible environment using the included [backend/Dockerfile](backend/Dockerfile) and [render.yaml](render.yaml).

---

## 1. PostgreSQL Database Setup

1. Provision a PostgreSQL 16+ database (e.g., Render PostgreSQL, Railway PostgreSQL, or Supabase).
2. Run the schema, roles/RLS security setup, seed data, and migrations **in order**:
   1. `database/dermascreen_schema.sql`
   2. `database/dermascreen_security.sql` (sets `app_service`, `report_reader`, `db_admin`, grants, and Row-Level Security across all 13 tables)
   3. `database/dermascreen_migration_02_intake.sql`
   4. `database/dermascreen_migration_03_results.sql`
   5. `database/dermascreen_seed_04_conditions.sql`
   6. `database/dermascreen_migration_05_crud.sql`
   7. `database/dermascreen_migration_06_google_auth.sql`
   8. `database/dermascreen_migration_07_complete_system.sql`
   9. `database/dermascreen_migration_08_otp_and_profile.sql`
   10. `database/dermascreen_migration_09_admin_delete_user.sql`
3. Verify RLS enforcement by running `database/dermascreen_security_test.sql`.

---

## 2. FastAPI Backend Deployment (Render / Railway / Docker)

The backend includes [backend/Dockerfile](backend/Dockerfile) and [render.yaml](render.yaml).

### Option A: Render Blueprint (`render.yaml`)
1. Push the repository to GitHub (`main` branch).
2. In the Render Dashboard, choose **New + -> Blueprint** and connect the repository.
3. Configure the required secret environment variables (`sync: false` in `render.yaml`):
   - `DB_USER` (`app_service`)
   - `DB_PASSWORD` (the `app_service` PostgreSQL role password)
   - `CORS_ORIGINS` (your deployed Flutter Web origin, e.g., `https://dermascreen.vercel.app`)
   - `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM` (Gmail address and App Password for OTP delivery)
4. Optional environment variables:
   - `DB_REPORT_USER` and `DB_REPORT_PASSWORD` (`report_reader` role for `/admin/reports`)
   - `OTP_DEV_PREVIEW=false` (keep `false` in production; `true` only for local/staging without SMTP)

### Option B: Standalone Docker Container
```bash
cd backend
docker build -t dermascreen-api .
docker run -p 8000:8000 --env-file .env dermascreen-api
```

### Verify Backend Deployment
- Open `https://<your-api-domain>/health` -> expects `{"status":"ok","database":"connected"}`.
- Open `https://<your-api-domain>/conditions` -> returns active skin conditions from PostgreSQL.

---

## 3. Flutter Web Frontend Deployment (Vercel / Netlify / Firebase Hosting)

Build the production web bundle pointing `API_BASE_URL` at your deployed FastAPI URL (see `AuthService.baseUrl` in `lib/services/auth_service.dart`):

```bash
flutter pub get
flutter build web --release --dart-define=API_BASE_URL=https://<your-api-domain>
```

Deploy the generated `build/web` directory to Vercel, Netlify, or Firebase Hosting, and add that exact hosted origin to `CORS_ORIGINS` on the backend.

---

## 4. Production Pre-Flight Checklist

- [ ] `DB_SSLMODE=require` on hosted PostgreSQL.
- [ ] `JWT_SECRET` is a strong random secret (not a placeholder).
- [ ] `CORS_ALLOW_LOCALHOST=false` and `CORS_ORIGINS` matches the exact frontend origin.
- [ ] `REQUIRE_CAPTCHA=true` and `REQUIRE_EMAIL_OTP=true`.
- [ ] `OTP_DEV_PREVIEW=false` when SMTP is configured.
- [ ] `backend/.env` and `backend/uploads/` are excluded by `.gitignore`.

"""DermaScreen API (FastAPI).

Run from this folder:   uvicorn main:app --reload --port 8000
Swagger UI (try every endpoint in the browser):   http://localhost:8000/docs
"""
from dotenv import load_dotenv

load_dotenv()  # reads backend/.env (never committed to Git)

import io
import os
import time
import uuid
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path

import jwt
import psycopg
from fastapi import Depends, FastAPI, File, HTTPException, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from PIL import Image, ImageOps

import admin as admin_routes
import auth_store as store
import google_auth
import image_quality as iq
import mailer
import otp_store
import reviews as review_routes
import security
from auth_queries import get_user_for_login
from db import db_for
from results import make_router as make_results_router
from scans import make_router as make_scans_router
from schemas import (
    AccessOut,
    ForgotLookupIn,
    ForgotOtpRequestIn,
    ForgotOtpVerifyIn,
    ForgotResetIn,
    GoogleAuthIn,
    LoginIn,
    PasswordChangeIn,
    ProfileUpdateIn,
    RefreshIn,
    RegisterIn,
    RegisterOtpRequestIn,
    RegisterOtpVerifyIn,
    TokenOut,
    UserOut,
)

S = "skin_classification_schema"

app = FastAPI(title="DermaScreen API", version="0.2.0")

# --- CORS: lets the Flutter web app (a different port) call this API -----------
_origins = [o.strip() for o in os.environ.get("CORS_ORIGINS", "").split(",") if o.strip()]
_localhost_regex = (
    r"^http://(localhost|127\.0\.0\.1)(:\d+)?$"
    if os.environ.get("CORS_ALLOW_LOCALHOST", "true").lower() == "true" else None
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=_origins,
    allow_origin_regex=_localhost_regex,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PATCH", "DELETE"],
    allow_headers=["Authorization", "Content-Type"],
)

# Simple per-IP registration window (in-memory rate guard; complements DB login_attempts).
_REG_HITS: dict[str, list[float]] = defaultdict(list)


def _require_captcha() -> bool:
    return os.environ.get("REQUIRE_CAPTCHA", "true").lower() == "true"


def _require_email_otp() -> bool:
    return os.environ.get("REQUIRE_EMAIL_OTP", "true").lower() == "true"


def _otp_dev_preview() -> bool:
    return os.environ.get("OTP_DEV_PREVIEW", "false").lower() == "true"


def _upload_root() -> Path:
    return Path(os.environ.get("UPLOAD_DIR", "uploads")).resolve()


def _check_captcha(token: str | None, answer: str | None) -> None:
    if not _require_captcha():
        return
    if not security.verify_captcha_challenge(token, answer):
        raise HTTPException(status_code=400, detail="Verification characters did not match or expired. Please refresh and try again.")


def _check_register_rate(ip: str | None) -> None:
    if not ip:
        return
    now = time.monotonic()
    recent = [t for t in _REG_HITS[ip] if now - t < 3600]
    _REG_HITS[ip] = recent
    if len(recent) >= store.REG_IP_LIMIT:
        raise HTTPException(status_code=429, detail="Too many account registrations from this IP. Please try again later.")
    recent.append(now)


def _user_out(row) -> UserOut:
    avatar_path = row[11] if len(row) > 11 else None
    avatar_ver = Path(avatar_path).stem[:10] if avatar_path else None
    return UserOut(
        user_id=row[0],
        username=row[1],
        first_name=row[2],
        last_name=row[3],
        role=row[4],
        middle_name=row[5],
        contact_number=row[6],
        age=row[7],
        email=row[8],
        auth_provider=row[9] or "local",
        bio=row[10] if len(row) > 10 else None,
        has_avatar=bool(avatar_path),
        avatar_url=f"/auth/avatar?v={avatar_ver}" if avatar_path else None,
    )


@app.exception_handler(psycopg.OperationalError)
async def database_unavailable(request: Request, exc: psycopg.OperationalError):
    # Never send the real database error (host names, user names) to the client.
    return JSONResponse(status_code=503, content={"detail": "Database unavailable. Please try again."})


def _ip(request: Request) -> str | None:
    # Behind a reverse proxy (Render/Railway) configure uvicorn --proxy-headers instead.
    return request.client.host if request.client else None


# --- Root & Health check ---------------------------------------------------------
@app.get("/", tags=["system"])
def root():
    return {
        "message": "DermaScreen API is running",
        "docs": "/docs",
        "health": "/health",
    }


@app.get("/health", tags=["system"])
def health():
    with db_for(None, "auth") as conn:
        conn.execute("SELECT 1")
    return {"status": "ok", "database": "connected"}


# --- Conditions catalog ----------------------------------------------------------
@app.get("/conditions", tags=["conditions"])
def list_conditions():
    with db_for(None, "auth") as conn:
        rows = conn.execute(
            f"SELECT condition_id, code, name, category, description, common_signs, "
            f"       image_path, reference_url, reference_source, is_active "
            f"FROM {S}.skin_conditions WHERE is_active ORDER BY condition_id"
        ).fetchall()
    return [
        {
            "condition_id": r[0],
            "code": r[1],
            "name": r[2],
            "category": r[3],
            "description": r[4],
            "common_signs": r[5] or [],
            "image_path": r[6],
            "reference_url": r[7],
            "reference_source": r[8],
            "is_active": r[9],
        }
        for r in rows
    ]


@app.get("/conditions/{condition_id}", tags=["conditions"])
def get_condition(condition_id: int):
    with db_for(None, "auth") as conn:
        r = conn.execute(
            f"SELECT condition_id, code, name, category, description, common_signs, "
            f"       image_path, reference_url, reference_source, is_active "
            f"FROM {S}.skin_conditions WHERE condition_id = %s",
            (condition_id,),
        ).fetchone()
    if not r:
        raise HTTPException(status_code=404, detail="Skin condition not found.")
    return {
        "condition_id": r[0],
        "code": r[1],
        "name": r[2],
        "category": r[3],
        "description": r[4],
        "common_signs": r[5] or [],
        "image_path": r[6],
        "reference_url": r[7],
        "reference_source": r[8],
        "is_active": r[9],
    }


# --- CAPTCHA ---------------------------------------------------------------------
@app.get("/auth/captcha", tags=["auth"])
def get_captcha():
    return security.make_captcha_challenge()


# --- Register (with Gmail OTP verification) -------------------------------------
def _send_otp_or_preview(*, email: str, first_name: str, purpose: str, code: str) -> str | None:
    if mailer.is_configured():
        try:
            mailer.send_otp_email(
                email,
                first_name=first_name,
                purpose=purpose,
                code=code,
                expires_minutes=otp_store.OTP_EXPIRE_MINUTES,
            )
            return None
        except mailer.MailSendError as e:
            if not _otp_dev_preview():
                raise HTTPException(status_code=503, detail=str(e))
            return code
    if _otp_dev_preview():
        return code
    raise HTTPException(
        status_code=503,
        detail="Gmail OTP delivery is not configured on the server. Set SMTP_USER and SMTP_PASS (Gmail App Password) in backend/.env.",
    )


def _otp_error_detail(res: dict) -> str:
    reason = res.get("reason")
    if reason == "wrong":
        left = res.get("attempts_left", 0)
        return f"The code is incorrect. {left} {'try' if left == 1 else 'tries'} left."
    if reason == "cancelled":
        return "Too many wrong tries. This code is cancelled. Ask for a new code."
    if reason == "expired":
        return "This code has expired. Ask for a new code."
    return "There is no active code. Ask for a new code."


@app.post("/auth/register/request-otp", tags=["auth"])
def register_request_otp(body: RegisterOtpRequestIn, request: Request):
    ip = _ip(request)
    _check_register_rate(ip)
    _check_captcha(body.captcha_token, body.captcha_answer)
    with db_for(None, "auth") as conn:
        if store.find_user_by_email(conn, body.email):
            raise HTTPException(status_code=409, detail="That Gmail/email is already registered.")
        cooldown, resends_left = otp_store.resend_state(conn, body.email, "register")
        if cooldown > 0:
            raise HTTPException(status_code=429, detail=f"Please wait {cooldown} seconds before asking for a new code.")
        if resends_left <= 0:
            raise HTTPException(status_code=429, detail="Too many OTP requests. Please wait 15 minutes and try again.")
        code, expires_in = otp_store.issue_otp(conn, email=body.email, purpose="register")
        dev_code = _send_otp_or_preview(email=body.email, first_name="", purpose="register", code=code)
        store.audit(conn, None, "user.register_otp_sent", ip)
    out = {
        "sent": True,
        "masked_email": otp_store.mask_email(body.email),
        "expires_in": expires_in,
        "cooldown_seconds": otp_store.OTP_COOLDOWN_SECONDS,
        "resends_left": max(0, resends_left - 1),
    }
    if dev_code is not None:
        out["dev_code"] = dev_code
    return out


@app.post("/auth/register/verify-otp", tags=["auth"])
def register_verify_otp(body: RegisterOtpVerifyIn, request: Request):
    ip = _ip(request)
    with db_for(None, "auth") as conn:
        res = otp_store.verify_otp(conn, email=body.email, purpose="register", code=body.code)
        if not res["ok"]:
            store.audit(conn, None, "user.register_otp_failed", ip)
            token = None
        else:
            token = otp_store.make_verified_token(email=body.email, purpose="register", otp_id=res.get("otp_id"))
            store.audit(conn, None, "user.register_otp_verified", ip)
    if not res["ok"]:
        raise HTTPException(status_code=400, detail=_otp_error_detail(res))
    return {"verified": True, "otp_token": token}


@app.post("/auth/register", status_code=201, tags=["auth"])
def register(body: RegisterIn, request: Request):
    ip = _ip(request)
    _check_register_rate(ip)
    if _require_email_otp():
        if not body.email:
            raise HTTPException(status_code=422, detail=[{"loc": ["body", "email"], "msg": "Gmail address is required", "type": "value_error"}])
        if not otp_store.verify_verified_token(body.otp_token, email=body.email, purpose="register"):
            raise HTTPException(status_code=400, detail="Verify your Gmail OTP code first before creating your account.")
    else:
        _check_captcha(body.captcha_token, body.captcha_answer)

    data = body.model_dump(exclude={"password", "consent", "captcha_token", "captcha_answer", "otp_token"})
    data["password_hash"] = security.hash_password(body.password)
    try:
        with db_for(None, "auth") as conn:          # registration can only ever create a 'patient'
            user_id = store.create_user(conn, data)
            store.audit(conn, user_id, "user.registered", ip)
    except psycopg.errors.UniqueViolation as exc:
        cname = (exc.diag.constraint_name or "").lower() if exc.diag else ""
        if "email" in cname:
            raise HTTPException(status_code=409, detail="That Gmail/email is already registered.")
        raise HTTPException(status_code=409, detail="That username is already taken.")
    return {"user_id": user_id, "message": "Account created. You can now sign in."}


# --- Forgot Password (Username Lookup -> Gmail OTP -> Change Password) ----------
@app.post("/auth/forgot/lookup", tags=["auth"])
def forgot_lookup(body: ForgotLookupIn, request: Request):
    _check_captcha(body.captcha_token, body.captcha_answer)
    with db_for(None, "auth") as conn:
        row = store.find_user_for_forgot(conn, body.username)
        store.audit(conn, row[0] if row else None, "user.forgot_lookup", _ip(request))
    if not row or not row[5]:
        return {
            "found": False,
            "username": body.username.strip(),
            "message": "No active account matched that username.",
        }
    _uid, uname, first_name, last_name, email, _active = row
    return {
        "found": True,
        "username": uname,
        "display_name": f"{first_name} {last_name}".strip(),
        "has_email": bool(email),
        "masked_email": otp_store.mask_email(email) if email else None,
        "message": (
            f"Account found. We will send a 6-digit code to {otp_store.mask_email(email)}."
            if email
            else "This account has no Gmail/email address on file. Please contact an administrator."
        ),
    }


@app.post("/auth/forgot/request-otp", tags=["auth"])
def forgot_request_otp(body: ForgotOtpRequestIn, request: Request):
    ip = _ip(request)
    with db_for(None, "auth") as conn:
        row = store.find_user_for_forgot(conn, body.username)
        if not row or not row[5]:
            raise HTTPException(status_code=404, detail="No active account found for that username.")
        user_id, _uname, first_name, _last_name, email, _active = row
        if not email:
            raise HTTPException(status_code=400, detail="This account does not have a Gmail/email address for recovery.")
        cooldown, resends_left = otp_store.resend_state(conn, email, "reset")
        if cooldown > 0:
            raise HTTPException(status_code=429, detail=f"Please wait {cooldown} seconds before asking for a new code.")
        if resends_left <= 0:
            raise HTTPException(status_code=429, detail="Too many reset codes requested. Please wait 15 minutes and try again.")
        code, expires_in = otp_store.issue_otp(conn, email=email, purpose="reset", user_id=user_id)
        dev_code = _send_otp_or_preview(email=email, first_name=first_name, purpose="reset", code=code)
        store.audit(conn, user_id, "user.forgot_otp_sent", ip)
    out = {
        "sent": True,
        "masked_email": otp_store.mask_email(email),
        "expires_in": expires_in,
        "cooldown_seconds": otp_store.OTP_COOLDOWN_SECONDS,
        "resends_left": max(0, resends_left - 1),
    }
    if dev_code is not None:
        out["dev_code"] = dev_code
    return out


@app.post("/auth/forgot/verify-otp", tags=["auth"])
def forgot_verify_otp(body: ForgotOtpVerifyIn, request: Request):
    ip = _ip(request)
    with db_for(None, "auth") as conn:
        row = store.find_user_for_forgot(conn, body.username)
        if not row or not row[5] or not row[4]:
            raise HTTPException(status_code=404, detail="No active recovery account found.")
        user_id, _uname, _first, _last, email, _active = row
        res = otp_store.verify_otp(conn, email=email, purpose="reset", code=body.code)
        if not res["ok"]:
            store.audit(conn, user_id, "user.forgot_otp_failed", ip)
            reset_token = None
        else:
            reset_token = otp_store.make_verified_token(
                email=email,
                purpose="reset",
                user_id=user_id,
                otp_id=res.get("otp_id"),
            )
            store.audit(conn, user_id, "user.forgot_otp_verified", ip)
    if not res["ok"]:
        raise HTTPException(status_code=400, detail=_otp_error_detail(res))
    return {"verified": True, "reset_token": reset_token}


@app.post("/auth/forgot/reset-password", tags=["auth"])
def forgot_reset_password(body: ForgotResetIn, request: Request):
    ip = _ip(request)
    with db_for(None, "auth") as conn:
        row = store.find_user_for_forgot(conn, body.username)
        if not row or not row[5] or not row[4]:
            raise HTTPException(status_code=404, detail="Account not found.")
        user_id, _uname, first_name, _last, email, _active = row
        if not otp_store.verify_verified_token(
            body.reset_token,
            email=email,
            purpose="reset",
            user_id=user_id,
        ):
            raise HTTPException(status_code=400, detail="Verification expired or invalid. Please verify your Gmail OTP again.")
        if store.password_recently_used(conn, user_id, body.new_password, security.verify_password):
            raise HTTPException(status_code=400, detail="You cannot reuse a recent password. Choose a different password.")
        new_hash = security.hash_password(body.new_password)
        store.update_password_hash(conn, user_id, new_hash)
        store.reset_counters(conn, user_id)
        store.revoke_all_sessions(conn, user_id)
        store.audit(conn, user_id, "user.password_reset", ip)
    mailer.send_password_changed_email(email, first_name=first_name, ip=ip)
    return {"message": "Password changed successfully. You can now sign in with your new password."}


# --- Login (5 failed attempts -> locked for 3 minutes; remember me = 7 days) -------------
def _locked(until: datetime):
    secs = max(1, int((until - datetime.now(timezone.utc)).total_seconds()) + 1)
    return HTTPException(status_code=423, detail={
        "message": "Too many failed attempts. Sign-in is locked.", "locked_seconds": secs})


def _issue_tokens(
    conn,
    *,
    user_id: int,
    role: str,
    username_for_attempt: str,
    remember_me: bool,
    request: Request,
    ip: str | None,
    audit_action: str,
) -> TokenOut:
    refresh_token = security.new_refresh_token()
    store.prune_expired_sessions(conn, user_id)
    store.mark_login_success(conn, user_id)
    store.record_attempt(conn, user_id, username_for_attempt, ip, True)
    session_id, expires_at = store.create_session(
        conn,
        user_id,
        security.hash_token(refresh_token),
        remember_me,
        request.headers.get("user-agent"),
        ip,
    )
    store.audit(conn, user_id, audit_action, ip)
    p = store.get_profile(conn, user_id)
    return TokenOut(
        access_token=security.make_access_token(user_id, role, session_id),
        refresh_token=refresh_token,
        expires_in=security.access_minutes() * 60,
        refresh_expires_at=expires_at.isoformat(),
        user=_user_out(p),
    )


@app.post("/auth/login", response_model=TokenOut, tags=["auth"])
def login(body: LoginIn, request: Request):
    ip = _ip(request)
    _check_captcha(body.captcha_token, body.captcha_answer)

    with db_for(None, "auth") as conn:
        if store.count_recent_failures_from_ip(conn, ip) >= store.IP_LIMIT:
            raise HTTPException(status_code=429, detail="Too many attempts. Please wait a few minutes.")

    row = get_user_for_login(body.username)          # parameterized lookup (auth_queries.py)

    if row is None or not row[3]:                    # unknown or deactivated account
        security.burn_time(body.password)            # same response time as a real account
        with db_for(None, "auth") as conn:
            store.record_attempt(conn, None, body.username, ip, False)
        raise HTTPException(status_code=401, detail={"message": "Incorrect username or password."})

    user_id, pw_hash, role, _active, fails, locked_until = row
    now = datetime.now(timezone.utc)

    if locked_until is not None and locked_until > now:
        raise _locked(locked_until)                  # still locked: do not even check the password
    if locked_until is not None or fails >= store.MAX_ATTEMPTS:
        with db_for(None, "auth") as conn:           # lock has expired: fresh start
            store.reset_counters(conn, user_id)

    if pw_hash is None or not security.verify_password(pw_hash, body.password):
        if pw_hash is None:
            security.burn_time(body.password)
        with db_for(None, "auth") as conn:
            failed, until = store.register_failure(conn, user_id)
            store.record_attempt(conn, user_id, body.username, ip, False)
        if until is not None and failed >= store.MAX_ATTEMPTS:
            raise _locked(until)
        raise HTTPException(status_code=401, detail={
            "message": "Incorrect username or password.",
            "attempts_left": store.MAX_ATTEMPTS - failed})

    with db_for(None, "auth") as conn:
        return _issue_tokens(
            conn,
            user_id=user_id,
            role=role,
            username_for_attempt=body.username,
            remember_me=body.remember_me,
            request=request,
            ip=ip,
            audit_action="user.login",
        )


# --- Google Sign-In OAuth 2.0 ----------------------------------------------------
@app.post("/auth/google", response_model=TokenOut, tags=["auth"])
def google_login(body: GoogleAuthIn, request: Request):
    ip = _ip(request)
    try:
        info = google_auth.verify_id_token(body.id_token)
    except google_auth.GoogleAuthUnavailable as e:
        raise HTTPException(status_code=503, detail=str(e))
    except google_auth.InvalidGoogleToken as e:
        raise HTTPException(status_code=401, detail=str(e))

    with db_for(None, "auth") as conn:
        existing = store.find_user_by_google_sub(conn, info["sub"])
        if existing:
            user_id, uname, role, is_active = existing
            if not is_active:
                raise HTTPException(status_code=403, detail="This account has been deactivated.")
        else:
            by_email = store.find_user_by_email(conn, info["email"])
            if by_email:
                user_id, uname, role, is_active, _ = by_email
                if not is_active:
                    raise HTTPException(status_code=403, detail="This account has been deactivated.")
                store.link_google_account(conn, user_id, info["sub"], info["email"])
            else:
                user_id, uname = store.create_google_user(
                    conn,
                    google_sub=info["sub"],
                    email=info["email"],
                    first_name=info["given_name"],
                    last_name=info["family_name"],
                )
                role = "patient"
                store.audit(conn, user_id, "user.registered_google", ip)

        return _issue_tokens(
            conn,
            user_id=user_id,
            role=role,
            username_for_attempt=uname,
            remember_me=body.remember_me,
            request=request,
            ip=ip,
            audit_action="user.login_google",
        )


# --- Token refresh (with refresh token rotation) ---------------------------------
@app.post("/auth/refresh", response_model=AccessOut, tags=["auth"])
def refresh(body: RefreshIn):
    with db_for(None, "auth") as conn:
        row = store.find_session_by_refresh(conn, security.hash_token(body.refresh_token))
        if row is None:
            raise HTTPException(status_code=401, detail="Session expired. Please sign in again.")
        session_id, user_id, role, remember_me = row
        new_refresh = security.new_refresh_token()
        new_sid = store.rotate_session_token(
            conn, session_id, user_id, security.hash_token(new_refresh), remember_me
        )
        store.prune_expired_sessions(conn, user_id)
    return AccessOut(
        access_token=security.make_access_token(user_id, role, new_sid),
        expires_in=security.access_minutes() * 60,
        refresh_token=new_refresh,
    )


# --- Who is calling? (used by every protected endpoint) --------------------------
_bearer = HTTPBearer(auto_error=False)


def current_user(creds: HTTPAuthorizationCredentials | None = Depends(_bearer)) -> dict:
    unauthorized = HTTPException(status_code=401, detail="Not signed in or session expired.",
                                 headers={"WWW-Authenticate": "Bearer"})
    if creds is None:
        raise unauthorized
    try:
        payload = security.decode_access_token(creds.credentials)
        user_id, role, session_id = int(payload["sub"]), str(payload["role"]), int(payload["sid"])
    except (jwt.PyJWTError, KeyError, ValueError):
        raise unauthorized
    with db_for(user_id, role) as conn:              # also proves the session was not logged out
        if not store.session_is_active(conn, session_id, user_id):
            raise unauthorized
    return {"user_id": user_id, "role": role, "session_id": session_id}


@app.get("/auth/me", response_model=UserOut, tags=["auth"])
def me(user: dict = Depends(current_user)):
    with db_for(user["user_id"], user["role"]) as conn:
        p = store.get_profile(conn, user["user_id"])
    if p is None:
        raise HTTPException(status_code=401, detail="Account is not active.")
    return _user_out(p)


@app.patch("/auth/profile", response_model=UserOut, tags=["auth"])
def update_my_profile(body: ProfileUpdateIn, request: Request, user: dict = Depends(current_user)):
    with db_for(user["user_id"], user["role"]) as conn:
        store.update_profile(conn, user["user_id"], body.model_dump())
        store.audit(conn, user["user_id"], "user.profile_updated", _ip(request))
        p = store.get_profile(conn, user["user_id"])
    if p is None:
        raise HTTPException(status_code=404, detail="Account not found.")
    return _user_out(p)


@app.post("/auth/avatar", response_model=UserOut, tags=["auth"])
def upload_avatar(request: Request, photo: UploadFile = File(...), user: dict = Depends(current_user)):
    data = photo.file.read(iq.MAX_BYTES + 1)
    try:
        img = iq.load(data)
    except iq.BadImage as e:
        raise HTTPException(status_code=400, detail=str(e))
    fitted = ImageOps.fit(img, (512, 512), method=Image.Resampling.LANCZOS)
    buf = io.BytesIO()
    fitted.save(buf, format="JPEG", quality=88)

    rel_path = f"avatars/{user['user_id']}_{uuid.uuid4().hex}.jpg"
    root = _upload_root()
    target = (root / rel_path).resolve()
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(buf.getvalue())

    old_rel = None
    try:
        with db_for(user["user_id"], user["role"]) as conn:
            old_rel = store.get_avatar_path(conn, user["user_id"])
            store.update_avatar_path(conn, user["user_id"], rel_path)
            store.audit(conn, user["user_id"], "user.avatar_updated", _ip(request))
            p = store.get_profile(conn, user["user_id"])
    except Exception:
        target.unlink(missing_ok=True)
        raise
    if old_rel and old_rel != rel_path:
        old_target = (root / old_rel).resolve()
        if old_target.is_relative_to(root):
            old_target.unlink(missing_ok=True)
    if p is None:
        raise HTTPException(status_code=404, detail="Account not found.")
    return _user_out(p)


@app.get("/auth/avatar", tags=["auth"])
def get_my_avatar(user: dict = Depends(current_user)):
    with db_for(user["user_id"], user["role"]) as conn:
        rel_path = store.get_avatar_path(conn, user["user_id"])
    if not rel_path:
        raise HTTPException(status_code=404, detail="No profile picture uploaded.")
    root = _upload_root()
    target = (root / rel_path).resolve()
    if not target.is_relative_to(root) or not target.is_file():
        raise HTTPException(status_code=404, detail="Profile picture file missing.")
    return Response(content=target.read_bytes(), media_type="image/jpeg")


@app.post("/auth/password", tags=["auth"])
def change_password(body: PasswordChangeIn, request: Request, user: dict = Depends(current_user)):
    ip = _ip(request)
    email = None
    first_name = ""
    with db_for(user["user_id"], user["role"]) as conn:
        current_hash = store.get_password_hash(conn, user["user_id"])
        if current_hash is not None:
            if not body.current_password or not security.verify_password(current_hash, body.current_password):
                raise HTTPException(status_code=401, detail="Current password is incorrect.")
        if store.password_recently_used(conn, user["user_id"], body.new_password, security.verify_password):
            raise HTTPException(status_code=400, detail="You cannot reuse a recent password. Choose a different password.")
        new_hash = security.hash_password(body.new_password)
        store.update_password_hash(conn, user["user_id"], new_hash)
        store.audit(conn, user["user_id"], "user.password_changed", ip)
        p = store.get_profile(conn, user["user_id"])
        if p:
            first_name = p[2]
            email = p[8]
    if email:
        mailer.send_password_changed_email(email, first_name=first_name, ip=ip)
    return {"message": "Password updated."}


@app.post("/auth/logout", tags=["auth"])
def logout(user: dict = Depends(current_user)):
    with db_for(user["user_id"], user["role"]) as conn:
        store.revoke_session(conn, user["session_id"], user["user_id"])
    return {"message": "Signed out."}


# --- Routers ---------------------------------------------------------------------
app.include_router(make_scans_router(current_user))
app.include_router(make_results_router(current_user))
app.include_router(review_routes.make_router(current_user))
app.include_router(admin_routes.make_router(current_user))

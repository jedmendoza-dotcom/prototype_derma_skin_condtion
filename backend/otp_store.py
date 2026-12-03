"""One-time password (OTP) lifecycle modeled after bruteforce_lab/php/otp.php.

6-digit random codes stored hashed (Argon2), single-use, 10-minute TTL,
max 3 wrong attempts (cancels code), 60-second resend cooldown, max 3 resends
per 15 minutes, plus short-lived HMAC verification tokens after OTP success.
"""
import base64
import hashlib
import hmac
import json
import os
import secrets
from datetime import datetime, timezone

from fastapi import HTTPException

import mailer
import security

S = "skin_classification_schema"

OTP_MAX_ATTEMPTS = 3
OTP_COOLDOWN_SECONDS = 60
OTP_RESEND_LIMIT = 3
OTP_RESEND_WINDOW_MINUTES = 15
OTP_EXPIRE_MINUTES = 10
_VERIFIED_TOKEN_TTL = 15 * 60


def mask_email(email: str) -> str:
    if "@" not in email:
        return "***"
    local, domain = email.split("@", 1)
    if len(local) <= 1:
        masked_local = "*"
    elif len(local) == 2:
        masked_local = local[0] + "*"
    else:
        masked_local = local[0] + ("*" * min(len(local) - 2, 6)) + local[-1]
    return f"{masked_local}@{domain}"


def resend_state(conn, email: str, purpose: str) -> tuple[int, int]:
    """Returns (cooldown_seconds, resends_left)."""
    row = conn.execute(
        f"SELECT "
        f"  EXTRACT(EPOCH FROM (now() - MAX(created_at))), "
        f"  count(*) FILTER (WHERE created_at >= now() - interval '{OTP_RESEND_WINDOW_MINUTES} minutes') "
        f"FROM {S}.email_otps "
        "WHERE lower(email) = lower(%s) AND purpose = %s",
        (email, purpose),
    ).fetchone()
    elapsed, recent_count = row if row else (None, 0)
    cooldown = 0
    if elapsed is not None and elapsed < OTP_COOLDOWN_SECONDS:
        cooldown = max(1, int(OTP_COOLDOWN_SECONDS - float(elapsed)) + 1)
    resends_left = max(0, (1 + OTP_RESEND_LIMIT) - int(recent_count or 0))
    return cooldown, resends_left


def issue_otp(conn, *, email: str, purpose: str, user_id: int | None = None) -> tuple[str, int]:
    """Cancel active OTPs for (email, purpose), issue a new hashed 6-digit OTP."""
    conn.execute(
        f"UPDATE {S}.email_otps SET status = 'cancelled' "
        "WHERE lower(email) = lower(%s) AND purpose = %s AND status = 'active'",
        (email, purpose),
    )
    code = f"{secrets.randbelow(1_000_000):06d}"
    code_hash = security.hash_password(code)
    conn.execute(
        f"INSERT INTO {S}.email_otps (user_id, email, purpose, code_hash, expires_at, attempts, status) "
        f"VALUES (%s, lower(%s), %s, %s, now() + interval '{OTP_EXPIRE_MINUTES} minutes', 0, 'active')",
        (user_id, email, purpose, code_hash),
    )
    return code, OTP_EXPIRE_MINUTES * 60


def verify_otp(conn, *, email: str, purpose: str, code: str) -> dict:
    """Verify 6-digit code with max 3 attempts and single-use consumption."""
    row = conn.execute(
        f"SELECT otp_id, user_id, code_hash, expires_at, attempts "
        f"FROM {S}.email_otps "
        "WHERE lower(email) = lower(%s) AND purpose = %s AND status = 'active' "
        "ORDER BY otp_id DESC LIMIT 1",
        (email, purpose),
    ).fetchone()
    if row is None:
        return {"ok": False, "reason": "none", "attempts_left": 0}

    otp_id, user_id, code_hash, expires_at, attempts = row
    if expires_at < datetime.now(timezone.utc):
        conn.execute(
            f"UPDATE {S}.email_otps SET status = 'expired' WHERE otp_id = %s",
            (otp_id,),
        )
        return {"ok": False, "reason": "expired", "attempts_left": 0}

    cleaned = code.strip()
    if len(cleaned) == 6 and cleaned.isdigit() and security.verify_password(code_hash, cleaned):
        conn.execute(
            f"UPDATE {S}.email_otps SET status = 'used' WHERE otp_id = %s",
            (otp_id,),
        )
        return {"ok": True, "reason": "ok", "otp_id": otp_id, "user_id": user_id, "attempts_left": OTP_MAX_ATTEMPTS}

    next_attempts = int(attempts) + 1
    next_status = "cancelled" if next_attempts >= OTP_MAX_ATTEMPTS else "active"
    conn.execute(
        f"UPDATE {S}.email_otps SET attempts = %s, status = %s WHERE otp_id = %s",
        (next_attempts, next_status, otp_id),
    )
    return {
        "ok": False,
        "reason": "cancelled" if next_status == "cancelled" else "wrong",
        "attempts_left": max(0, OTP_MAX_ATTEMPTS - next_attempts),
    }


def _sign(payload_b64: str) -> str:
    secret = os.environ.get("JWT_SECRET", "")
    if len(secret) < 32:
        raise RuntimeError("JWT_SECRET must be set and >= 32 chars")
    return hmac.new(secret.encode(), payload_b64.encode(), hashlib.sha256).hexdigest()


def make_verified_token(*, email: str, purpose: str, user_id: int | None = None, otp_id: int | None = None) -> str:
    exp = int(datetime.now(timezone.utc).timestamp()) + _VERIFIED_TOKEN_TTL
    payload = json.dumps(
        {
            "e": email.strip().lower(),
            "p": purpose,
            "u": user_id,
            "o": otp_id,
            "x": exp,
        },
        separators=(",", ":"),
    ).encode()
    b64 = base64.urlsafe_b64encode(payload).decode("ascii")
    return f"{b64}.{_sign(b64)}"


def verify_verified_token(
    token: str | None,
    *,
    email: str,
    purpose: str,
    user_id: int | None = None,
) -> bool:
    if not token or "." not in token:
        return False
    try:
        b64, sig = token.split(".", 1)
        if not hmac.compare_digest(_sign(b64), sig):
            return False
        data = json.loads(base64.urlsafe_b64decode(b64.encode()).decode())
        if int(data["x"]) < int(datetime.now(timezone.utc).timestamp()):
            return False
        if data.get("p") != purpose or data.get("e") != email.strip().lower():
            return False
        if user_id is not None and data.get("u") != user_id:
            return False
        return True
    except Exception:
        return False


def require_email_otp() -> bool:
    """Returns whether email OTP verification is enforced on signup/staff creation."""
    return os.environ.get("REQUIRE_EMAIL_OTP", "true").lower() == "true"


def otp_dev_preview() -> bool:
    """Returns whether OTP codes may be returned in JSON for local testing."""
    return os.environ.get("OTP_DEV_PREVIEW", "false").lower() == "true"


def send_otp_or_preview(*, email: str, first_name: str, purpose: str, code: str) -> str | None:
    """Send a 6-digit OTP via Gmail SMTP, or return dev_code when preview is enabled."""
    if mailer.is_configured():
        try:
            mailer.send_otp_email(
                email,
                first_name=first_name,
                purpose=purpose,
                code=code,
                expires_minutes=OTP_EXPIRE_MINUTES,
            )
            return None
        except mailer.MailSendError as e:
            if not otp_dev_preview():
                raise HTTPException(status_code=503, detail=str(e))
            return code
    if otp_dev_preview():
        return code
    raise HTTPException(
        status_code=503,
        detail="Gmail OTP delivery is not configured on the server. Set SMTP_USER and SMTP_PASS (Gmail App Password) in backend/.env.",
    )


def otp_error_detail(res: dict) -> str:
    """Formats a user-friendly error message for failed OTP verification attempts."""
    reason = res.get("reason")
    if reason == "wrong":
        left = res.get("attempts_left", 0)
        return f"The code is incorrect. {left} {'try' if left == 1 else 'tries'} left."
    if reason == "cancelled":
        return "Too many wrong tries. This code is cancelled. Ask for a new code."
    if reason == "expired":
        return "This code has expired. Ask for a new code."
    return "There is no active code. Ask for a new code."


def issue_and_send_registration_otp(conn, *, email: str, first_name: str = "") -> dict:
    """Enforce resend limits, issue a 6-digit registration OTP, and deliver via SMTP/preview."""
    cooldown, resends_left = resend_state(conn, email, "register")
    if cooldown > 0:
        raise HTTPException(status_code=429, detail=f"Please wait {cooldown} seconds before asking for a new code.")
    if resends_left <= 0:
        raise HTTPException(status_code=429, detail="Too many OTP requests. Please wait 15 minutes and try again.")
    code, expires_in = issue_otp(conn, email=email, purpose="register")
    dev_code = send_otp_or_preview(email=email, first_name=first_name, purpose="register", code=code)
    out = {
        "sent": True,
        "masked_email": mask_email(email),
        "expires_in": expires_in,
        "cooldown_seconds": OTP_COOLDOWN_SECONDS,
        "resends_left": max(0, resends_left - 1),
    }
    if dev_code is not None:
        out["dev_code"] = dev_code
    return out


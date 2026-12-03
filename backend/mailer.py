"""Gmail SMTP mailer for registration OTP, password reset OTP, and security alerts.

Reads configuration from environment variables (`SMTP_HOST`, `SMTP_PORT`,
`SMTP_SECURE`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM`). Never logs or exposes
passwords in error responses.
"""
from email.message import EmailMessage
import os
import smtplib
import sys
from datetime import datetime, timezone, timedelta


class MailUnavailable(Exception):
    """Raised when SMTP settings are not configured."""


class MailSendError(Exception):
    """Raised when sending via SMTP fails."""


def _smtp_config() -> dict:
    host = os.environ.get("SMTP_HOST", "smtp.gmail.com").strip() or "smtp.gmail.com"
    port = int(os.environ.get("SMTP_PORT", "587").strip() or "587")
    secure = os.environ.get("SMTP_SECURE", "tls").strip().lower() or "tls"
    user = os.environ.get("SMTP_USER", "").strip()
    password = os.environ.get("SMTP_PASS", "").strip()
    if host.lower() == "smtp.gmail.com" and len(password.replace(" ", "")) == 16:
        password = password.replace(" ", "")
    sender = os.environ.get("SMTP_FROM", "").strip() or (f"DermaScreen <{user}>" if user else "DermaScreen <noreply@localhost>")
    return {
        "host": host,
        "port": port,
        "secure": secure,
        "user": user,
        "pass": password,
        "from": sender,
    }


def is_configured() -> bool:
    cfg = _smtp_config()
    if cfg["secure"] == "none":
        return bool(cfg["host"])
    return bool(cfg["host"] and cfg["user"] and cfg["pass"])


def _ph_time() -> str:
    tz = timezone(timedelta(hours=8))
    return datetime.now(tz).strftime("%B %d, %Y %I:%M %p") + " (Philippine Time)"


def send_email(to_email: str, subject: str, body: str) -> None:
    cfg = _smtp_config()
    if not is_configured():
        raise MailUnavailable(
            "Gmail OTP email delivery is not configured on the server yet. "
            "Set SMTP_USER and a Gmail App Password in SMTP_PASS in backend/.env."
        )

    msg = EmailMessage()
    msg["From"] = cfg["from"]
    msg["To"] = to_email
    msg["Subject"] = subject
    msg.set_content(body)

    try:
        if cfg["secure"] == "ssl":
            with smtplib.SMTP_SSL(cfg["host"], cfg["port"], timeout=15) as server:
                if cfg["user"] and cfg["pass"]:
                    server.login(cfg["user"], cfg["pass"])
                server.send_message(msg)
        else:
            with smtplib.SMTP(cfg["host"], cfg["port"], timeout=15) as server:
                if cfg["secure"] == "tls":
                    server.starttls()
                if cfg["user"] and cfg["pass"]:
                    server.login(cfg["user"], cfg["pass"])
                server.send_message(msg)
    except smtplib.SMTPAuthenticationError as exc:
        print(f"[mailer] SMTP auth failed (code={getattr(exc, 'smtp_code', None)})", file=sys.stderr)
        raise MailSendError(
            "Gmail SMTP login failed. Check SMTP_USER and use a 16-character Google App Password in SMTP_PASS."
        ) from exc
    except Exception as exc:
        print(f"[mailer] SMTP send failed ({type(exc).__name__})", file=sys.stderr)
        raise MailSendError("Could not send the email right now. Please try again.") from exc


def send_otp_email(to_email: str, *, first_name: str, purpose: str, code: str, expires_minutes: int) -> None:
    title = "Verify your DermaScreen account" if purpose == "register" else "DermaScreen Password Reset Code"
    greeting = f"Hello {first_name}," if first_name else "Hello,"
    body = (
        f"DermaScreen - {title}\n\n"
        f"{greeting}\n\n"
        f"Your 6-digit verification code is:  {code}\n\n"
        f"This code expires in {expires_minutes} minutes and can only be used once.\n"
        f"Never share this code with anyone.\n\n"
        f"If you did not request this code, please ignore this email.\n"
    )
    send_email(to_email, f"DermaScreen - {title}", body)


def send_password_changed_email(to_email: str, *, first_name: str, ip: str | None) -> None:
    if not to_email or not is_configured():
        return
    greeting = f"Hello {first_name}," if first_name else "Hello,"
    body = (
        "DermaScreen - Your password was changed\n\n"
        f"{greeting}\n\n"
        f"Your DermaScreen account password was updated on {_ph_time()}.\n"
        f"IP address: {ip or 'unknown'}\n\n"
        "If this was not you, use Forgot Password immediately to secure your account.\n"
    )
    try:
        send_email(to_email, "DermaScreen - Your password was changed", body)
    except Exception:
        pass

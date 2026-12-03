"""Password hashing, JWT tokens, and server-side CAPTCHA challenges.

* Passwords: argon2id (never stored or logged in plain text).
* Access token: short-lived JWT (default 15 minutes).
* Refresh token: random string; only its SHA-256 hash is stored in the database
  (auth_sessions.token_hash), so a database leak does not leak usable tokens.
* CAPTCHA: stateless HMAC-SHA256 signed challenge + Pillow PNG image.
"""
import base64
import hashlib
import hmac
import io
import json
import os
import random
import secrets
from datetime import datetime, timedelta, timezone

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError
from PIL import Image, ImageDraw, ImageFont

_ph = PasswordHasher()  # argon2id with safe defaults
# Used to spend the same time when a username does not exist, so response
# time does not reveal which usernames are registered.
_DUMMY_HASH = _ph.hash("dummy-password-for-timing-only")

_CAPTCHA_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz"
_CAPTCHA_TTL_SECONDS = 300


def hash_password(password: str) -> str:
    return _ph.hash(password)


def verify_password(stored_hash: str, password: str) -> bool:
    try:
        return _ph.verify(stored_hash, password)
    except (VerifyMismatchError, VerificationError, InvalidHashError):
        return False


def burn_time(password: str) -> None:
    verify_password(_DUMMY_HASH, password)


def _secret() -> str:
    s = os.environ.get("JWT_SECRET", "")
    if len(s) < 32:
        raise RuntimeError("JWT_SECRET must be set in the environment and be at least 32 characters long")
    return s


def access_minutes() -> int:
    return int(os.environ.get("ACCESS_TOKEN_MINUTES", "15"))


def make_access_token(user_id: int, role: str, session_id: int) -> str:
    now = datetime.now(timezone.utc)
    return jwt.encode(
        {
            "sub": str(user_id),
            "role": role,
            "sid": session_id,
            "type": "access",
            "iat": now,
            "exp": now + timedelta(minutes=access_minutes()),
        },
        _secret(),
        algorithm="HS256",
    )


def decode_access_token(token: str) -> dict:
    """Raises jwt.PyJWTError if the token is invalid, expired or the wrong kind."""
    payload = jwt.decode(token, _secret(), algorithms=["HS256"], options={"require": ["exp", "sub", "sid"]})
    if payload.get("type") != "access":
        raise jwt.InvalidTokenError("wrong token type")
    return payload


def new_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def _captcha_sig(payload_b64: str) -> str:
    return hmac.new(_secret().encode(), payload_b64.encode(), hashlib.sha256).hexdigest()


def _render_captcha_png(code: str) -> str:
    """Render a compact distorted text PNG and return a base64 string."""
    w, h = 210, 56
    img = Image.new("RGB", (w, h), (238, 244, 250))
    draw = ImageDraw.Draw(img)
    rng = random.SystemRandom()

    line_colors = [(74, 147, 74), (140, 109, 83), (93, 138, 168), (59, 130, 246)]
    for i in range(5):
        draw.line(
            [
                (rng.randint(0, int(w * 0.25)), rng.randint(6, h - 6)),
                (rng.randint(int(w * 0.72), w), rng.randint(6, h - 6)),
            ],
            fill=line_colors[i % len(line_colors)],
            width=2,
        )

    try:
        font = ImageFont.truetype("arial.ttf", 28)
    except OSError:
        try:
            font = ImageFont.load_default(size=26)
        except TypeError:
            font = ImageFont.load_default()

    step = w / (len(code) + 1)
    for idx, ch in enumerate(code):
        glyph = Image.new("RGBA", (36, 44), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glyph)
        gd.text((8, 6), ch, fill=(15, 39, 68, 255), font=font)
        rot = glyph.rotate(rng.uniform(-16, 16), resample=Image.BICUBIC, expand=False)
        x = int(step * (idx + 1) - 18)
        y = int(h / 2 - 22 + rng.uniform(-5, 5))
        img.paste(rot, (x, y), rot)

    for _ in range(36):
        px, py = rng.randint(0, w - 1), rng.randint(0, h - 1)
        draw.point((px, py), fill=(120, 140, 165))

    buf = io.BytesIO()
    img.save(buf, format="PNG", optimize=True)
    return base64.b64encode(buf.getvalue()).decode("ascii")


def make_captcha_challenge() -> dict:
    """Return {challenge_token, image_base64, expires_in}."""
    rng = random.SystemRandom()
    code = "".join(rng.choice(_CAPTCHA_ALPHABET) for _ in range(5))
    nonce = secrets.token_hex(8)
    exp = int(datetime.now(timezone.utc).timestamp()) + _CAPTCHA_TTL_SECONDS
    digest = hashlib.sha256(f"{nonce}:{code.lower()}".encode()).hexdigest()
    payload_bytes = json.dumps({"n": nonce, "h": digest, "e": exp}, separators=(",", ":")).encode()
    payload_b64 = base64.urlsafe_b64encode(payload_bytes).decode("ascii")
    token = f"{payload_b64}.{_captcha_sig(payload_b64)}"
    return {
        "challenge_token": token,
        "image_base64": _render_captcha_png(code),
        "expires_in": _CAPTCHA_TTL_SECONDS,
    }


def verify_captcha_challenge(token: str | None, answer: str | None) -> bool:
    if not token or not answer or "." not in token:
        return False
    try:
        payload_b64, sig = token.split(".", 1)
        if not hmac.compare_digest(_captcha_sig(payload_b64), sig):
            return False
        data = json.loads(base64.urlsafe_b64decode(payload_b64.encode()).decode())
        if int(data["e"]) < int(datetime.now(timezone.utc).timestamp()):
            return False
        expected = data["h"]
        actual = hashlib.sha256(f"{data['n']}:{answer.strip().lower()}".encode()).hexdigest()
        return hmac.compare_digest(expected, actual)
    except Exception:
        return False

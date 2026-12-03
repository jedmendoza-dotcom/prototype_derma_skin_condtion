"""Google OAuth 2.0 ID-token verification for DermaScreen.

Enabled when GOOGLE_CLIENT_ID is set in backend/.env. Verifies tokens against
Google's tokeninfo endpoint over HTTPS without extra heavy dependencies.
"""
import json
import os
import urllib.error
import urllib.parse
import urllib.request


class GoogleAuthUnavailable(RuntimeError):
    """Google OAuth client ID is not configured."""


class InvalidGoogleToken(ValueError):
    """The supplied Google ID token is invalid, expired, or for another app."""


def client_id() -> str:
    return os.environ.get("GOOGLE_CLIENT_ID", "").strip()


def verify_id_token(id_token: str) -> dict:
    cid = client_id()
    if not cid:
        raise GoogleAuthUnavailable("Google Sign-In is not configured on this server.")

    url = "https://oauth2.googleapis.com/tokeninfo?" + urllib.parse.urlencode({"id_token": id_token})
    try:
        with urllib.request.urlopen(url, timeout=10) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError:
        raise InvalidGoogleToken("Google sign-in token was rejected or expired.")
    except Exception:
        raise InvalidGoogleToken("Could not verify Google sign-in token right now.")

    if payload.get("aud") != cid:
        raise InvalidGoogleToken("Google token audience mismatch.")
    if str(payload.get("email_verified", "")).lower() != "true":
        raise InvalidGoogleToken("Google account email is not verified.")
    sub = payload.get("sub")
    email = payload.get("email")
    if not sub or not email:
        raise InvalidGoogleToken("Incomplete Google account details.")

    return {
        "sub": str(sub),
        "email": str(email),
        "given_name": str(payload.get("given_name") or "Patient"),
        "family_name": str(payload.get("family_name") or "User"),
    }

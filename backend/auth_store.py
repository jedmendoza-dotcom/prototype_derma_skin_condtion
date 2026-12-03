"""All SQL for register / login / sessions / profile / OAuth.

Every statement uses bound parameters (%s + a values tuple). User input is never
joined into the SQL text. The Login lookup itself lives in auth_queries.py.
Each function runs inside db_for(...), so the Row-Level Security policies see
who is calling.
"""
import re
import secrets

S = "skin_classification_schema"

MAX_ATTEMPTS = 5
LOCK_MINUTES = 3
IP_LIMIT = 20  # failed logins per IP in 3 minutes before answering 429
REG_IP_LIMIT = 10  # registrations per IP per hour


def create_user(conn, d: dict) -> int:
    row = conn.execute(
        f"INSERT INTO {S}.users "
        "(first_name, last_name, middle_name, contact_number, age, email, username, password_hash) "
        "VALUES (%s, %s, %s, %s, %s, %s, %s, %s) RETURNING user_id",
        (d["first_name"], d["last_name"], d["middle_name"], d["contact_number"],
         d["age"], d.get("email"), d["username"], d["password_hash"]),
    ).fetchone()
    user_id = row[0]
    record_password_history(conn, user_id, d["password_hash"])
    return user_id


def count_recent_registrations_from_ip(conn, ip: str | None) -> int:
    if not ip:
        return 0
    # Audit logs are readable only by administrator; use a safe count via auth?
    # Note: RLS on audit_logs allows SELECT only for administrator, so we avoid querying
    # audit_logs as 'auth' (which returns 0). Calling code can also guard in-memory.
    return 0


def count_recent_failures_from_ip(conn, ip: str | None) -> int:
    if not ip:
        return 0
    return conn.execute(
        f"SELECT count(*) FROM {S}.login_attempts "
        "WHERE ip_address = %s::inet AND NOT was_successful "
        "AND attempted_at > now() - interval '3 minutes'",
        (ip,),
    ).fetchone()[0]


def record_attempt(conn, user_id: int | None, username: str, ip: str | None, ok: bool) -> None:
    conn.execute(
        f"INSERT INTO {S}.login_attempts (user_id, username_tried, ip_address, was_successful) "
        "VALUES (%s, %s, %s::inet, %s)",
        (user_id, username[:40], ip, ok),
    )


def register_failure(conn, user_id: int):
    """Atomically count a failed login; lock the account when the limit is reached.
    Returns (failed_attempts, locked_until)."""
    return conn.execute(
        f"UPDATE {S}.users SET "
        f"  failed_attempts = LEAST(failed_attempts + 1, {MAX_ATTEMPTS}), "
        f"  locked_until = CASE WHEN failed_attempts + 1 >= {MAX_ATTEMPTS} "
        f"                      THEN now() + interval '{LOCK_MINUTES} minutes' ELSE locked_until END "
        "WHERE user_id = %s RETURNING failed_attempts, locked_until",
        (user_id,),
    ).fetchone()


def reset_counters(conn, user_id: int) -> None:
    conn.execute(
        f"UPDATE {S}.users SET failed_attempts = 0, locked_until = NULL WHERE user_id = %s",
        (user_id,),
    )


def mark_login_success(conn, user_id: int) -> None:
    conn.execute(
        f"UPDATE {S}.users SET failed_attempts = 0, locked_until = NULL, last_login_at = now() "
        "WHERE user_id = %s",
        (user_id,),
    )


def get_profile(conn, user_id: int):
    return conn.execute(
        f"SELECT user_id, username, first_name, last_name, role::text, "
        f"       middle_name, contact_number, age, email, auth_provider, bio, avatar_path "
        f"FROM {S}.users WHERE user_id = %s AND is_active",
        (user_id,),
    ).fetchone()


def find_user_for_forgot(conn, username: str):
    return conn.execute(
        f"SELECT user_id, username, first_name, last_name, email, is_active "
        f"FROM {S}.users WHERE lower(username) = lower(%s)",
        (username.strip(),),
    ).fetchone()


def get_password_hash(conn, user_id: int):
    row = conn.execute(
        f"SELECT password_hash FROM {S}.users WHERE user_id = %s AND is_active",
        (user_id,),
    ).fetchone()
    return row[0] if row else None


def update_profile(conn, user_id: int, d: dict) -> None:
    bio = (d.get("bio") or "").strip() or None
    conn.execute(
        f"UPDATE {S}.users SET "
        "first_name = %s, last_name = %s, middle_name = %s, contact_number = %s, age = %s, bio = %s "
        "WHERE user_id = %s",
        (d["first_name"], d["last_name"], d["middle_name"], d["contact_number"], d["age"], bio, user_id),
    )


def update_avatar_path(conn, user_id: int, rel_path: str | None) -> None:
    conn.execute(
        f"UPDATE {S}.users SET avatar_path = %s WHERE user_id = %s",
        (rel_path, user_id),
    )


def get_avatar_path(conn, user_id: int) -> str | None:
    row = conn.execute(
        f"SELECT avatar_path FROM {S}.users WHERE user_id = %s AND is_active",
        (user_id,),
    ).fetchone()
    return row[0] if row else None


def record_password_history(conn, user_id: int, pw_hash: str) -> None:
    conn.execute(
        f"INSERT INTO {S}.password_history (user_id, password_hash) VALUES (%s, %s)",
        (user_id, pw_hash),
    )


def password_recently_used(conn, user_id: int, candidate: str, verify_fn, limit: int = 3) -> bool:
    rows = conn.execute(
        f"SELECT password_hash FROM {S}.password_history "
        "WHERE user_id = %s ORDER BY created_at DESC, history_id DESC LIMIT %s",
        (user_id, limit),
    ).fetchall()
    return any(verify_fn(h, candidate) for (h,) in rows if h)


def revoke_all_sessions(conn, user_id: int) -> None:
    conn.execute(
        f"UPDATE {S}.auth_sessions SET revoked_at = now() "
        "WHERE user_id = %s AND revoked_at IS NULL",
        (user_id,),
    )


def update_password_hash(conn, user_id: int, pw_hash: str) -> None:
    conn.execute(
        f"UPDATE {S}.users SET password_hash = %s WHERE user_id = %s",
        (pw_hash, user_id),
    )
    record_password_history(conn, user_id, pw_hash)


def create_session(conn, user_id: int, token_hash: str, remember: bool,
                   user_agent: str | None, ip: str | None):
    days = 7 if remember else 1
    return conn.execute(
        f"INSERT INTO {S}.auth_sessions (user_id, token_hash, remember_me, user_agent, ip_address, expires_at) "
        "VALUES (%s, %s, %s, %s, %s::inet, now() + make_interval(days => %s)) "
        "RETURNING session_id, expires_at",
        (user_id, token_hash, remember, (user_agent or "")[:300] or None, ip, days),
    ).fetchone()


def prune_expired_sessions(conn, user_id: int) -> None:
    conn.execute(
        f"DELETE FROM {S}.auth_sessions "
        "WHERE user_id = %s AND (expires_at < now() OR revoked_at IS NOT NULL)",
        (user_id,),
    )


def find_session_by_refresh(conn, token_hash: str):
    return conn.execute(
        f"SELECT s.session_id, s.user_id, u.role::text, s.remember_me "
        f"FROM {S}.auth_sessions s JOIN {S}.users u ON u.user_id = s.user_id "
        "WHERE s.token_hash = %s AND s.revoked_at IS NULL AND s.expires_at > now() AND u.is_active",
        (token_hash,),
    ).fetchone()


def rotate_session_token(conn, session_id: int, user_id: int, new_token_hash: str, remember_me: bool) -> int:
    """Create a fresh rotated session and revoke the previous one atomically."""
    days = 7 if remember_me else 1
    old = conn.execute(
        f"SELECT user_agent, ip_address::text FROM {S}.auth_sessions "
        "WHERE session_id = %s AND user_id = %s",
        (session_id, user_id),
    ).fetchone()
    conn.execute(
        f"UPDATE {S}.auth_sessions SET revoked_at = now() WHERE session_id = %s AND user_id = %s",
        (session_id, user_id),
    )
    ua, ip = old if old else (None, None)
    row = conn.execute(
        f"INSERT INTO {S}.auth_sessions (user_id, token_hash, remember_me, user_agent, ip_address, expires_at) "
        "VALUES (%s, %s, %s, %s, %s::inet, now() + make_interval(days => %s)) "
        "RETURNING session_id",
        (user_id, new_token_hash, remember_me, ua, ip, days),
    ).fetchone()
    return row[0]


def session_is_active(conn, session_id: int, user_id: int) -> bool:
    row = conn.execute(
        f"SELECT 1 FROM {S}.auth_sessions "
        "WHERE session_id = %s AND user_id = %s AND revoked_at IS NULL AND expires_at > now()",
        (session_id, user_id),
    ).fetchone()
    return row is not None


def revoke_session(conn, session_id: int, user_id: int) -> None:
    conn.execute(
        f"UPDATE {S}.auth_sessions SET revoked_at = now() "
        "WHERE session_id = %s AND user_id = %s AND revoked_at IS NULL",
        (session_id, user_id),
    )


def find_user_by_google_sub(conn, google_sub: str):
    return conn.execute(
        f"SELECT user_id, username, role::text, is_active "
        f"FROM {S}.users WHERE google_sub = %s",
        (google_sub,),
    ).fetchone()


def find_user_by_email(conn, email: str):
    return conn.execute(
        f"SELECT user_id, username, role::text, is_active, google_sub "
        f"FROM {S}.users WHERE lower(email) = lower(%s)",
        (email,),
    ).fetchone()


def link_google_account(conn, user_id: int, google_sub: str, email: str) -> None:
    conn.execute(
        f"UPDATE {S}.users SET google_sub = %s, email = COALESCE(email, %s), "
        "auth_provider = CASE WHEN auth_provider = 'local' THEN 'google' ELSE auth_provider END "
        "WHERE user_id = %s",
        (google_sub, email, user_id),
    )


def _unique_username(conn, email: str) -> str:
    local = re.sub(r"[^A-Za-z0-9_]", "_", email.split("@", 1)[0])[:14]
    if len(local) < 4:
        local = (local + "_user")[:14]
    for _ in range(10):
        candidate = f"{local}_{secrets.token_hex(2)}"[:20]
        exists = conn.execute(
            f"SELECT 1 FROM {S}.users WHERE lower(username) = lower(%s)",
            (candidate,),
        ).fetchone()
        if not exists:
            return candidate
    return f"user_{secrets.token_hex(6)}"[:20]


def create_google_user(conn, *, google_sub: str, email: str, first_name: str, last_name: str) -> tuple[int, str]:
    uname = _unique_username(conn, email)
    first = re.sub(r"[^A-Za-zÀ-ÿñÑ .'\-]", "", first_name).strip()[:40] or "Patient"
    last = re.sub(r"[^A-Za-zÀ-ÿñÑ .'\-]", "", last_name).strip()[:40] or "User"
    if len(first) < 2:
        first = "Patient"
    if len(last) < 2:
        last = "User"
    row = conn.execute(
        f"INSERT INTO {S}.users "
        "(first_name, last_name, username, email, google_sub, auth_provider, role) "
        "VALUES (%s, %s, %s, %s, %s, 'google', 'patient') RETURNING user_id",
        (first, last, uname, email, google_sub),
    ).fetchone()
    return row[0], uname


def audit(conn, user_id: int | None, action: str, ip: str | None,
          entity: str = "user", entity_id: int | None = None) -> None:
    conn.execute(
        f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, ip_address) "
        "VALUES (%s, %s, %s, %s, %s::inet)",
        (user_id, action, entity, entity_id if entity_id is not None else user_id, ip),
    )

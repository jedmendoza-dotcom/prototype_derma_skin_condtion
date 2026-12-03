"""Administrator endpoints for DermaScreen.

Every query runs inside db_for(user_id, role) (or db_report_reader for aggregated
statistics), so PostgreSQL Row-Level Security enforces administrator-only access.
"""
import json
import os
from pathlib import Path
from typing import Literal

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Query, Request
from pydantic import BaseModel, Field, field_validator

import auth_store
import otp_store
import security
from db import db_for, db_report_reader
from schemas import RegisterIn, RegisterOtpVerifyIn, validate_email_format

S = "skin_classification_schema"


class UserActiveIn(BaseModel):
    is_active: bool


class UserRoleIn(BaseModel):
    role: Literal["patient", "medical_reviewer", "administrator"]


class AdminCreateUserIn(RegisterIn):
    role: Literal["patient", "medical_reviewer", "administrator"] = "medical_reviewer"


class AdminStaffOtpRequestIn(BaseModel):
    email: str
    first_name: str = ""

    @field_validator("email")
    @classmethod
    def _email_req(cls, v: str) -> str:
        return validate_email_format(v)


class ConditionUpsertIn(BaseModel):
    code: str = Field(min_length=2, max_length=30)
    name: str = Field(min_length=2, max_length=80)
    category: str = Field(min_length=2, max_length=30)
    description: str = Field(min_length=5, max_length=1000)
    common_signs: list[str] = Field(default_factory=list)
    reference_url: str | None = None
    reference_source: str | None = None
    is_active: bool = True

    @field_validator("code")
    @classmethod
    def _clean_code(cls, v: str) -> str:
        return v.strip().lower().replace(" ", "_")


def _require_admin(user: dict) -> None:
    if user.get("role") != "administrator":
        raise HTTPException(status_code=403, detail="Administrator access required.")


def make_router(current_user) -> APIRouter:
    router = APIRouter(prefix="/admin", tags=["admin"])

    @router.get("/overview")
    def overview(user: dict = Depends(current_user)):
        _require_admin(user)
        with db_for(user["user_id"], user["role"]) as conn:
            counts = conn.execute(
                f"SELECT "
                f"  (SELECT count(*) FROM {S}.users), "
                f"  (SELECT count(*) FROM {S}.users WHERE is_active), "
                f"  (SELECT count(*) FROM {S}.scan_records), "
                f"  (SELECT count(*) FROM {S}.scan_records WHERE scanned_at > now() - interval '7 days')"
            ).fetchone()

            conditions = conn.execute(
                f"SELECT c.name, count(*) AS total "
                f"FROM {S}.classification_results r "
                f"JOIN {S}.skin_conditions c ON c.condition_id = r.condition_id "
                f"WHERE r.rank = 1 "
                f"GROUP BY c.name ORDER BY total DESC LIMIT 6"
            ).fetchall()

            users_rows = conn.execute(
                f"SELECT user_id, username, first_name, last_name, role::text, "
                f"       auth_provider, is_active, last_login_at "
                f"FROM {S}.users ORDER BY created_at DESC LIMIT 50"
            ).fetchall()

            audit_rows = conn.execute(
                f"SELECT a.log_id, COALESCE(u.username, 'system'), a.action, "
                f"       a.entity, a.created_at "
                f"FROM {S}.audit_logs a "
                f"LEFT JOIN {S}.users u ON u.user_id = a.user_id "
                f"ORDER BY a.created_at DESC LIMIT 30"
            ).fetchall()

        return {
            "stats": {
                "total_users": counts[0],
                "active_users": counts[1],
                "total_scans": counts[2],
                "recent_scans_7d": counts[3],
            },
            "conditions": [{"name": r[0], "count": r[1]} for r in conditions],
            "users": [
                {
                    "user_id": r[0],
                    "username": r[1],
                    "first_name": r[2],
                    "last_name": r[3],
                    "role": r[4],
                    "auth_provider": r[5],
                    "is_active": r[6],
                    "last_login_at": r[7].isoformat() if r[7] else None,
                }
                for r in users_rows
            ],
            "audit_logs": [
                {
                    "log_id": r[0],
                    "username": r[1],
                    "action": r[2],
                    "entity": r[3],
                    "created_at": r[4].isoformat() if r[4] else "",
                }
                for r in audit_rows
            ],
        }

    @router.post("/users/request-otp")
    def request_staff_otp(
        body: AdminStaffOtpRequestIn,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        ip = request.client.host if request.client else None
        with db_for(user["user_id"], user["role"]) as conn:
            if auth_store.find_user_by_email(conn, body.email):
                raise HTTPException(status_code=409, detail="That Gmail/email is already registered.")
            out = otp_store.issue_and_send_registration_otp(
                conn,
                email=body.email,
                first_name=body.first_name.strip(),
            )
            conn.execute(
                f"INSERT INTO {S}.audit_logs (user_id, action, entity, ip_address) "
                "VALUES (%s, 'admin.user_otp_sent', 'user', %s::inet)",
                (user["user_id"], ip),
            )
        return out

    @router.post("/users/verify-otp")
    def verify_staff_otp(
        body: RegisterOtpVerifyIn,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        ip = request.client.host if request.client else None
        with db_for(user["user_id"], user["role"]) as conn:
            res = otp_store.verify_otp(conn, email=body.email, purpose="register", code=body.code)
            if not res["ok"]:
                conn.execute(
                    f"INSERT INTO {S}.audit_logs (user_id, action, entity, ip_address) "
                    "VALUES (%s, 'admin.user_otp_failed', 'user', %s::inet)",
                    (user["user_id"], ip),
                )
                raise HTTPException(status_code=400, detail=otp_store.otp_error_detail(res))
            token = otp_store.make_verified_token(
                email=body.email,
                purpose="register",
                otp_id=res.get("otp_id"),
            )
            conn.execute(
                f"INSERT INTO {S}.audit_logs (user_id, action, entity, ip_address) "
                "VALUES (%s, 'admin.user_otp_verified', 'user', %s::inet)",
                (user["user_id"], ip),
            )
        return {"verified": True, "otp_token": token}

    @router.post("/users", status_code=201)
    def create_staff_or_user(
        body: AdminCreateUserIn,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        if otp_store.require_email_otp():
            if not body.email:
                raise HTTPException(
                    status_code=422,
                    detail=[{"loc": ["body", "email"], "msg": "Gmail address is required", "type": "value_error"}],
                )
            if not otp_store.verify_verified_token(body.otp_token, email=body.email, purpose="register"):
                raise HTTPException(
                    status_code=400,
                    detail="Verify the Gmail OTP code first before creating this account.",
                )

        pw_hash = security.hash_password(body.password)
        try:
            with db_for(user["user_id"], user["role"]) as conn:
                row = conn.execute(
                    f"INSERT INTO {S}.users "
                    "(first_name, last_name, middle_name, contact_number, age, email, username, password_hash, role) "
                    "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s::skin_classification_schema.user_role) "
                    "RETURNING user_id, username, role::text",
                    (body.first_name, body.last_name, body.middle_name, body.contact_number,
                     body.age, body.email, body.username, pw_hash, body.role),
                ).fetchone()
                ip = request.client.host if request.client else None
                conn.execute(
                    f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, ip_address) "
                    "VALUES (%s, 'admin.user_created', 'user', %s, %s::inet)",
                    (user["user_id"], row[0], ip),
                )
        except psycopg.errors.UniqueViolation as exc:
            cname = (exc.diag.constraint_name or "").lower() if exc.diag else ""
            if "email" in cname:
                raise HTTPException(status_code=409, detail="That Gmail/email is already registered.")
            raise HTTPException(status_code=409, detail="That username is already taken.")
        return {"user_id": row[0], "username": row[1], "role": row[2]}

    @router.patch("/users/{target_user_id}/active")
    def set_user_active(
        target_user_id: int,
        body: UserActiveIn,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        if target_user_id == user["user_id"] and not body.is_active:
            raise HTTPException(status_code=400, detail="You cannot deactivate your own admin account.")

        with db_for(user["user_id"], user["role"]) as conn:
            row = conn.execute(
                f"UPDATE {S}.users SET is_active = %s WHERE user_id = %s "
                "RETURNING user_id, is_active",
                (body.is_active, target_user_id),
            ).fetchone()
            if row is None:
                raise HTTPException(status_code=404, detail="User not found.")
            ip = request.client.host if request.client else None
            action = "admin.user_enabled" if body.is_active else "admin.user_disabled"
            conn.execute(
                f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, ip_address) "
                "VALUES (%s, %s, 'user', %s, %s::inet)",
                (user["user_id"], action, target_user_id, ip),
            )
        return {"user_id": row[0], "is_active": row[1]}

    @router.patch("/users/{target_user_id}/role")
    def set_user_role(
        target_user_id: int,
        body: UserRoleIn,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        if target_user_id == user["user_id"] and body.role != "administrator":
            raise HTTPException(status_code=400, detail="You cannot change your own administrator role.")

        with db_for(user["user_id"], user["role"]) as conn:
            row = conn.execute(
                f"UPDATE {S}.users SET role = %s::skin_classification_schema.user_role "
                "WHERE user_id = %s RETURNING user_id, role::text",
                (body.role, target_user_id),
            ).fetchone()
            if row is None:
                raise HTTPException(status_code=404, detail="User not found.")
            ip = request.client.host if request.client else None
            conn.execute(
                f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, details, ip_address) "
                "VALUES (%s, 'admin.user_role_changed', 'user', %s, %s::jsonb, %s::inet)",
                (user["user_id"], target_user_id, f'{{"role":"{row[1]}"}}', ip),
            )
        return {"user_id": row[0], "role": row[1]}

    @router.delete("/users/{target_user_id}")
    def delete_user(
        target_user_id: int,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        if target_user_id == user["user_id"]:
            raise HTTPException(status_code=400, detail="You cannot delete your own admin account.")

        file_paths: list[str] = []
        try:
            with db_for(user["user_id"], user["role"]) as conn:
                target_row = conn.execute(
                    f"SELECT username, avatar_path FROM {S}.users WHERE user_id = %s",
                    (target_user_id,),
                ).fetchone()
                if not target_row:
                    raise HTTPException(status_code=404, detail="User not found.")
                uname, avatar_path = target_row[0], target_row[1]
                if avatar_path:
                    file_paths.append(avatar_path)

                scan_rows = conn.execute(
                    f"SELECT image_path FROM {S}.scan_records WHERE user_id = %s",
                    (target_user_id,),
                ).fetchall()
                file_paths.extend(r[0] for r in scan_rows if r[0])

                deleted = conn.execute(
                    f"DELETE FROM {S}.users WHERE user_id = %s RETURNING user_id",
                    (target_user_id,),
                ).fetchone()
                if not deleted:
                    raise HTTPException(status_code=404, detail="User not found.")

                ip = request.client.host if request.client else None
                conn.execute(
                    f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, details, ip_address) "
                    "VALUES (%s, 'admin.user_deleted', 'user', %s, %s::jsonb, %s::inet)",
                    (user["user_id"], target_user_id, json.dumps({"username": uname}), ip),
                )
        except psycopg.errors.ForeignKeyViolation:
            raise HTTPException(
                status_code=409,
                detail="Cannot permanently delete a reviewer with existing clinical reviews. Disable the account instead.",
            )

        upload_root = Path(os.environ.get("UPLOAD_DIR", "uploads")).resolve()
        for rel in file_paths:
            candidate = (upload_root / rel).resolve()
            if candidate.is_relative_to(upload_root):
                candidate.unlink(missing_ok=True)

        return {"deleted": True, "user_id": target_user_id, "username": uname}

    @router.get("/scans")
    def list_all_scans(
        limit: int = Query(50, ge=1, le=200),
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        with db_for(user["user_id"], user["role"]) as conn:
            rows = conn.execute(
                f"SELECT v.scan_id, v.user_id, v.username, v.scanned_at, v.status::text, "
                f"       v.top_condition, v.top_confidence, v.review_decision::text, v.final_condition "
                f"FROM {S}.v_scan_summary v ORDER BY v.scanned_at DESC LIMIT %s",
                (limit,),
            ).fetchall()
        return [
            {
                "scan_id": r[0],
                "user_id": r[1],
                "username": r[2],
                "scanned_at": r[3].isoformat() if r[3] else "",
                "status": r[4],
                "top_condition": r[5],
                "top_confidence": float(r[6]) if r[6] is not None else None,
                "review_decision": r[7],
                "final_condition": r[8],
            }
            for r in rows
        ]

    @router.get("/login-attempts")
    def list_login_attempts(
        limit: int = Query(40, ge=1, le=200),
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        with db_for(user["user_id"], user["role"]) as conn:
            rows = conn.execute(
                f"SELECT attempt_id, user_id, username_tried, ip_address::text, was_successful, attempted_at "
                f"FROM {S}.login_attempts ORDER BY attempted_at DESC LIMIT %s",
                (limit,),
            ).fetchall()
        return [
            {
                "attempt_id": r[0],
                "user_id": r[1],
                "username_tried": r[2],
                "ip_address": r[3],
                "was_successful": r[4],
                "attempted_at": r[5].isoformat() if r[5] else "",
            }
            for r in rows
        ]

    @router.get("/models")
    def list_models(user: dict = Depends(current_user)):
        _require_admin(user)
        with db_for(user["user_id"], user["role"]) as conn:
            rows = conn.execute(
                f"SELECT model_id, name, version, training_data, accuracy, is_active, trained_at "
                f"FROM {S}.model_versions ORDER BY model_id DESC"
            ).fetchall()
        return [
            {
                "model_id": r[0],
                "name": r[1],
                "version": r[2],
                "training_data": r[3],
                "accuracy": float(r[4]) if r[4] is not None else None,
                "is_active": r[5],
                "trained_at": r[6].isoformat() if r[6] else None,
            }
            for r in rows
        ]

    @router.patch("/models/{model_id}/activate")
    def activate_model(
        model_id: int,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        with db_for(user["user_id"], user["role"]) as conn:
            exists = conn.execute(
                f"SELECT 1 FROM {S}.model_versions WHERE model_id = %s",
                (model_id,),
            ).fetchone()
            if not exists:
                raise HTTPException(status_code=404, detail="Model version not found.")
            conn.execute(f"UPDATE {S}.model_versions SET is_active = FALSE WHERE is_active")
            row = conn.execute(
                f"UPDATE {S}.model_versions SET is_active = TRUE WHERE model_id = %s "
                "RETURNING model_id, name, version, is_active",
                (model_id,),
            ).fetchone()
            ip = request.client.host if request.client else None
            conn.execute(
                f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, ip_address) "
                "VALUES (%s, 'admin.model_activated', 'model', %s, %s::inet)",
                (user["user_id"], model_id, ip),
            )
        return {"model_id": row[0], "name": row[1], "version": row[2], "is_active": row[3]}

    @router.get("/conditions")
    def list_all_conditions(user: dict = Depends(current_user)):
        _require_admin(user)
        with db_for(user["user_id"], user["role"]) as conn:
            rows = conn.execute(
                f"SELECT condition_id, code, name, category, description, common_signs, "
                f"       image_path, reference_url, reference_source, is_active "
                f"FROM {S}.skin_conditions ORDER BY condition_id"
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

    @router.post("/conditions", status_code=201)
    def create_condition(
        body: ConditionUpsertIn,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        try:
            with db_for(user["user_id"], user["role"]) as conn:
                row = conn.execute(
                    f"INSERT INTO {S}.skin_conditions "
                    "(code, name, category, description, common_signs, reference_url, reference_source, is_active) "
                    "VALUES (%s, %s, %s, %s, %s, %s, %s, %s) "
                    "RETURNING condition_id, code, name",
                    (body.code, body.name.strip(), body.category.strip(), body.description.strip(),
                     body.common_signs, body.reference_url, body.reference_source, body.is_active),
                ).fetchone()
                ip = request.client.host if request.client else None
                conn.execute(
                    f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, ip_address) "
                    "VALUES (%s, 'admin.condition_created', 'condition', %s, %s::inet)",
                    (user["user_id"], row[0], ip),
                )
        except psycopg.errors.UniqueViolation:
            raise HTTPException(status_code=409, detail="Condition code or name already exists.")
        return {"condition_id": row[0], "code": row[1], "name": row[2]}

    @router.patch("/conditions/{condition_id}")
    def update_condition(
        condition_id: int,
        body: ConditionUpsertIn,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_admin(user)
        try:
            with db_for(user["user_id"], user["role"]) as conn:
                row = conn.execute(
                    f"UPDATE {S}.skin_conditions SET "
                    "code = %s, name = %s, category = %s, description = %s, common_signs = %s, "
                    "reference_url = %s, reference_source = %s, is_active = %s "
                    "WHERE condition_id = %s RETURNING condition_id, code, name, is_active",
                    (body.code, body.name.strip(), body.category.strip(), body.description.strip(),
                     body.common_signs, body.reference_url, body.reference_source, body.is_active, condition_id),
                ).fetchone()
                if not row:
                    raise HTTPException(status_code=404, detail="Skin condition not found.")
                ip = request.client.host if request.client else None
                conn.execute(
                    f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, ip_address) "
                    "VALUES (%s, 'admin.condition_updated', 'condition', %s, %s::inet)",
                    (user["user_id"], condition_id, ip),
                )
        except psycopg.errors.UniqueViolation:
            raise HTTPException(status_code=409, detail="Condition code or name already exists.")
        return {"condition_id": row[0], "code": row[1], "name": row[2], "is_active": row[3]}

    @router.get("/reports")
    def condition_reports(user: dict = Depends(current_user)):
        """De-identified monthly condition statistics (uses `report_reader` when configured)."""
        _require_admin(user)
        with db_report_reader(user["user_id"], user["role"]) as (conn, db_role):
            rows = conn.execute(
                f"SELECT condition, month, predictions, avg_confidence "
                f"FROM {S}.v_condition_stats ORDER BY month DESC, predictions DESC LIMIT 100"
            ).fetchall()
        return {
            "db_role": db_role,
            "items": [
                {
                    "condition": r[0],
                    "month": r[1].isoformat() if r[1] else "",
                    "predictions": r[2],
                    "avg_confidence": float(r[3]) if r[3] is not None else 0.0,
                }
                for r in rows
            ],
        }

    return router

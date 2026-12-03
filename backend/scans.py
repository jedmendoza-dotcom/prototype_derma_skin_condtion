"""Screening submission: the symptom form + a photo that is quality-checked.

POST /scans/check-photo   check one photo (used after every capture, nothing is saved)
POST /scans               save the form + photo (multipart/form-data)
GET  /scans/{scan_id}/image   serve the sanitized JPEG (RLS-enforced)

Every required field of the form is validated. Missing or invalid fields return 422.
"""
import os
import re
import uuid
from pathlib import Path
from typing import Literal

import psycopg
from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import Response

import image_quality as iq
import results
import scan_rules
from db import db_for

S = "skin_classification_schema"

AgeGroup = Literal["0-1", "2-5", "6-12", "13-17", "18-30", "31-45", "46-60", "61+"]
Duration = Literal["lt_1d", "1_3d", "4_7d", "1_2w", "3_4w", "1_3m", "gt_3m"]

_PHONE = re.compile(r"^(09\d{9}|\+639\d{9})$")
_MAX_SCORE = 999999.99            # column is NUMERIC(8,2)

_DURATION_DAYS = {
    "lt_1d": 0,
    "1_3d": 2,
    "4_7d": 5,
    "1_2w": 10,
    "3_4w": 24,
    "1_3m": 60,
    "gt_3m": 120,
}


def _upload_dir() -> Path:
    return Path(os.environ.get("UPLOAD_DIR", "uploads")).resolve()


def _field_error(field: str, message: str) -> HTTPException:
    """Same shape FastAPI uses for its own validation errors."""
    return HTTPException(status_code=422, detail=[{"loc": ["body", field], "msg": message, "type": "value_error"}])


def _read_and_check(photo: UploadFile):
    data = photo.file.read(iq.MAX_BYTES + 1)           # never read more than the limit
    try:
        img = iq.load(data)
    except iq.BadImage as e:
        raise HTTPException(status_code=400, detail=str(e))
    return img, iq.analyze(img)


def _record_reported_symptoms(
    conn,
    scan_id: int,
    *,
    duration_range: str,
    itch_score: int,
    has_swelling: bool,
    has_allergy: bool,
    allergy_details: str | None,
    description: str,
) -> None:
    """Populate normalized rows in `reported_symptoms` alongside `scan_records`."""
    days = _DURATION_DAYS.get(duration_range)
    if itch_score > 0:
        sev = "severe" if itch_score >= 8 else ("moderate" if itch_score >= 4 else "mild")
        conn.execute(
            f"INSERT INTO {S}.reported_symptoms (scan_id, symptom, severity, duration_days, details) "
            "VALUES (%s, 'itching', %s::skin_classification_schema.severity_level, %s, %s)",
            (scan_id, sev, days, f"Itch score {itch_score}/10"),
        )
    if has_swelling:
        conn.execute(
            f"INSERT INTO {S}.reported_symptoms (scan_id, symptom, severity, duration_days) "
            "VALUES (%s, 'swelling', 'moderate'::skin_classification_schema.severity_level, %s)",
            (scan_id, days),
        )
    if has_allergy:
        conn.execute(
            f"INSERT INTO {S}.reported_symptoms (scan_id, symptom, duration_days, details) "
            "VALUES (%s, 'allergy_history', %s, %s)",
            (scan_id, days, allergy_details),
        )
    dlow = description.lower()
    for word in ("pain", "burning", "bleeding", "oozing", "scaling", "blister"):
        if word in dlow:
            conn.execute(
                f"INSERT INTO {S}.reported_symptoms (scan_id, symptom, duration_days) "
                "VALUES (%s, %s, %s) ON CONFLICT (scan_id, symptom) DO NOTHING",
                (scan_id, word, days),
            )


def make_router(current_user) -> APIRouter:
    router = APIRouter(prefix="/scans", tags=["scans"])

    @router.post("/check-photo")
    def check_photo(photo: UploadFile = File(...), user: dict = Depends(current_user)):
        _img, q = _read_and_check(photo)
        return {
            "ok": q.ok,
            "issue": q.issue,
            "message": None if q.ok else scan_rules.MESSAGES[q.issue],
            "retakes_before_fallback": scan_rules.RETAKES_BEFORE_FALLBACK,
        }

    @router.post("", status_code=201)
    def create_scan(
        request: Request,
        photo: UploadFile = File(...),
        age_group: AgeGroup = Form(...),
        duration_range: Duration = Form(...),
        itch_score: int = Form(..., ge=0, le=10),
        has_swelling: bool = Form(...),
        has_allergy: bool = Form(...),
        allergy_details: str | None = Form(None),
        description: str = Form(...),
        contact_number: str = Form(...),
        body_area: str | None = Form(None),
        retake_count: int = Form(0, ge=0, le=5),
        user: dict = Depends(current_user),
    ):
        # ---- the form: required fields + optional body_area -------------------------------
        description = description.strip()
        if not 10 <= len(description) <= 1000:
            raise _field_error("description", "Please describe what you feel (10 to 1000 characters).")

        contact = re.sub(r"[\s-]", "", contact_number)
        if not _PHONE.match(contact):
            raise _field_error("contact_number", "Use 09XXXXXXXXX or +639XXXXXXXXX")

        details = (allergy_details or "").strip()
        if has_allergy and not details:
            raise _field_error("allergy_details", "Please say what you are allergic to.")
        if len(details) > 200:
            raise _field_error("allergy_details", "Maximum 200 characters.")
        details = details if has_allergy else None

        area = (body_area or "").strip() or None
        if area and len(area) > 40:
            raise _field_error("body_area", "Body area must be 40 characters or fewer.")

        # ---- the photo: required, quality-checked on the server (never trust the app) ------
        img, q = _read_and_check(photo)
        decision = scan_rules.decide(q.ok, retake_count)
        if decision == scan_rules.RETAKE:
            raise HTTPException(status_code=422, detail={
                "code": "retake_required",
                "issue": q.issue,
                "message": scan_rules.MESSAGES[q.issue],
            })
        good = decision == scan_rules.ACCEPT

        # ---- store: re-encoded JPEG without metadata, random file name -------------------------
        jpeg, sha = iq.to_clean_jpeg(img)
        rel_path = f"{user['user_id']}/{uuid.uuid4().hex}.jpg"
        target = _upload_dir() / rel_path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(jpeg)

        top, method = results.compute(
            {"age_group": age_group, "duration_range": duration_range, "itch_score": itch_score,
             "has_swelling": has_swelling, "has_allergy": has_allergy, "description": description},
            img if good else None)

        duplicate_image = False
        try:
            with db_for(user["user_id"], user["role"]) as conn:
                dup = conn.execute(
                    f"SELECT 1 FROM {S}.scan_records WHERE user_id = %s AND image_sha256 = %s LIMIT 1",
                    (user["user_id"], sha),
                ).fetchone()
                duplicate_image = dup is not None

                scan_id = conn.execute(
                    f"INSERT INTO {S}.scan_records "
                    "(user_id, image_path, image_sha256, body_area, status, age_group, duration_range, itch_score, "
                    " has_swelling, has_allergy, allergy_details, description, contact_number, "
                    " image_quality, quality_issue, quality_score, retake_count, result_basis, result_method) "
                    "VALUES (%s, %s, %s, %s, 'processing', %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s) "
                    "RETURNING scan_id",
                    (user["user_id"], rel_path, sha, area, age_group, duration_range, itch_score,
                     has_swelling, has_allergy, details, description, contact,
                     "good" if good else "poor", None if good else q.issue,
                     round(min(q.score, _MAX_SCORE), 2), retake_count,
                     "image_and_description" if good else "description_only", method),
                ).fetchone()[0]
                _record_reported_symptoms(
                    conn,
                    scan_id,
                    duration_range=duration_range,
                    itch_score=itch_score,
                    has_swelling=has_swelling,
                    has_allergy=has_allergy,
                    allergy_details=details,
                    description=description,
                )
                results.store(conn, scan_id, top)
                conn.execute(
                    f"UPDATE {S}.scan_records SET status = 'completed' WHERE scan_id = %s",
                    (scan_id,),
                )
                conn.execute(
                    f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, ip_address) "
                    "VALUES (%s, 'scan.submitted', 'scan', %s, %s::inet)",
                    (user["user_id"], scan_id, request.client.host if request.client else None),
                )
        except psycopg.errors.InsufficientPrivilege:
            target.unlink(missing_ok=True)
            raise HTTPException(status_code=403, detail="Only patient accounts can submit a screening.")
        except Exception:
            target.unlink(missing_ok=True)       # do not keep a photo that has no database row
            raise

        base_msg = (
            "Photo and description received." if good else
            "The photo was not clear enough, so your description will be used on its own. "
            "The result will be less certain."
        )
        if duplicate_image:
            base_msg += " Note: this matches a photo you uploaded previously."

        return {
            "scan_id": scan_id,
            "image_quality": "good" if good else "poor",
            "quality_issue": None if good else q.issue,
            "result_basis": "image_and_description" if good else "description_only",
            "duplicate_image": duplicate_image,
            "message": base_msg,
        }

    @router.get("/{scan_id}/image")
    def get_scan_image(scan_id: int, user: dict = Depends(current_user)):
        """Serve the sanitized JPEG for a scan (owner patient, medical_reviewer, or admin via RLS)."""
        with db_for(user["user_id"], user["role"]) as conn:
            row = conn.execute(
                f"SELECT image_path FROM {S}.scan_records WHERE scan_id = %s",
                (scan_id,),
            ).fetchone()
        if not row or not row[0]:
            raise HTTPException(status_code=404, detail="Scan image not found.")
        root = _upload_dir()
        target = (root / row[0]).resolve()
        if not target.is_relative_to(root) or not target.is_file():
            raise HTTPException(status_code=404, detail="Scan image file missing.")
        return Response(content=target.read_bytes(), media_type="image/jpeg")

    return router

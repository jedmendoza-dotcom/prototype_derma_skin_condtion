"""Medical Reviewer endpoints for DermaScreen.

Every query executes under db_for(user_id, role), where PostgreSQL Row-Level
Security permits `medical_reviewer` to inspect de-identified scans (`v_scan_summary`
hides patient usernames) and create/update their own `medical_reviews`.
"""
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from pydantic import BaseModel, Field

from db import db_for

S = "skin_classification_schema"


class ReviewSubmitIn(BaseModel):
    decision: Literal["confirmed", "corrected", "rejected"]
    final_condition_id: int | None = None
    comments: str | None = Field(default=None, max_length=1000)


def _require_reviewer(user: dict) -> None:
    if user.get("role") != "medical_reviewer":
        raise HTTPException(status_code=403, detail="Medical reviewer access required.")


def make_router(current_user) -> APIRouter:
    router = APIRouter(prefix="/reviews", tags=["reviews"])

    @router.get("/queue")
    def review_queue(
        status: Literal["pending", "reviewed", "all"] = Query("all"),
        user: dict = Depends(current_user),
    ):
        _require_reviewer(user)
        where = ""
        if status == "pending":
            where = "WHERE v.status <> 'reviewed'"
        elif status == "reviewed":
            where = "WHERE v.status = 'reviewed'"

        with db_for(user["user_id"], user["role"]) as conn:
            rows = conn.execute(
                f"SELECT v.scan_id, v.scanned_at, v.status::text, v.top_condition, "
                f"       v.top_confidence, v.review_decision::text, v.final_condition, "
                f"       s.age_group, s.body_area, s.itch_score, s.image_quality, s.result_basis "
                f"FROM {S}.v_scan_summary v "
                f"JOIN {S}.scan_records s ON s.scan_id = v.scan_id "
                f"{where} "
                f"ORDER BY (v.status = 'reviewed') ASC, v.scanned_at DESC LIMIT 100"
            ).fetchall()

        return [
            {
                "scan_id": r[0],
                "scanned_at": r[1].isoformat() if r[1] else "",
                "status": r[2],
                "top_condition": r[3],
                "top_confidence": float(r[4]) if r[4] is not None else None,
                "review_decision": r[5],
                "final_condition": r[6],
                "age_group": r[7],
                "body_area": r[8],
                "itch_score": r[9],
                "image_quality": r[10],
                "result_basis": r[11],
            }
            for r in rows
        ]

    @router.get("/{scan_id}")
    def get_review_case(scan_id: int, user: dict = Depends(current_user)):
        _require_reviewer(user)
        with db_for(user["user_id"], user["role"]) as conn:
            scan = conn.execute(
                f"SELECT s.scan_id, s.scanned_at, s.status::text, s.age_group, s.duration_range, "
                f"       s.itch_score, s.has_swelling, s.has_allergy, s.allergy_details, "
                f"       s.body_area, s.description, s.image_quality, s.quality_issue, "
                f"       s.result_basis, s.result_method "
                f"FROM {S}.scan_records s WHERE s.scan_id = %s",
                (scan_id,),
            ).fetchone()
            if not scan:
                raise HTTPException(status_code=404, detail="Scan not found.")

            preds = conn.execute(
                f"SELECT r.rank, r.confidence, c.condition_id, c.code, c.name, c.category "
                f"FROM {S}.classification_results r "
                f"JOIN {S}.skin_conditions c ON c.condition_id = r.condition_id "
                f"WHERE r.scan_id = %s ORDER BY r.rank",
                (scan_id,),
            ).fetchall()

            rev = conn.execute(
                f"SELECT mr.review_id, mr.reviewer_id, mr.decision::text, mr.final_condition_id, "
                f"       fc.name, mr.comments, mr.reviewed_at "
                f"FROM {S}.medical_reviews mr "
                f"LEFT JOIN {S}.skin_conditions fc ON fc.condition_id = mr.final_condition_id "
                f"WHERE mr.scan_id = %s",
                (scan_id,),
            ).fetchone()

        return {
            "scan_id": scan[0],
            "scanned_at": scan[1].isoformat() if scan[1] else "",
            "status": scan[2],
            "age_group": scan[3],
            "duration_range": scan[4],
            "itch_score": scan[5],
            "has_swelling": scan[6],
            "has_allergy": scan[7],
            "allergy_details": scan[8],
            "body_area": scan[9],
            "description": scan[10],
            "image_quality": scan[11],
            "quality_issue": scan[12],
            "result_basis": scan[13],
            "result_method": scan[14],
            "image_url": f"/scans/{scan[0]}/image",
            "predictions": [
                {
                    "rank": p[0],
                    "confidence": float(p[1]),
                    "condition_id": p[2],
                    "code": p[3],
                    "name": p[4],
                    "category": p[5],
                }
                for p in preds
            ],
            "review": None if not rev else {
                "review_id": rev[0],
                "reviewer_id": rev[1],
                "decision": rev[2],
                "final_condition_id": rev[3],
                "final_condition_name": rev[4],
                "comments": rev[5],
                "reviewed_at": rev[6].isoformat() if rev[6] else None,
            },
        }

    @router.post("/{scan_id}")
    def submit_review(
        scan_id: int,
        body: ReviewSubmitIn,
        request: Request,
        user: dict = Depends(current_user),
    ):
        _require_reviewer(user)
        if body.decision == "rejected" and body.final_condition_id is not None:
            raise HTTPException(status_code=422, detail="Rejected scans must not set a final condition.")
        if body.decision != "rejected" and body.final_condition_id is None:
            raise HTTPException(status_code=422, detail="Confirmed or corrected reviews must select a condition.")

        comments = (body.comments or "").strip() or None

        with db_for(user["user_id"], user["role"]) as conn:
            exists = conn.execute(
                f"SELECT 1 FROM {S}.scan_records WHERE scan_id = %s",
                (scan_id,),
            ).fetchone()
            if not exists:
                raise HTTPException(status_code=404, detail="Scan not found.")

            if body.final_condition_id is not None:
                cond = conn.execute(
                    f"SELECT 1 FROM {S}.skin_conditions WHERE condition_id = %s",
                    (body.final_condition_id,),
                ).fetchone()
                if not cond:
                    raise HTTPException(status_code=422, detail="Selected condition does not exist.")

            existing_rev = conn.execute(
                f"SELECT reviewer_id FROM {S}.medical_reviews WHERE scan_id = %s",
                (scan_id,),
            ).fetchone()
            if existing_rev and existing_rev[0] != user["user_id"]:
                raise HTTPException(status_code=409, detail="This scan was already reviewed by another clinician.")

            if existing_rev is None:
                row = conn.execute(
                    f"INSERT INTO {S}.medical_reviews (scan_id, reviewer_id, decision, final_condition_id, comments) "
                    "VALUES (%s, %s, %s::skin_classification_schema.review_decision, %s, %s) "
                    "RETURNING review_id, decision::text, final_condition_id, comments, reviewed_at",
                    (scan_id, user["user_id"], body.decision, body.final_condition_id, comments),
                ).fetchone()
            else:
                row = conn.execute(
                    f"UPDATE {S}.medical_reviews SET "
                    "  decision = %s::skin_classification_schema.review_decision, "
                    "  final_condition_id = %s, "
                    "  comments = %s "
                    "WHERE scan_id = %s AND reviewer_id = %s "
                    "RETURNING review_id, decision::text, final_condition_id, comments, reviewed_at",
                    (body.decision, body.final_condition_id, comments, scan_id, user["user_id"]),
                ).fetchone()

            conn.execute(
                f"UPDATE {S}.scan_records SET status = 'reviewed' WHERE scan_id = %s",
                (scan_id,),
            )
            ip = request.client.host if request.client else None
            conn.execute(
                f"INSERT INTO {S}.audit_logs (user_id, action, entity, entity_id, ip_address) "
                "VALUES (%s, 'scan.reviewed', 'scan', %s, %s::inet)",
                (user["user_id"], scan_id, ip),
            )

        return {
            "review_id": row[0],
            "scan_id": scan_id,
            "decision": row[1],
            "final_condition_id": row[2],
            "comments": row[3],
            "reviewed_at": row[4].isoformat() if row[4] else None,
        }

    return router

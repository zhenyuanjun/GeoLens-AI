from __future__ import annotations

import uuid
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.openapi_responses import CREATED_RESPONSE, OK_RESPONSE, VALIDATION_ERROR_RESPONSE, not_found_response
from app.core.reporting import build_stub_report_url
from app.db.session import get_db
from app.api.auth import get_current_user, require_sample_access
from app.models.report import Report
from app.models.sample import Sample
from app.models.user import User
from app.schemas.report import ReportCreate, ReportRead

router = APIRouter(tags=["reports"])


@router.post(
    "/samples/{id}/reports",
    response_model=ReportRead,
    status_code=status.HTTP_201_CREATED,
    responses={
        **CREATED_RESPONSE,
        **not_found_response("Sample not found", "User not found"),
        **VALIDATION_ERROR_RESPONSE,
    },
)
def create_report(id: UUID, payload: ReportCreate, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Report:
    require_sample_access(db, id, current_user)

    generated_by = current_user.id

    report_id = uuid.uuid4()
    report = Report(
        id=report_id,
        sample_id=id,
        report_type=payload.report_type,
        report_url=payload.report_url or build_stub_report_url(report_id, payload.report_type),
        generated_by=generated_by,
    )
    db.add(report)
    db.commit()
    db.refresh(report)
    return report


@router.get(
    "/samples/{id}/reports",
    response_model=list[ReportRead],
    responses={**OK_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def list_reports(id: UUID, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> list[Report]:
    require_sample_access(db, id, current_user)

    statement = select(Report).where(Report.sample_id == id).order_by(Report.created_at.desc())
    return list(db.scalars(statement))

from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.openapi_responses import CREATED_RESPONSE, OK_RESPONSE, VALIDATION_ERROR_RESPONSE, not_found_response
from app.db.session import get_db
from app.models.lab_result import LabResult
from app.models.sample import Sample
from app.schemas.lab_result import LabResultCreate, LabResultRead

router = APIRouter(tags=["lab_results"])


@router.post(
    "/samples/{id}/lab-results",
    response_model=LabResultRead,
    status_code=status.HTTP_201_CREATED,
    responses={**CREATED_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def create_lab_result(id: UUID, payload: LabResultCreate, db: Session = Depends(get_db)) -> LabResult:
    if db.get(Sample, id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    lab_result = LabResult(sample_id=id, **payload.model_dump())
    db.add(lab_result)
    db.commit()
    db.refresh(lab_result)
    return lab_result


@router.get(
    "/samples/{id}/lab-results",
    response_model=list[LabResultRead],
    responses={**OK_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def list_lab_results(id: UUID, db: Session = Depends(get_db)) -> list[LabResult]:
    if db.get(Sample, id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    statement = select(LabResult).where(LabResult.sample_id == id).order_by(LabResult.created_at.desc())
    return list(db.scalars(statement))

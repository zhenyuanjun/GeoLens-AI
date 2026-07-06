from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.openapi_responses import (
    CREATED_RESPONSE,
    OK_RESPONSE,
    VALIDATION_ERROR_RESPONSE,
    bad_request_response,
    not_found_response,
)
from app.db.session import get_db
from app.models.ai_result import AIResult
from app.models.feedback import Feedback
from app.models.sample import Sample
from app.models.user import User
from app.schemas.feedback import FeedbackCreate, FeedbackRead

router = APIRouter(tags=["feedback"])


@router.post(
    "/samples/{id}/feedback",
    response_model=FeedbackRead,
    status_code=status.HTTP_201_CREATED,
    responses={
        **CREATED_RESPONSE,
        **bad_request_response("AI result does not belong to sample"),
        **not_found_response("Sample not found", "User not found", "AI result not found"),
        **VALIDATION_ERROR_RESPONSE,
    },
)
def create_feedback(id: UUID, payload: FeedbackCreate, db: Session = Depends(get_db)) -> Feedback:
    if db.get(Sample, id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    if db.get(User, payload.created_by) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    if payload.ai_result_id is not None:
        ai_result = db.get(AIResult, payload.ai_result_id)
        if ai_result is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="AI result not found")
        if ai_result.sample_id != id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="AI result does not belong to sample",
            )

    feedback = Feedback(sample_id=id, **payload.model_dump())
    db.add(feedback)
    db.commit()
    db.refresh(feedback)
    return feedback


@router.get(
    "/samples/{id}/feedback",
    response_model=list[FeedbackRead],
    responses={**OK_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def list_feedback(id: UUID, db: Session = Depends(get_db)) -> list[Feedback]:
    if db.get(Sample, id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    statement = select(Feedback).where(Feedback.sample_id == id).order_by(Feedback.created_at.desc())
    return list(db.scalars(statement))

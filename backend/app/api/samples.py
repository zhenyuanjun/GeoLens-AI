from __future__ import annotations

from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.openapi_responses import (
    CREATED_RESPONSE,
    NO_CONTENT_RESPONSE,
    OK_RESPONSE,
    VALIDATION_ERROR_RESPONSE,
    not_found_response,
)
from app.db.session import get_db
from app.api.auth import get_current_user, require_project_access, require_sample_access
from app.models.project import Project
from app.models.sample import Sample
from app.schemas.sample import SampleCreate, SampleRead, SampleUpdate
from app.services.sample_image_storage import SampleImageStorage, get_sample_image_storage

router = APIRouter(prefix="/samples", tags=["samples"])


@router.get("", response_model=list[SampleRead], responses={**OK_RESPONSE, **VALIDATION_ERROR_RESPONSE})
def list_samples(
    project_id: Optional[UUID] = Query(default=None),
    db: Session = Depends(get_db),
    current_user=Depends(get_current_user),
) -> list[Sample]:
    statement = select(Sample).order_by(Sample.created_at.desc())
    if project_id is not None:
        require_project_access(db, project_id, current_user)
        statement = statement.where(Sample.project_id == project_id)
    else:
        statement = statement.join(Project).where(Project.user_id == current_user.id)
    return list(db.scalars(statement))


@router.post(
    "",
    response_model=SampleRead,
    status_code=status.HTTP_201_CREATED,
    responses={**CREATED_RESPONSE, **not_found_response("Project not found"), **VALIDATION_ERROR_RESPONSE},
)
def create_sample(payload: SampleCreate, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Sample:
    require_project_access(db, payload.project_id, current_user)

    sample = Sample(**payload.model_dump())
    db.add(sample)
    db.commit()
    db.refresh(sample)
    return sample


@router.get(
    "/{sample_id}",
    response_model=SampleRead,
    responses={**OK_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def get_sample(sample_id: UUID, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Sample:
    return require_sample_access(db, sample_id, current_user)


@router.patch(
    "/{sample_id}",
    response_model=SampleRead,
    responses={**OK_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def update_sample(sample_id: UUID, payload: SampleUpdate, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Sample:
    sample = require_sample_access(db, sample_id, current_user)

    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(sample, key, value)

    db.commit()
    db.refresh(sample)
    return sample


@router.delete(
    "/{sample_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses={**NO_CONTENT_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def delete_sample(
    sample_id: UUID,
    db: Session = Depends(get_db),
    storage: SampleImageStorage = Depends(get_sample_image_storage),
    current_user=Depends(get_current_user),
) -> Response:
    sample = require_sample_access(db, sample_id, current_user)

    db.delete(sample)
    db.commit()
    storage.delete_sample_images(sample_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)

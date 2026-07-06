from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response, status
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
from app.models.sample import Sample
from app.models.sample_photo import SamplePhoto
from app.schemas.sample_photo import SamplePhotoCreate, SamplePhotoRead

router = APIRouter(tags=["sample_photos"])


@router.post(
    "/samples/{id}/photos",
    response_model=SamplePhotoRead,
    status_code=status.HTTP_201_CREATED,
    responses={**CREATED_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def create_sample_photo(id: UUID, payload: SamplePhotoCreate, db: Session = Depends(get_db)) -> SamplePhoto:
    if db.get(Sample, id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    sample_photo = SamplePhoto(sample_id=id, **payload.model_dump())
    db.add(sample_photo)
    db.commit()
    db.refresh(sample_photo)
    return sample_photo


@router.get(
    "/samples/{id}/photos",
    response_model=list[SamplePhotoRead],
    responses={**OK_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def list_sample_photos(id: UUID, db: Session = Depends(get_db)) -> list[SamplePhoto]:
    if db.get(Sample, id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    statement = (
        select(SamplePhoto)
        .where(SamplePhoto.sample_id == id)
        .order_by(SamplePhoto.captured_at.desc(), SamplePhoto.created_at.desc())
    )
    return list(db.scalars(statement))


@router.delete(
    "/photos/{photo_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses={**NO_CONTENT_RESPONSE, **not_found_response("Sample photo not found"), **VALIDATION_ERROR_RESPONSE},
)
def delete_sample_photo(photo_id: UUID, db: Session = Depends(get_db)) -> Response:
    sample_photo = db.get(SamplePhoto, photo_id)
    if sample_photo is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample photo not found")

    db.delete(sample_photo)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)

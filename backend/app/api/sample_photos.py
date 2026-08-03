from __future__ import annotations

from datetime import datetime
from pathlib import Path
from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, Response, UploadFile, status
from fastapi.responses import FileResponse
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
from app.api.auth import get_current_user, require_sample_access
from app.models.sample import Sample
from app.models.sample_photo import SamplePhoto
from app.schemas.sample_photo import SamplePhotoCreate, SamplePhotoRead
from app.services.image_upload_validation import (
    ImageTooLargeError,
    UnsupportedImageError,
    validate_image_upload,
)
from app.services.sample_image_storage import SampleImageStorage, get_sample_image_storage

router = APIRouter(tags=["sample_photos"])


@router.post(
    "/samples/{id}/photos",
    response_model=SamplePhotoRead,
    status_code=status.HTTP_201_CREATED,
    responses={**CREATED_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def create_sample_photo(id: UUID, payload: SamplePhotoCreate, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> SamplePhoto:
    require_sample_access(db, id, current_user)

    sample_photo = SamplePhoto(sample_id=id, **payload.model_dump())
    db.add(sample_photo)
    db.commit()
    db.refresh(sample_photo)
    return sample_photo


@router.post(
    "/samples/{id}/photos/upload",
    response_model=SamplePhotoRead,
    status_code=status.HTTP_201_CREATED,
    responses={**CREATED_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
async def upload_sample_photo(
    id: UUID,
    image: UploadFile = File(...),
    photo_type: str = Form(...),
    captured_at: datetime = Form(...),
    magnification: Optional[str] = Form(default=None),
    lighting_type: Optional[str] = Form(default=None),
    capture_device: Optional[str] = Form(default=None),
    notes: Optional[str] = Form(default=None),
    db: Session = Depends(get_db),
    storage: SampleImageStorage = Depends(get_sample_image_storage),
    current_user=Depends(get_current_user),
) -> SamplePhoto:
    require_sample_access(db, id, current_user)

    image_bytes = await image.read()
    if not image_bytes:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Image upload must not be empty")

    try:
        validate_image_upload(image_bytes, image.content_type)
    except UnsupportedImageError as exc:
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="Uploaded file must be JPEG, PNG, or HEIC",
        ) from exc
    except ImageTooLargeError as exc:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="Image must be 15 MB or smaller",
        ) from exc

    stored_image = storage.save(id, image_bytes, image.content_type)
    sample_photo = SamplePhoto(
        sample_id=id,
        image_url=stored_image.public_path,
        thumbnail_url=None,
        photo_type=photo_type,
        magnification=magnification,
        lighting_type=lighting_type,
        capture_device=capture_device,
        notes=notes,
        captured_at=captured_at,
    )
    db.add(sample_photo)
    db.commit()
    db.refresh(sample_photo)
    return sample_photo


@router.get("/media/samples/{sample_id}/{filename}", response_class=FileResponse)
def get_uploaded_sample_photo(
    sample_id: UUID,
    filename: str,
    db: Session = Depends(get_db),
    storage: SampleImageStorage = Depends(get_sample_image_storage),
    current_user=Depends(get_current_user),
) -> FileResponse:
    require_sample_access(db, sample_id, current_user)
    image_path = storage.resolve(Path("samples") / str(sample_id) / filename)
    if not image_path.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample image not found")
    return FileResponse(image_path)


@router.get(
    "/samples/{id}/photos",
    response_model=list[SamplePhotoRead],
    responses={**OK_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def list_sample_photos(id: UUID, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> list[SamplePhoto]:
    require_sample_access(db, id, current_user)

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
def delete_sample_photo(photo_id: UUID, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Response:
    sample_photo = db.get(SamplePhoto, photo_id)
    if sample_photo is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample photo not found")
    require_sample_access(db, sample_photo.sample_id, current_user)

    db.delete(sample_photo)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)

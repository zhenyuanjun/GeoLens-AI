from __future__ import annotations

from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class SamplePhotoBase(BaseModel):
    image_url: str
    thumbnail_url: Optional[str] = None
    photo_type: str
    magnification: Optional[str] = None
    lighting_type: Optional[str] = None
    capture_device: Optional[str] = None
    notes: Optional[str] = None
    captured_at: datetime


class SamplePhotoCreate(SamplePhotoBase):
    pass


class SamplePhotoRead(SamplePhotoBase):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    sample_id: UUID
    created_at: datetime

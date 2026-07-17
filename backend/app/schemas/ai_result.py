from __future__ import annotations

from datetime import datetime
from typing import Any, Optional
from uuid import UUID

from pydantic import BaseModel, ConfigDict

from app.schemas.field_observation import FieldObservation


class AIResultBase(BaseModel):
    model_name: str
    model_version: str
    minerals_json: dict[str, Any]
    texture_description: Optional[str] = None
    grain_size_band: Optional[str] = None
    evidence_notes: Optional[str] = None
    recommendation: Optional[str] = None
    economic_potential: Optional[str] = None
    confidence_score: Optional[float] = None


class AIResultCreate(AIResultBase):
    summary: Optional[str] = None
    should_save: Optional[bool] = None
    reason: Optional[str] = None
    analyzed_at: Optional[datetime] = None
    field_observation: Optional[FieldObservation] = None


class AIResultRead(AIResultCreate):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    sample_id: UUID
    created_at: datetime

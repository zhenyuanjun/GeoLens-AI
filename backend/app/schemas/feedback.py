from __future__ import annotations

from datetime import datetime
from typing import Any, Optional
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class FeedbackCreate(BaseModel):
    ai_result_id: Optional[UUID] = None
    feedback_type: str
    corrected_minerals_json: Optional[dict[str, Any]] = None
    comment: Optional[str] = None
    created_by: UUID


class FeedbackRead(FeedbackCreate):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    sample_id: UUID
    created_at: datetime

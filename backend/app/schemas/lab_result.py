from __future__ import annotations

from datetime import datetime
from typing import Any, Optional
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class LabResultBase(BaseModel):
    test_type: str
    lab_name: Optional[str] = None
    result_json: dict[str, Any]
    report_url: Optional[str] = None
    qa_status: str
    reported_at: Optional[datetime] = None


class LabResultCreate(LabResultBase):
    pass


class LabResultRead(LabResultBase):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    sample_id: UUID
    created_at: datetime

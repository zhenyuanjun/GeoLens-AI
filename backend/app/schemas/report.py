from __future__ import annotations

from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class ReportCreate(BaseModel):
    report_type: str = "PDF"
    report_url: Optional[str] = None
    generated_by: UUID


class ReportRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    sample_id: UUID
    report_type: str
    report_url: str
    generated_by: UUID
    created_at: datetime

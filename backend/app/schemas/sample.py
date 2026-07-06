from __future__ import annotations

from datetime import datetime
from decimal import Decimal
from typing import Optional
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class SampleBase(BaseModel):
    sample_number: str
    sample_type: Optional[str] = None
    mine_name: Optional[str] = None
    collector_name: Optional[str] = None
    latitude: Optional[Decimal] = None
    longitude: Optional[Decimal] = None
    gps_accuracy_m: Optional[Decimal] = None
    depth_from: Optional[Decimal] = None
    depth_to: Optional[Decimal] = None
    notes: Optional[str] = None
    status: str = "draft"


class SampleCreate(SampleBase):
    project_id: UUID


class SampleUpdate(BaseModel):
    sample_number: Optional[str] = None
    sample_type: Optional[str] = None
    mine_name: Optional[str] = None
    collector_name: Optional[str] = None
    latitude: Optional[Decimal] = None
    longitude: Optional[Decimal] = None
    gps_accuracy_m: Optional[Decimal] = None
    depth_from: Optional[Decimal] = None
    depth_to: Optional[Decimal] = None
    notes: Optional[str] = None
    status: Optional[str] = None


class SampleRead(SampleBase):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    project_id: UUID
    created_at: datetime
    updated_at: datetime

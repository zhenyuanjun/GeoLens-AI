from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any, Optional

from sqlalchemy import DateTime, ForeignKey, Text, Uuid, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.models.types import JsonDocument


class LabResult(Base):
    __tablename__ = "lab_results"

    id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), primary_key=True, default=uuid.uuid4)
    sample_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), ForeignKey("samples.id", ondelete="CASCADE"), index=True, nullable=False)
    test_type: Mapped[str] = mapped_column(Text, nullable=False)
    lab_name: Mapped[Optional[str]] = mapped_column(Text)
    result_json: Mapped[dict[str, Any]] = mapped_column(JsonDocument, nullable=False)
    report_url: Mapped[Optional[str]] = mapped_column(Text)
    qa_status: Mapped[str] = mapped_column(Text, nullable=False)
    reported_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now(), nullable=False)

    sample = relationship("Sample", back_populates="lab_results")

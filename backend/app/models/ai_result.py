from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal
from typing import Any, Optional

from sqlalchemy import Boolean, DateTime, ForeignKey, Numeric, Text, Uuid, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.models.types import JsonDocument


class AIResult(Base):
    __tablename__ = "ai_results"

    id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), primary_key=True, default=uuid.uuid4)
    sample_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), ForeignKey("samples.id", ondelete="CASCADE"), index=True, nullable=False)
    model_name: Mapped[str] = mapped_column(Text, nullable=False)
    model_version: Mapped[str] = mapped_column(Text, nullable=False)
    minerals_json: Mapped[dict[str, Any]] = mapped_column(JsonDocument, nullable=False)
    texture_description: Mapped[Optional[str]] = mapped_column(Text)
    grain_size_band: Mapped[Optional[str]] = mapped_column(Text)
    evidence_notes: Mapped[Optional[str]] = mapped_column(Text)
    recommendation: Mapped[Optional[str]] = mapped_column(Text)
    economic_potential: Mapped[Optional[str]] = mapped_column(Text)
    confidence_score: Mapped[Optional[Decimal]] = mapped_column(Numeric(5, 4))
    summary: Mapped[Optional[str]] = mapped_column(Text)
    should_save: Mapped[Optional[bool]] = mapped_column(Boolean)
    reason: Mapped[Optional[str]] = mapped_column(Text)
    analyzed_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    field_observation: Mapped[Optional[dict[str, Any]]] = mapped_column("field_observation_json", JsonDocument)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now(), nullable=False)

    sample = relationship("Sample", back_populates="ai_results")
    feedback = relationship("Feedback", back_populates="ai_result")

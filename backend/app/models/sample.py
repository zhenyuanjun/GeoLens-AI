from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal
from typing import Optional

from sqlalchemy import DateTime, ForeignKey, Numeric, Text, Uuid, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base


class Sample(Base):
    __tablename__ = "samples"

    id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), primary_key=True, default=uuid.uuid4)
    project_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), ForeignKey("projects.id", ondelete="CASCADE"), index=True, nullable=False)
    sample_number: Mapped[str] = mapped_column(Text, index=True, nullable=False)
    sample_type: Mapped[Optional[str]] = mapped_column(Text)
    mine_name: Mapped[Optional[str]] = mapped_column(Text)
    collector_name: Mapped[Optional[str]] = mapped_column(Text)
    latitude: Mapped[Optional[Decimal]] = mapped_column(Numeric(10, 7))
    longitude: Mapped[Optional[Decimal]] = mapped_column(Numeric(10, 7))
    gps_accuracy_m: Mapped[Optional[Decimal]] = mapped_column(Numeric(10, 2))
    depth_from: Mapped[Optional[Decimal]] = mapped_column(Numeric(10, 2))
    depth_to: Mapped[Optional[Decimal]] = mapped_column(Numeric(10, 2))
    notes: Mapped[Optional[str]] = mapped_column(Text)
    status: Mapped[str] = mapped_column(Text, default="draft", server_default="draft", index=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now(), index=True, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        onupdate=func.now(),
        nullable=False,
    )

    project = relationship("Project", back_populates="samples")
    photos = relationship("SamplePhoto", back_populates="sample", cascade="all, delete-orphan")
    ai_results = relationship("AIResult", back_populates="sample", cascade="all, delete-orphan")
    lab_results = relationship("LabResult", back_populates="sample", cascade="all, delete-orphan")
    tags = relationship("SampleTag", back_populates="sample", cascade="all, delete-orphan")
    reports = relationship("Report", back_populates="sample", cascade="all, delete-orphan")
    feedback = relationship("Feedback", back_populates="sample", cascade="all, delete-orphan")

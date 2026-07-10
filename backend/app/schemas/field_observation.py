from __future__ import annotations

from datetime import datetime, timezone
from enum import Enum
from typing import Optional
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field


class CaptureMode(str, Enum):
    rock = "rock"
    microscope = "microscope"
    macro = "macro"


class CaptureMetadata(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    capture_mode: CaptureMode = Field(alias="captureMode")
    timestamp: datetime
    device_model: str = Field(alias="deviceModel")
    magnification: Optional[str] = None
    orientation: str


class FieldObservation(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    observation_id: UUID = Field(alias="observationID")
    sample_id: Optional[UUID] = Field(default=None, alias="sampleID")
    image_id: UUID = Field(alias="imageID")
    capture_mode: CaptureMode = Field(alias="captureMode")

    weathering_level: Optional[str] = Field(default=None, alias="weatheringLevel")
    moisture: Optional[str] = None
    surface_condition: Optional[str] = Field(default=None, alias="surfaceCondition")

    texture: Optional[str] = None
    grain_visibility: Optional[str] = Field(default=None, alias="grainVisibility")
    grain_size: Optional[str] = Field(default=None, alias="grainSize")
    sorting: Optional[str] = None
    roundness: Optional[str] = None

    dominant_colors: list[str] = Field(alias="dominantColors")
    reflective_particles: Optional[bool] = Field(default=None, alias="reflectiveParticles")
    fractures_visible: Optional[bool] = Field(default=None, alias="fracturesVisible")
    veins_visible: Optional[bool] = Field(default=None, alias="veinsVisible")
    crystal_boundaries_visible: Optional[bool] = Field(default=None, alias="crystalBoundariesVisible")

    human_notes: str = Field(alias="humanNotes")
    ai_summary: Optional[str] = Field(default=None, alias="aiSummary")
    confidence: Optional[float] = Field(default=None, ge=0.0, le=1.0)

    recommended_action: Optional[str] = Field(default=None, alias="recommendedAction")
    should_keep_sample: Optional[bool] = Field(default=None, alias="shouldKeepSample")

    observer: str
    created_at: datetime = Field(alias="createdAt")
    updated_at: datetime = Field(alias="updatedAt")

    @classmethod
    def initial(
        cls,
        capture_metadata: Optional[CaptureMetadata] = None,
        observer: str = "Field user",
        created_at: Optional[datetime] = None,
    ) -> "FieldObservation":
        timestamp = created_at or datetime.now(timezone.utc)
        capture_mode = capture_metadata.capture_mode if capture_metadata else CaptureMode.rock

        return cls(
            observationID=uuid4(),
            sampleID=None,
            imageID=uuid4(),
            captureMode=capture_mode,
            weatheringLevel=None,
            moisture=None,
            surfaceCondition=None,
            texture=None,
            grainVisibility=None,
            grainSize=None,
            sorting=None,
            roundness=None,
            dominantColors=[],
            reflectiveParticles=None,
            fracturesVisible=None,
            veinsVisible=None,
            crystalBoundariesVisible=None,
            humanNotes="",
            aiSummary=None,
            confidence=None,
            recommendedAction=None,
            shouldKeepSample=None,
            observer=observer,
            createdAt=timestamp,
            updatedAt=timestamp,
        )


class FieldObservationAnalysisRequest(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    field_observation: Optional[FieldObservation] = Field(default=None, alias="fieldObservation")
    capture_metadata: Optional[CaptureMetadata] = Field(default=None, alias="captureMetadata")


FIELD_OBSERVATION_RESPONSE_SCHEMA: dict[str, object] = {
    "type": "object",
    "additionalProperties": False,
    "required": [
        "observationID",
        "sampleID",
        "imageID",
        "captureMode",
        "weatheringLevel",
        "moisture",
        "surfaceCondition",
        "texture",
        "grainVisibility",
        "grainSize",
        "sorting",
        "roundness",
        "dominantColors",
        "reflectiveParticles",
        "fracturesVisible",
        "veinsVisible",
        "crystalBoundariesVisible",
        "humanNotes",
        "aiSummary",
        "confidence",
        "recommendedAction",
        "shouldKeepSample",
        "observer",
        "createdAt",
        "updatedAt",
    ],
    "properties": {
        "observationID": {"type": "string", "description": "UUID string for this observation."},
        "sampleID": {"type": ["string", "null"], "description": "UUID string for a linked sample, or null."},
        "imageID": {"type": "string", "description": "UUID string for the captured image."},
        "captureMode": {"type": "string", "enum": ["rock", "microscope", "macro"]},
        "weatheringLevel": {"type": ["string", "null"]},
        "moisture": {"type": ["string", "null"]},
        "surfaceCondition": {"type": ["string", "null"]},
        "texture": {"type": ["string", "null"]},
        "grainVisibility": {"type": ["string", "null"]},
        "grainSize": {"type": ["string", "null"]},
        "sorting": {"type": ["string", "null"]},
        "roundness": {"type": ["string", "null"]},
        "dominantColors": {"type": "array", "items": {"type": "string"}},
        "reflectiveParticles": {"type": ["boolean", "null"]},
        "fracturesVisible": {"type": ["boolean", "null"]},
        "veinsVisible": {"type": ["boolean", "null"]},
        "crystalBoundariesVisible": {"type": ["boolean", "null"]},
        "humanNotes": {"type": "string"},
        "aiSummary": {"type": ["string", "null"]},
        "confidence": {"type": ["number", "null"], "minimum": 0, "maximum": 1},
        "recommendedAction": {"type": ["string", "null"]},
        "shouldKeepSample": {"type": ["boolean", "null"]},
        "observer": {"type": "string"},
        "createdAt": {"type": "string", "description": "ISO-8601 timestamp."},
        "updatedAt": {"type": "string", "description": "ISO-8601 timestamp."},
    },
}

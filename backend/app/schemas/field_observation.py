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


class AlternativeHypothesis(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    name: str
    explanation: str


class ConfidenceBreakdown(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    observation_confidence: Optional[float] = Field(
        default=None,
        alias="observationConfidence",
        ge=0.0,
        le=1.0,
    )
    interpretation_confidence: Optional[float] = Field(
        default=None,
        alias="interpretationConfidence",
        ge=0.0,
        le=1.0,
    )
    mineral_identification_confidence: Optional[float] = Field(
        default=None,
        alias="mineralIdentificationConfidence",
        ge=0.0,
        le=1.0,
    )
    economic_assessment_confidence: Optional[float] = Field(
        default=None,
        alias="economicAssessmentConfidence",
        ge=0.0,
        le=1.0,
    )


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

    # Optional defaults preserve decoding of observations created before reasoning v1.
    key_observations: list[str] = Field(default_factory=list, alias="keyObservations")
    geological_reasoning: list[str] = Field(default_factory=list, alias="geologicalReasoning")
    ai_interpretation: list[str] = Field(default_factory=list, alias="aiInterpretation")
    supporting_evidence: list[str] = Field(default_factory=list, alias="supportingEvidence")
    limitations: list[str] = Field(default_factory=list)
    alternative_hypotheses: list[AlternativeHypothesis] = Field(
        default_factory=list,
        alias="alternativeHypotheses",
    )
    confidence_breakdown: Optional[ConfidenceBreakdown] = Field(
        default=None,
        alias="confidenceBreakdown",
    )
    recommended_next_steps: list[str] = Field(default_factory=list, alias="recommendedNextSteps")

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
            keyObservations=[],
            geologicalReasoning=[],
            aiInterpretation=[],
            supportingEvidence=[],
            limitations=[],
            alternativeHypotheses=[],
            confidenceBreakdown=None,
            recommendedNextSteps=[],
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
        "keyObservations",
        "geologicalReasoning",
        "aiInterpretation",
        "supportingEvidence",
        "limitations",
        "alternativeHypotheses",
        "confidenceBreakdown",
        "recommendedNextSteps",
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
        "keyObservations": {
            "type": "array",
            "items": {"type": "string"},
            "description": "Directly visible observations only; no geological interpretation.",
        },
        "geologicalReasoning": {
            "type": "array",
            "items": {"type": "string"},
            "description": "Concise logical links between visible observations and tentative interpretations.",
        },
        "aiInterpretation": {
            "type": "array",
            "items": {"type": "string"},
            "description": "Probabilistic geological meaning inferred from the observations.",
        },
        "supportingEvidence": {
            "type": "array",
            "items": {"type": "string"},
            "description": "Observed features that support the interpretations.",
        },
        "limitations": {
            "type": "array",
            "items": {"type": "string"},
            "description": "Image or evidence constraints that limit certainty.",
        },
        "alternativeHypotheses": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["name", "explanation"],
                "properties": {
                    "name": {"type": "string"},
                    "explanation": {"type": "string"},
                },
            },
        },
        "confidenceBreakdown": {
            "type": ["object", "null"],
            "additionalProperties": False,
            "required": [
                "observationConfidence",
                "interpretationConfidence",
                "mineralIdentificationConfidence",
                "economicAssessmentConfidence",
            ],
            "properties": {
                "observationConfidence": {"type": ["number", "null"], "minimum": 0, "maximum": 1},
                "interpretationConfidence": {"type": ["number", "null"], "minimum": 0, "maximum": 1},
                "mineralIdentificationConfidence": {
                    "type": ["number", "null"],
                    "minimum": 0,
                    "maximum": 1,
                },
                "economicAssessmentConfidence": {
                    "type": ["number", "null"],
                    "minimum": 0,
                    "maximum": 1,
                },
            },
        },
        "recommendedNextSteps": {
            "type": "array",
            "items": {"type": "string"},
            "description": "Specific field, imaging, or analytical actions that address uncertainty.",
        },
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

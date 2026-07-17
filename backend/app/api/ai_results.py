from __future__ import annotations

from decimal import Decimal
from typing import Any
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.openapi_responses import CREATED_RESPONSE, OK_RESPONSE, VALIDATION_ERROR_RESPONSE, not_found_response
from app.db.session import get_db
from app.models.ai_result import AIResult
from app.models.sample import Sample
from app.schemas.ai_result import AIResultCreate, AIResultRead

router = APIRouter(tags=["ai_results"])


MOCK_MODEL_NAME = "geolens-mock-vision"
MOCK_MODEL_VERSION = "mock-v0.1"


def _build_mock_analysis(sample: Sample) -> dict[str, Any]:
    sample_context = " ".join(
        value
        for value in [
            sample.sample_number,
            sample.sample_type,
            sample.mine_name,
            sample.notes,
        ]
        if value
    ).lower()

    has_metallic_context = any(term in sample_context for term in ["metallic", "dark", "ore", "sulfide", "pyrite"])
    if has_metallic_context:
        minerals_json = {
            "predictions": [
                {"name": "Quartz", "confidence": 0.88},
                {"name": "Pyrite", "confidence": 0.79},
                {"name": "Magnetite", "confidence": 0.72},
            ]
        }
        texture_description = "Coarse granular texture with localized metallic luster."
        evidence_notes = "Dark reflective grains, angular boundaries, and mixed light/dark mineral phases support follow-up screening."
        recommendation = "XRF suggested; consider lab verification before any economic decision."
        economic_potential = "medium"
        confidence_score = Decimal("0.7967")
    else:
        minerals_json = {
            "predictions": [
                {"name": "Quartz", "confidence": 0.82},
                {"name": "Pyrite", "confidence": 0.58},
                {"name": "Magnetite", "confidence": 0.48},
            ]
        }
        texture_description = "Mixed granular texture with limited visible metallic indicators."
        evidence_notes = "Light matrix minerals dominate; any opaque grains should be confirmed with better photos or field tests."
        recommendation = "Retake photo if image quality is poor; use XRF only if project context warrants screening."
        economic_potential = "low"
        confidence_score = Decimal("0.6267")

    return {
        "model_name": MOCK_MODEL_NAME,
        "model_version": MOCK_MODEL_VERSION,
        "minerals_json": minerals_json,
        "texture_description": texture_description,
        "grain_size_band": "medium to coarse",
        "evidence_notes": evidence_notes,
        "recommendation": recommendation,
        "economic_potential": economic_potential,
        "confidence_score": confidence_score,
    }


@router.post(
    "/samples/{id}/analyze",
    response_model=AIResultRead,
    status_code=status.HTTP_201_CREATED,
    responses={**CREATED_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def analyze_sample(id: UUID, db: Session = Depends(get_db)) -> AIResult:
    sample = db.get(Sample, id)
    if sample is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    ai_result = AIResult(sample_id=id, **_build_mock_analysis(sample))
    sample.status = "analyzed"
    db.add(ai_result)
    db.commit()
    db.refresh(ai_result)
    return ai_result


@router.post(
    "/samples/{id}/ai-results",
    response_model=AIResultRead,
    status_code=status.HTTP_201_CREATED,
    responses={**CREATED_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def create_ai_result(id: UUID, payload: AIResultCreate, db: Session = Depends(get_db)) -> AIResult:
    """Persist an analysis result that was already produced by the field-observation endpoint."""
    if db.get(Sample, id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    values = payload.model_dump(exclude={"field_observation"})
    if payload.confidence_score is not None:
        values["confidence_score"] = Decimal(str(payload.confidence_score))
    if payload.field_observation is not None:
        observation = payload.field_observation.model_copy(update={"sample_id": id})
        values["field_observation"] = observation.model_dump(mode="json", by_alias=True)

    ai_result = AIResult(sample_id=id, **values)
    db.add(ai_result)
    db.commit()
    db.refresh(ai_result)
    return ai_result


@router.get(
    "/samples/{id}/ai-results",
    response_model=list[AIResultRead],
    responses={**OK_RESPONSE, **not_found_response("Sample not found"), **VALIDATION_ERROR_RESPONSE},
)
def list_ai_results(id: UUID, db: Session = Depends(get_db)) -> list[AIResult]:
    if db.get(Sample, id) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")

    statement = select(AIResult).where(AIResult.sample_id == id).order_by(AIResult.created_at.desc())
    return list(db.scalars(statement))

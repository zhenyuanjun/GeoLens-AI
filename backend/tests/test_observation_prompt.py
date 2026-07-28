from __future__ import annotations

from datetime import datetime, timezone

from app.schemas.field_observation import CaptureMetadata, FieldObservation
from app.services.observation_prompt import PROMPT_VERSION, build_field_observation_prompt


def test_field_observation_prompt_is_observation_first_and_contract_preserving() -> None:
    timestamp = datetime(2026, 7, 8, 12, 0, tzinfo=timezone.utc)
    metadata = CaptureMetadata(
        captureMode="microscope",
        timestamp=timestamp,
        deviceModel="iPhone17,1",
        magnification="200x",
        orientation="portrait",
    )
    observation = FieldObservation.initial(capture_metadata=metadata, created_at=timestamp)

    prompt = build_field_observation_prompt(observation, metadata, timestamp)

    assert PROMPT_VERSION in prompt
    assert "Required reasoning sequence:" in prompt
    assert "1. Observe." in prompt
    assert "2. Reason from those observations." in prompt
    assert "3. Interpret probabilistically." in prompt
    assert "4. Explain the supporting evidence." in prompt
    assert "5. Explain the limitations." in prompt
    assert "6. Consider alternative hypotheses." in prompt
    assert "7. Recommend the next analytical steps." in prompt
    assert 'Do not add a nested "observation"' in prompt
    assert "grainVisibility" in prompt
    assert "crystalBoundariesVisible" in prompt
    assert "reflectiveParticles" in prompt
    assert "keyObservations contains only directly visible information" in prompt
    assert "geologicalReasoning contains 1-4 explicit logical links" in prompt
    assert "aiInterpretation contains 1-3 tentative geological meanings" in prompt
    assert 'supportingEvidence answers "Why does this interpretation have support?"' in prompt
    assert 'limitations answers "Why is certainty limited?"' in prompt
    assert "alternativeHypotheses contains 2-4 plausible alternatives" in prompt
    assert "recommendedNextSteps contains 2-5 specific actions" in prompt
    assert "observationConfidence" in prompt
    assert "interpretationConfidence" in prompt
    assert "mineralIdentificationConfidence" in prompt
    assert "economicAssessmentConfidence" in prompt
    assert "cannot distinguish from the image alone" in prompt
    assert "Never claim mineral identity" in prompt
    assert "Only set aiSummary to \"Insufficient evidence" in prompt
    assert "not observable" in prompt
    assert "the image has enough context" in prompt

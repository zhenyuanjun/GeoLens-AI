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
    assert "Observation first" in prompt
    assert "Image quality second" in prompt
    assert "Interpretation third" in prompt
    assert "Decision support last" in prompt
    assert "Visible observations:" in prompt
    assert "Image quality:" in prompt
    assert "Possible interpretation:" in prompt
    assert "Decision support:" in prompt
    assert 'Do not add a nested "observation"' in prompt
    assert "grainVisibility" in prompt
    assert "crystalBoundariesVisible" in prompt
    assert "reflectiveParticles" in prompt
    assert "grain shape" in prompt
    assert "crystal habit" in prompt
    assert "metallic luster" in prompt
    assert "fractures" in prompt
    assert "veins" in prompt
    assert "matrix" in prompt
    assert "focusQuality" in prompt
    assert "lightingQuality" in prompt
    assert "overallImageQuality" in prompt
    assert "consistent with" in prompt
    assert "may represent" in prompt
    assert "cannot distinguish" in prompt
    assert "Never identify mineral species with certainty" in prompt
    assert "Only set aiSummary to \"Insufficient evidence" in prompt
    assert "Do not start with \"Insufficient evidence\" when any geologic visual evidence is visible" in prompt
    assert "not observable" in prompt
    assert "The image has enough context." in prompt

from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import Optional

from fastapi.testclient import TestClient

from app.api.analysis import get_openai_responses_service
from app.schemas.field_observation import CaptureMetadata, FieldObservation


class FakeOpenAIResponsesService:
    async def analyze_field_observation(
        self,
        image_bytes: bytes,
        image_media_type: str,
        field_observation: FieldObservation,
        capture_metadata: Optional[CaptureMetadata] = None,
    ) -> FieldObservation:
        assert image_bytes == b"fake-image"
        assert image_media_type == "image/jpeg"
        assert capture_metadata is not None
        return field_observation.model_copy(
            update={
                "ai_summary": "Image shows mixed light and dark grains.",
                "confidence": 0.81,
                "recommended_action": "Keep sample for field follow-up.",
                "should_keep_sample": True,
                "updated_at": datetime(2026, 7, 7, 13, 0, tzinfo=timezone.utc),
            }
        )


def test_field_observation_endpoint_callable(client: TestClient) -> None:
    client.app.dependency_overrides[get_openai_responses_service] = lambda: FakeOpenAIResponsesService()
    try:
        response = client.post(
            "/analysis/field-observation",
            files={"image": ("rock.jpg", b"fake-image", "image/jpeg")},
            data={
                "capture_metadata": json.dumps(
                    {
                        "captureMode": "rock",
                        "timestamp": "2026-07-07T12:00:00Z",
                        "deviceModel": "iPhone17,1",
                        "orientation": "portrait",
                    }
                )
            },
        )
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == 200
    payload = response.json()
    assert payload["captureMode"] == "rock"
    assert payload["aiSummary"] == "Image shows mixed light and dark grains."
    assert payload["confidence"] == 0.81
    assert payload["recommendedAction"] == "Keep sample for field follow-up."
    assert payload["shouldKeepSample"] is True

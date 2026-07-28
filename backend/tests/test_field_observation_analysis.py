from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import Optional

import pytest
from fastapi.testclient import TestClient

from app.api.analysis import get_openai_responses_service
from app.schemas.field_observation import CaptureMetadata, FieldObservation
from app.services.image_upload_validation import MAX_IMAGE_UPLOAD_BYTES
from app.services.openai_responses_service import (
    OpenAIResponsesAPIError,
    OpenAIResponsesConfigError,
    OpenAIResponsesMalformedError,
    OpenAIResponsesService,
    OpenAIResponsesTimeoutError,
)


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


class FailingOpenAIResponsesService:
    def __init__(self, error: Exception) -> None:
        self.error = error

    async def analyze_field_observation(
        self,
        image_bytes: bytes,
        image_media_type: str,
        field_observation: FieldObservation,
        capture_metadata: Optional[CaptureMetadata] = None,
    ) -> FieldObservation:
        raise self.error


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


@pytest.mark.parametrize(
    ("service_error", "expected_status", "expected_detail"),
    [
        (
            OpenAIResponsesTimeoutError("provider secret timeout"),
            504,
            "Analysis took too long. Try again.",
        ),
        (
            OpenAIResponsesMalformedError("provider schema details"),
            502,
            "Analysis returned an unreadable result. Try again.",
        ),
        (
            OpenAIResponsesAPIError("provider credential details"),
            502,
            "Analysis service is temporarily unavailable. Try again later.",
        ),
    ],
)
def test_field_observation_endpoint_sanitizes_provider_failures(
    client: TestClient,
    service_error: Exception,
    expected_status: int,
    expected_detail: str,
) -> None:
    client.app.dependency_overrides[get_openai_responses_service] = lambda: FailingOpenAIResponsesService(
        service_error
    )
    try:
        response = client.post(
            "/analysis/field-observation",
            files={"image": ("rock.jpg", b"fake-image", "image/jpeg")},
        )
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == expected_status
    assert response.json() == {"detail": expected_detail}
    assert "provider" not in response.text.lower()


def test_field_observation_endpoint_rejects_unsupported_image(client: TestClient) -> None:
    client.app.dependency_overrides[get_openai_responses_service] = lambda: FakeOpenAIResponsesService()
    try:
        response = client.post(
            "/analysis/field-observation",
            files={"image": ("rock.gif", b"fake-image", "image/gif")},
        )
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == 415
    assert response.json()["detail"] == "Uploaded file must be JPEG, PNG, or HEIC"


def test_field_observation_endpoint_rejects_large_image(client: TestClient) -> None:
    client.app.dependency_overrides[get_openai_responses_service] = lambda: FakeOpenAIResponsesService()
    try:
        response = client.post(
            "/analysis/field-observation",
            files={
                "image": (
                    "rock.jpg",
                    b"x" * (MAX_IMAGE_UPLOAD_BYTES + 1),
                    "image/jpeg",
                )
            },
        )
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == 413
    assert response.json()["detail"] == "Image must be 15 MB or smaller"


def test_field_observation_endpoint_rejects_schema_mismatch(client: TestClient) -> None:
    client.app.dependency_overrides[get_openai_responses_service] = lambda: FakeOpenAIResponsesService()
    try:
        response = client.post(
            "/analysis/field-observation",
            files={"image": ("rock.jpg", b"fake-image", "image/jpeg")},
            data={"field_observation": '{"captureMode": "not-a-mode"}'},
        )
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == 422
    assert response.json()["detail"] == "Invalid field_observation JSON"


def test_field_observation_endpoint_sanitizes_missing_provider_configuration(
    client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    def unavailable_service() -> OpenAIResponsesService:
        raise OpenAIResponsesConfigError("secret configuration details")

    monkeypatch.setattr(
        OpenAIResponsesService,
        "from_environment",
        staticmethod(unavailable_service),
    )

    response = client.post(
        "/analysis/field-observation",
        files={"image": ("rock.jpg", b"fake-image", "image/jpeg")},
    )

    assert response.status_code == 503
    assert response.json()["detail"] == "Analysis service is temporarily unavailable. Try again later."
    assert "secret" not in response.text.lower()

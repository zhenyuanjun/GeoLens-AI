from __future__ import annotations

import asyncio
import json
from datetime import datetime, timezone

import httpx
import pytest

from app.schemas.field_observation import CaptureMetadata, FieldObservation
from app.services.openai_responses_service import (
    OpenAIResponsesAPIError,
    OpenAIResponsesMalformedError,
    OpenAIResponsesService,
    OpenAIResponsesTimeoutError,
)


def _field_observation_payload() -> dict[str, object]:
    return {
        "observationID": "11111111-1111-1111-1111-111111111111",
        "sampleID": None,
        "imageID": "22222222-2222-2222-2222-222222222222",
        "captureMode": "rock",
        "weatheringLevel": None,
        "moisture": None,
        "surfaceCondition": None,
        "texture": None,
        "grainVisibility": None,
        "grainSize": None,
        "sorting": None,
        "roundness": None,
        "dominantColors": [],
        "reflectiveParticles": None,
        "fracturesVisible": None,
        "veinsVisible": None,
        "crystalBoundariesVisible": None,
        "humanNotes": "",
        "aiSummary": None,
        "confidence": None,
        "recommendedAction": None,
        "shouldKeepSample": None,
        "observer": "Field user",
        "createdAt": "2026-07-07T12:00:00Z",
        "updatedAt": "2026-07-07T12:00:00Z",
    }


def _base_observation() -> FieldObservation:
    return FieldObservation.model_validate(_field_observation_payload())


def _four_stage_summary() -> str:
    return "\n".join(
        [
            (
                "Visible observations: grain visibility individual grains visible; grain size fine to medium; "
                "grain shape angular to euhedral; crystal boundaries visible; crystal habit euhedral; "
                "reflective particles visible; metallic luster may be present; fractures not visible; "
                "veins not visible; matrix light colored; dominant colors gray, silver, white."
            ),
            "Image quality: focus quality sharp; lighting quality even; overall image quality usable.",
            (
                "Possible interpretation: visible reflective particles are consistent with a crystalline surface "
                "and may represent opaque phases; mineral species cannot distinguish from this image alone."
            ),
            (
                "Decision support: visible reflective particles and crystal boundaries support additional "
                "microscope images at different focus depths."
            ),
        ]
    )


async def _run_service(
    handler,
    *,
    max_attempts: int = 3,
    ai_debug_enabled: bool = False,
    ai_debug_dir: str | None = None,
) -> FieldObservation:
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        service = OpenAIResponsesService(
            api_key="test-key",
            model="gpt-test",
            http_client=client,
            max_attempts=max_attempts,
            retry_delay_seconds=0,
            ai_debug_enabled=ai_debug_enabled,
            ai_debug_dir=ai_debug_dir,
        )
        return await service.analyze_field_observation(
            image_bytes=b"fake-image",
            image_media_type="image/jpeg",
            field_observation=_base_observation(),
            capture_metadata=CaptureMetadata(
                captureMode="rock",
                timestamp=datetime(2026, 7, 7, 12, 0, tzinfo=timezone.utc),
                deviceModel="iPhone17,1",
                magnification=None,
                orientation="portrait",
            ),
        )


def test_openai_responses_service_successful_response() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        assert request.url == "https://api.openai.com/v1/responses"
        assert request.headers["Authorization"] == "Bearer test-key"
        payload = json.loads(request.content)
        assert payload["model"] == "gpt-test"
        assert payload["max_output_tokens"] == 2200
        assert payload["reasoning"] == {"effort": "low"}
        assert payload["input"][0]["content"][1]["type"] == "input_image"
        assert payload["text"]["verbosity"] == "low"
        assert payload["text"]["format"]["type"] == "json_schema"

        response_payload = _field_observation_payload()
        response_payload["observationID"] = "99999999-9999-9999-9999-999999999999"
        response_payload["aiSummary"] = _four_stage_summary()
        response_payload["confidence"] = 0.77
        response_payload["recommendedAction"] = "Visible grain colors and crystal boundaries support field validation."
        response_payload["shouldKeepSample"] = True
        response_payload["dominantColors"] = ["gray", "white"]

        return httpx.Response(
            200,
            json={
                "output": [
                    {
                        "type": "message",
                        "content": [{"type": "output_text", "text": json.dumps(response_payload)}],
                    }
                ]
            },
        )

    observation = asyncio.run(_run_service(handler))

    assert str(observation.observation_id) == "11111111-1111-1111-1111-111111111111"
    assert observation.ai_summary == _four_stage_summary()
    assert observation.confidence == 0.77
    assert observation.should_keep_sample is True
    assert observation.dominant_colors == ["gray", "white"]


def test_openai_responses_service_preserves_structured_geological_reasoning() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        request_payload = json.loads(request.content)
        response_schema = request_payload["text"]["format"]["schema"]
        assert {
            "keyObservations",
            "geologicalReasoning",
            "aiInterpretation",
            "supportingEvidence",
            "limitations",
            "alternativeHypotheses",
            "confidenceBreakdown",
            "recommendedNextSteps",
        }.issubset(response_schema["required"])

        response_payload = _field_observation_payload()
        response_payload.update(
            {
                "reflectiveParticles": True,
                "keyObservations": [
                    "Brassy reflective grains are visible in a pale matrix.",
                    "The texture suggests mineralization.",
                ],
                "geologicalReasoning": [
                    "Metallic reflectance permits consideration of an opaque phase but is not diagnostic."
                ],
                "aiInterpretation": [
                    "The reflective grains may represent a sulfide-bearing or oxide phase."
                ],
                "supportingEvidence": [
                    "Localized metallic reflectance supports considering an opaque phase."
                ],
                "limitations": [
                    "Lighting and the lack of a fresh surface limit comparison of luster and color."
                ],
                "alternativeHypotheses": [
                    {
                        "name": "Possible pyrite",
                        "explanation": "Brassy reflectance could fit pyrite, but crystal form and streak are not established.",
                    },
                    {
                        "name": "Possible magnetite",
                        "explanation": "An opaque oxide could appear reflective under the current lighting.",
                    },
                ],
                "confidenceBreakdown": {
                    "observationConfidence": 0.8,
                    "interpretationConfidence": 0.5,
                    "mineralIdentificationConfidence": 0.2,
                    "economicAssessmentConfidence": 0.1,
                },
                "recommendedNextSteps": [
                    "Because metallic reflectance is visible, test magnetism and streak on a fresh surface."
                ],
                "aiSummary": "Brassy reflective grains are visible in a pale matrix; their identity remains tentative.",
                "confidence": None,
                "recommendedAction": "Follow up.",
                "shouldKeepSample": True,
            }
        )
        return httpx.Response(200, json={"output_text": json.dumps(response_payload)})

    observation = asyncio.run(_run_service(handler))

    assert observation.key_observations == ["Brassy reflective grains are visible in a pale matrix."]
    assert observation.geological_reasoning
    assert observation.ai_interpretation
    assert observation.supporting_evidence
    assert observation.limitations
    assert [hypothesis.name for hypothesis in observation.alternative_hypotheses] == [
        "Possible pyrite",
        "Possible magnetite",
    ]
    assert observation.confidence_breakdown is not None
    assert observation.confidence == pytest.approx(0.4)
    assert observation.recommended_action == observation.recommended_next_steps[0]


def test_openai_responses_service_malformed_response() -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, json={"output_text": "not-json"})

    with pytest.raises(OpenAIResponsesMalformedError):
        asyncio.run(_run_service(handler))


def test_openai_responses_service_does_not_start_with_insufficient_without_unusable_image() -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        response_payload = _field_observation_payload()
        response_payload["aiSummary"] = "This appears to be useful field material."
        response_payload["confidence"] = 0.91
        response_payload["recommendedAction"] = "Save this sample."
        response_payload["shouldKeepSample"] = True

        return httpx.Response(200, json={"output_text": json.dumps(response_payload)})

    observation = asyncio.run(_run_service(handler))

    assert observation.ai_summary is not None
    assert observation.ai_summary.startswith("Visible observations:")
    assert "Image quality:" in observation.ai_summary
    assert "Possible interpretation:" in observation.ai_summary
    assert "Decision support:" in observation.ai_summary
    assert "Insufficient evidence" not in observation.ai_summary
    assert observation.confidence == 0.35
    assert observation.recommended_action is not None
    assert observation.recommended_action.startswith("No specific grain visibility")
    assert observation.should_keep_sample is False


def test_openai_responses_service_normalizes_unusable_blurry_response_to_insufficient() -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        response_payload = _field_observation_payload()
        response_payload["grainVisibility"] = "not observable"
        response_payload["aiSummary"] = "Focus quality: poor; the microscope frame is too blurry for observation."
        response_payload["confidence"] = 0.88
        response_payload["recommendedAction"] = "Keep sample for follow-up."
        response_payload["shouldKeepSample"] = True

        return httpx.Response(200, json={"output_text": json.dumps(response_payload)})

    observation = asyncio.run(_run_service(handler))

    assert observation.ai_summary == "Insufficient evidence to make a field observation from this image."
    assert observation.grain_visibility is None
    assert observation.confidence == 0.1
    assert observation.recommended_action == "Retake with sharp focus, even lighting, and visible scale."
    assert observation.should_keep_sample is False


def test_openai_responses_service_normalizes_not_observable_response_without_insufficient() -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        response_payload = _field_observation_payload()
        response_payload["grainVisibility"] = "not observable"
        response_payload["grainSize"] = "not observable"
        response_payload["texture"] = "not observable"
        response_payload["weatheringLevel"] = "not observable"
        response_payload["aiSummary"] = "The image has enough context for a field decision."
        response_payload["confidence"] = 0.88
        response_payload["recommendedAction"] = "Keep sample for follow-up."
        response_payload["shouldKeepSample"] = True

        return httpx.Response(200, json={"output_text": json.dumps(response_payload)})

    observation = asyncio.run(_run_service(handler))

    assert observation.ai_summary is not None
    assert observation.ai_summary.startswith("Visible observations:")
    assert "grain visibility not observable" in observation.ai_summary
    assert "focus quality" in observation.ai_summary
    assert "lighting quality" in observation.ai_summary
    assert "cannot distinguish" in observation.ai_summary
    assert "Insufficient evidence" not in observation.ai_summary
    assert observation.grain_visibility == "not observable"
    assert observation.grain_size == "not observable"
    assert observation.texture == "not observable"
    assert observation.confidence == 0.35
    assert observation.should_keep_sample is False


def test_openai_responses_service_rewrites_decision_first_response_from_observations() -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        response_payload = _field_observation_payload()
        response_payload["grainVisibility"] = "individual grains visible"
        response_payload["grainSize"] = "fine to medium"
        response_payload["roundness"] = "angular to euhedral"
        response_payload["texture"] = "granular"
        response_payload["dominantColors"] = ["gray", "silver", "white"]
        response_payload["reflectiveParticles"] = True
        response_payload["crystalBoundariesVisible"] = True
        response_payload["aiSummary"] = "The image has enough context."
        response_payload["confidence"] = 0.72
        response_payload["recommendedAction"] = "Keep sample."
        response_payload["shouldKeepSample"] = True

        return httpx.Response(200, json={"output_text": json.dumps(response_payload)})

    observation = asyncio.run(_run_service(handler))

    assert observation.ai_summary is not None
    assert observation.ai_summary.startswith("Visible observations:")
    assert "Image quality:" in observation.ai_summary
    assert "Possible interpretation:" in observation.ai_summary
    assert "Decision support:" in observation.ai_summary
    assert "grain visibility individual grains visible" in observation.ai_summary
    assert "grain size fine to medium" in observation.ai_summary
    assert "grain shape angular to euhedral" in observation.ai_summary
    assert "crystal boundaries visible" in observation.ai_summary
    assert "crystal habit angular to euhedral" in observation.ai_summary
    assert "reflective particles visible" in observation.ai_summary
    assert "metallic luster may be present" in observation.ai_summary
    assert "fractures not observable" in observation.ai_summary
    assert "veins not observable" in observation.ai_summary
    assert "matrix not observable" in observation.ai_summary
    assert "dominant colors gray, silver, white" in observation.ai_summary
    assert "focus quality" in observation.ai_summary
    assert "lighting quality" in observation.ai_summary
    assert "consistent with" in observation.ai_summary
    assert "may represent" in observation.ai_summary
    assert "cannot distinguish" in observation.ai_summary
    assert observation.recommended_action is not None
    assert observation.recommended_action.startswith("Visible observations include grain visibility: individual grains visible")
    assert "Follow-up sampling is recommended" in observation.recommended_action
    assert observation.should_keep_sample is True
    assert observation.confidence == 0.72


def test_openai_responses_service_writes_ai_debug_trace(tmp_path) -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        response_payload = _field_observation_payload()
        response_payload["grainVisibility"] = "individual grains visible"
        response_payload["grainSize"] = "fine"
        response_payload["texture"] = "granular"
        response_payload["dominantColors"] = ["gray", "white"]
        response_payload["aiSummary"] = _four_stage_summary()
        response_payload["confidence"] = 0.68
        response_payload["recommendedAction"] = "Observed individual grains and granular texture. Keep for field validation."
        response_payload["shouldKeepSample"] = True

        return httpx.Response(200, json={"output_text": json.dumps(response_payload)})

    observation = asyncio.run(
        _run_service(
            handler,
            ai_debug_enabled=True,
            ai_debug_dir=str(tmp_path),
        )
    )

    debug_files = list(tmp_path.glob("*.json"))
    assert len(debug_files) == 1

    trace = json.loads(debug_files[0].read_text(encoding="utf-8"))
    assert trace["model"] == "gpt-test"
    assert trace["promptVersion"] == "geolens-reasoning-v1-2026-07-24"
    assert "Required reasoning sequence:" in trace["prompt"]
    assert trace["imageMetadata"]["mediaType"] == "image/jpeg"
    assert trace["imageMetadata"]["byteCount"] == len(b"fake-image")
    assert trace["rawResponse"]["output_text"]
    assert trace["parsedResponse"]["grainVisibility"] == "individual grains visible"
    assert trace["mappedResponse"]["observationID"] == "11111111-1111-1111-1111-111111111111"
    assert trace["mappedResponse"]["aiSummary"] == observation.ai_summary
    assert trace["error"] is None


def test_openai_responses_service_disables_ai_debug_in_production(monkeypatch) -> None:
    monkeypatch.setenv("OPENAI_API_KEY", "test-key")
    monkeypatch.setenv("AI_DEBUG", "true")
    monkeypatch.setenv("APP_ENV", "production")

    service = OpenAIResponsesService.from_environment()

    assert service.ai_debug_enabled is False


def test_openai_responses_service_writes_ai_debug_trace_for_api_error(tmp_path) -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(400, json={"error": {"message": "bad image"}})

    with pytest.raises(OpenAIResponsesAPIError):
        asyncio.run(
            _run_service(
                handler,
                max_attempts=1,
                ai_debug_enabled=True,
                ai_debug_dir=str(tmp_path),
            )
        )

    debug_files = list(tmp_path.glob("*.json"))
    assert len(debug_files) == 1

    trace = json.loads(debug_files[0].read_text(encoding="utf-8"))
    assert trace["rawResponse"] == {"error": {"message": "bad image"}}
    assert trace["mappedResponse"] is None
    assert trace["error"] == "OpenAIResponsesAPIError: bad image"


def test_openai_responses_service_read_timeout_does_not_replay_generation() -> None:
    calls = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        raise httpx.ReadTimeout("timed out", request=request)

    with pytest.raises(OpenAIResponsesTimeoutError):
        asyncio.run(_run_service(handler, max_attempts=3))

    assert calls == 1


def test_openai_responses_service_connect_timeout_retries_then_raises() -> None:
    calls = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        raise httpx.ConnectTimeout("timed out", request=request)

    with pytest.raises(OpenAIResponsesTimeoutError):
        asyncio.run(_run_service(handler, max_attempts=3))

    assert calls == 3


def test_openai_responses_service_api_error_retries_then_raises() -> None:
    calls = 0

    def handler(_request: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(500, json={"error": {"message": "upstream unavailable"}})

    with pytest.raises(OpenAIResponsesAPIError) as exc_info:
        asyncio.run(_run_service(handler, max_attempts=2))

    assert calls == 2
    assert exc_info.value.status_code == 500
    assert str(exc_info.value) == "upstream unavailable"

from __future__ import annotations

import asyncio
import base64
import json
import logging
import os
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Optional
from uuid import uuid4

import httpx
from pydantic import ValidationError

from app.schemas.field_observation import (
    FIELD_OBSERVATION_RESPONSE_SCHEMA,
    CaptureMetadata,
    ConfidenceBreakdown,
    FieldObservation,
)
from app.services.observation_prompt import PROMPT_VERSION, build_field_observation_prompt


DEFAULT_RESPONSES_MODEL = "gpt-5.5"
DEFAULT_TIMEOUT_SECONDS = 45.0
DEFAULT_MAX_ATTEMPTS = 2
DEFAULT_MAX_OUTPUT_TOKENS = 2200
OPENAI_RESPONSES_URL = "https://api.openai.com/v1/responses"
TRANSIENT_STATUS_CODES = {408, 409, 429, 500, 502, 503, 504}
INSUFFICIENT_EVIDENCE_SUMMARY = "Insufficient evidence to make a field observation from this image."
DEFAULT_AI_DEBUG_DIR = "logs/ai_debug"
TRUTHY_ENV_VALUES = {"1", "true", "yes", "on"}
DEVELOPMENT_ENV_VALUES = {"development", "dev", "local", "test", "testing"}
PRODUCTION_ENV_VALUES = {"production", "prod"}
logger = logging.getLogger(__name__)
NON_OBSERVABLE_TEXT_VALUES = {
    "",
    "n/a",
    "na",
    "none",
    "null",
    "unknown",
    "not observable",
    "not observed",
    "not visible",
    "cannot determine",
    "cannot be determined",
    "indeterminate",
}
STAGE_HEADINGS = (
    "Visible observations:",
    "Image quality:",
    "Possible interpretation:",
    "Decision support:",
)
REQUIRED_SUMMARY_TERMS = (
    "grain visibility",
    "grain size",
    "grain shape",
    "crystal boundaries",
    "crystal habit",
    "reflective particles",
    "metallic luster",
    "fractures",
    "veins",
    "matrix",
    "dominant colors",
    "focus quality",
    "lighting quality",
    "overall image quality",
)
CERTAIN_IDENTIFICATION_PHRASES = (
    "identified as",
    "is quartz",
    "is pyrite",
    "is calcite",
    "is feldspar",
    "is mica",
    "are quartz",
    "are pyrite",
    "are calcite",
    "are feldspar",
    "are mica",
)


class OpenAIResponsesError(Exception):
    """Base error for the OpenAI Responses integration."""


class OpenAIResponsesConfigError(OpenAIResponsesError):
    """Raised when required OpenAI configuration is missing."""


class OpenAIResponsesTimeoutError(OpenAIResponsesError):
    """Raised when OpenAI does not respond before the configured timeout."""


class OpenAIResponsesAPIError(OpenAIResponsesError):
    """Raised when the OpenAI API returns an error response."""

    def __init__(
        self,
        message: str,
        status_code: Optional[int] = None,
        raw_response: Optional[dict[str, Any]] = None,
    ) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.raw_response = raw_response


class OpenAIResponsesMalformedError(OpenAIResponsesError):
    """Raised when OpenAI returns a response that is not valid FieldObservation JSON."""


class OpenAIResponsesService:
    def __init__(
        self,
        api_key: str,
        model: str = DEFAULT_RESPONSES_MODEL,
        timeout_seconds: float = DEFAULT_TIMEOUT_SECONDS,
        max_attempts: int = DEFAULT_MAX_ATTEMPTS,
        retry_delay_seconds: float = 0.5,
        http_client: Optional[httpx.AsyncClient] = None,
        ai_debug_enabled: bool = False,
        ai_debug_dir: Optional[str] = None,
    ) -> None:
        if not api_key:
            raise OpenAIResponsesConfigError("OPENAI_API_KEY is not configured")

        self.api_key = api_key
        self.model = model
        bounded_timeout = max(1.0, timeout_seconds)
        self.timeout = httpx.Timeout(
            timeout=bounded_timeout,
            connect=min(10.0, bounded_timeout),
            read=bounded_timeout,
            write=min(15.0, bounded_timeout),
            pool=min(10.0, bounded_timeout),
        )
        self.max_attempts = max(1, max_attempts)
        self.retry_delay_seconds = max(0.0, retry_delay_seconds)
        self.http_client = http_client
        self.ai_debug_enabled = ai_debug_enabled
        self.ai_debug_dir = Path(ai_debug_dir or DEFAULT_AI_DEBUG_DIR)

    @classmethod
    def from_environment(cls) -> "OpenAIResponsesService":
        api_key = os.environ.get("OPENAI_API_KEY")
        model = os.environ.get("OPENAI_RESPONSES_MODEL", DEFAULT_RESPONSES_MODEL)
        return cls(
            api_key=api_key or "",
            model=model,
            ai_debug_enabled=_ai_debug_enabled_from_environment(),
            ai_debug_dir=os.environ.get("AI_DEBUG_DIR", DEFAULT_AI_DEBUG_DIR),
        )

    async def analyze_field_observation(
        self,
        image_bytes: bytes,
        image_media_type: str,
        field_observation: FieldObservation,
        capture_metadata: Optional[CaptureMetadata] = None,
    ) -> FieldObservation:
        analysis_timestamp = datetime.now(timezone.utc)
        prompt = build_field_observation_prompt(field_observation, capture_metadata, analysis_timestamp)
        payload = self._build_payload(image_bytes, image_media_type, prompt)
        response_payload: Optional[dict[str, Any]] = None
        output_text: Optional[str] = None
        parsed_observation: Optional[FieldObservation] = None
        mapped_observation: Optional[FieldObservation] = None
        debug_error: Optional[str] = None

        try:
            response_payload = await self._send_with_retries(payload)
            output_text = self._extract_output_text(response_payload)
            parsed_observation = self._parse_field_observation(output_text)

            observation = parsed_observation.model_copy(
                update={
                    "observation_id": field_observation.observation_id,
                    "sample_id": field_observation.sample_id,
                    "image_id": field_observation.image_id,
                    "capture_mode": field_observation.capture_mode,
                    "human_notes": field_observation.human_notes,
                    "observer": field_observation.observer,
                    "created_at": field_observation.created_at,
                    "updated_at": analysis_timestamp,
                }
            )
            normalized_observation = self._normalize_low_signal_observation(observation, capture_metadata)
            if normalized_observation.ai_summary == INSUFFICIENT_EVIDENCE_SUMMARY:
                mapped_observation = normalized_observation
                return mapped_observation

            mapped_observation = self._normalize_observation_first_response(normalized_observation)
            return mapped_observation
        except OpenAIResponsesAPIError as exc:
            if response_payload is None:
                response_payload = exc.raw_response
            debug_error = f"{type(exc).__name__}: {exc}"
            raise
        except Exception as exc:
            debug_error = f"{type(exc).__name__}: {exc}"
            raise
        finally:
            self._write_ai_debug_trace(
                prompt=prompt,
                image_bytes=image_bytes,
                image_media_type=image_media_type,
                field_observation=field_observation,
                capture_metadata=capture_metadata,
                analysis_timestamp=analysis_timestamp,
                raw_response=response_payload,
                output_text=output_text,
                parsed_response=parsed_observation,
                mapped_response=mapped_observation,
                error=debug_error,
            )

    def _build_payload(self, image_bytes: bytes, image_media_type: str, prompt: str) -> dict[str, Any]:
        encoded_image = base64.b64encode(image_bytes).decode("ascii")
        image_url = f"data:{image_media_type};base64,{encoded_image}"

        return {
            "model": self.model,
            "max_output_tokens": DEFAULT_MAX_OUTPUT_TOKENS,
            "reasoning": {"effort": "low"},
            "input": [
                {
                    "role": "user",
                    "content": [
                        {"type": "input_text", "text": prompt},
                        {"type": "input_image", "image_url": image_url},
                    ],
                }
            ],
            "text": {
                "verbosity": "low",
                "format": {
                    "type": "json_schema",
                    "name": "geolens_field_observation",
                    "schema": FIELD_OBSERVATION_RESPONSE_SCHEMA,
                    "strict": True,
                }
            },
        }

    async def _send_with_retries(self, payload: dict[str, Any]) -> dict[str, Any]:
        if self.http_client is not None:
            return await self._send_with_client(self.http_client, payload)

        async with httpx.AsyncClient(timeout=self.timeout) as client:
            return await self._send_with_client(client, payload)

    async def _send_with_client(self, client: httpx.AsyncClient, payload: dict[str, Any]) -> dict[str, Any]:
        headers = {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }

        last_timeout: Optional[BaseException] = None
        for attempt in range(self.max_attempts):
            try:
                response = await client.post(OPENAI_RESPONSES_URL, headers=headers, json=payload, timeout=self.timeout)
            except httpx.ReadTimeout as exc:
                # A read timeout means the provider already spent the full
                # generation window. Replaying the same multimodal generation
                # makes one mobile request wait for multiple full timeouts.
                raise OpenAIResponsesTimeoutError("OpenAI Responses API request timed out") from exc
            except (httpx.ConnectTimeout, httpx.PoolTimeout, httpx.WriteTimeout) as exc:
                last_timeout = exc
                if attempt == self.max_attempts - 1:
                    break
                await self._sleep_before_retry(attempt)
                continue
            except httpx.HTTPError as exc:
                if attempt == self.max_attempts - 1:
                    raise OpenAIResponsesAPIError("OpenAI Responses API request failed") from exc
                await self._sleep_before_retry(attempt)
                continue

            if response.status_code >= 400:
                if response.status_code in TRANSIENT_STATUS_CODES and attempt < self.max_attempts - 1:
                    await self._sleep_before_retry(attempt)
                    continue
                error_payload = self._safe_response_json(response)
                raise OpenAIResponsesAPIError(
                    self._api_error_message(response, error_payload),
                    status_code=response.status_code,
                    raw_response=error_payload,
                )

            try:
                response_payload = response.json()
            except ValueError as exc:
                raise OpenAIResponsesMalformedError("OpenAI response body was not valid JSON") from exc

            if not isinstance(response_payload, dict):
                raise OpenAIResponsesMalformedError("OpenAI response body was not a JSON object")

            return response_payload

        raise OpenAIResponsesTimeoutError("OpenAI Responses API request timed out") from last_timeout

    async def _sleep_before_retry(self, attempt: int) -> None:
        if self.retry_delay_seconds == 0:
            return
        await asyncio.sleep(self.retry_delay_seconds * (2**attempt))

    def _extract_output_text(self, response_payload: dict[str, Any]) -> str:
        output_text = response_payload.get("output_text")
        if isinstance(output_text, str) and output_text.strip():
            return output_text

        output = response_payload.get("output")
        if isinstance(output, list):
            for item in output:
                if not isinstance(item, dict):
                    continue
                content = item.get("content")
                if not isinstance(content, list):
                    continue
                for content_item in content:
                    if not isinstance(content_item, dict):
                        continue
                    text = content_item.get("text")
                    if content_item.get("type") == "output_text" and isinstance(text, str) and text.strip():
                        return text

        raise OpenAIResponsesMalformedError("OpenAI response did not contain output_text")

    def _parse_field_observation(self, output_text: str) -> FieldObservation:
        try:
            payload = json.loads(output_text)
        except json.JSONDecodeError as exc:
            raise OpenAIResponsesMalformedError("OpenAI output_text was not valid JSON") from exc

        if not isinstance(payload, dict):
            raise OpenAIResponsesMalformedError("OpenAI output_text was not a JSON object")

        try:
            return FieldObservation.model_validate(payload)
        except ValidationError as exc:
            raise OpenAIResponsesMalformedError("OpenAI output_text did not match FieldObservation") from exc

    def _write_ai_debug_trace(
        self,
        *,
        prompt: str,
        image_bytes: bytes,
        image_media_type: str,
        field_observation: FieldObservation,
        capture_metadata: Optional[CaptureMetadata],
        analysis_timestamp: datetime,
        raw_response: Optional[dict[str, Any]],
        output_text: Optional[str],
        parsed_response: Optional[FieldObservation],
        mapped_response: Optional[FieldObservation],
        error: Optional[str],
    ) -> None:
        if not self.ai_debug_enabled or raw_response is None:
            return

        trace = {
            "debugVersion": 1,
            "promptVersion": PROMPT_VERSION,
            "createdAt": datetime.now(timezone.utc).isoformat(),
            "analysisTimestamp": analysis_timestamp.isoformat(),
            "model": self.model,
            "prompt": prompt,
            "imageMetadata": {
                "mediaType": image_media_type,
                "byteCount": len(image_bytes),
                "captureMetadata": _model_dump(capture_metadata),
                "fieldObservation": {
                    "observationID": str(field_observation.observation_id),
                    "imageID": str(field_observation.image_id),
                    "sampleID": str(field_observation.sample_id) if field_observation.sample_id else None,
                    "captureMode": field_observation.capture_mode.value,
                    "observer": field_observation.observer,
                    "createdAt": field_observation.created_at.isoformat(),
                },
            },
            "rawResponse": raw_response,
            "outputText": output_text,
            "parsedResponse": _model_dump(parsed_response),
            "mappedResponse": _model_dump(mapped_response),
            "error": error,
        }

        try:
            self.ai_debug_dir.mkdir(parents=True, exist_ok=True)
            filename = f"{analysis_timestamp.strftime('%Y%m%dT%H%M%S%fZ')}-{uuid4().hex}.json"
            path = self.ai_debug_dir / filename
            path.write_text(json.dumps(trace, indent=2, sort_keys=True), encoding="utf-8")
            logger.debug("GeoLens AI debug trace saved to %s", path)
            logger.debug("GeoLens AI raw OpenAI response: %s", json.dumps(raw_response, sort_keys=True))
        except OSError as exc:
            logger.warning("Could not write GeoLens AI debug trace: %s", exc)

    def _normalize_low_signal_observation(
        self,
        observation: FieldObservation,
        capture_metadata: Optional[CaptureMetadata],
    ) -> FieldObservation:
        summary = self._combined_observation_text(observation).lower()
        has_reported_evidence = bool(self._observation_evidence_phrases(observation)) or self._summary_has_visible_observation(
            observation.ai_summary
        )
        unusable_content = any(
            phrase in summary
            for phrase in [
                "not geological",
                "non-geological",
                "not a geological",
                "not a rock",
                "blocked",
                "obstructed",
            ]
        )
        unusable_quality = any(
            phrase in summary
            for phrase in [
                "too blurry",
                "too dark",
                "overexposed",
                "severe blur",
                "severely blurry",
                "severely out of focus",
                "unusable image",
            ]
        )
        low_detail_without_evidence = any(
            phrase in summary
            for phrase in [
                "insufficient evidence",
                "low signal",
                "low-signal",
                "out of focus",
                "poor focus",
                "focus quality: poor",
                "focusquality: poor",
                "poor lighting",
                "lighting quality: poor",
                "lightingquality: poor",
                "overall image quality: poor",
                "overallimagequality: poor",
            ]
        )

        if unusable_content or unusable_quality or (low_detail_without_evidence and not has_reported_evidence):
            return observation.model_copy(update=self._insufficient_evidence_update(capture_metadata))

        return observation

    def _normalize_observation_first_response(self, observation: FieldObservation) -> FieldObservation:
        evidence = self._observation_evidence_phrases(observation)
        update: dict[str, Any] = {}
        structured_reasoning = self._has_structured_reasoning(observation)
        direct_observations = self._direct_observation_points(observation.key_observations)
        has_reported_evidence = (
            bool(evidence)
            or bool(direct_observations)
            or self._summary_has_visible_observation(observation.ai_summary)
        )

        if structured_reasoning:
            if direct_observations != observation.key_observations:
                update["key_observations"] = direct_observations
            if not direct_observations and evidence:
                update["key_observations"] = [self._sentence_case(point) for point in evidence[:6]]
            if not observation.supporting_evidence and evidence:
                update["supporting_evidence"] = [
                    f"{self._sentence_case(point)} supports the tentative interpretation."
                    for point in evidence[:4]
                ]
            if (
                not self._is_observable_text(observation.ai_summary)
                or self._is_decision_first_text(observation.ai_summary)
                or self._contains_certain_identification(observation.ai_summary)
            ):
                update["ai_summary"] = self._structured_field_note_summary(
                    observation,
                    direct_observations or [self._sentence_case(point) for point in evidence],
                )
            if observation.confidence is None and observation.confidence_breakdown is not None:
                values = [
                    observation.confidence_breakdown.observation_confidence,
                    observation.confidence_breakdown.interpretation_confidence,
                    observation.confidence_breakdown.mineral_identification_confidence,
                    observation.confidence_breakdown.economic_assessment_confidence,
                ]
                reported_values = [value for value in values if value is not None]
                if reported_values:
                    update["confidence"] = sum(reported_values) / len(reported_values)
        elif self._summary_needs_quality_rewrite(observation.ai_summary):
            # Preserve compatibility with pre-v1 responses that encoded all stages in aiSummary.
            update["ai_summary"] = self._four_stage_observation_summary(observation, evidence)

        if (
            self._is_decision_first_text(observation.recommended_action)
            or not self._recommendation_references_observation(observation.recommended_action)
        ):
            if structured_reasoning and observation.recommended_next_steps:
                update["recommended_action"] = observation.recommended_next_steps[0]
            else:
                update["recommended_action"] = self._observation_based_recommendation(observation, evidence)

        if not has_reported_evidence:
            update["should_keep_sample"] = False
            if observation.confidence is not None:
                update["confidence"] = min(observation.confidence, 0.35)

        if not update:
            return observation

        return observation.model_copy(update=update)

    def _combined_observation_text(self, observation: FieldObservation) -> str:
        text_parts = [
            observation.weathering_level,
            observation.moisture,
            observation.surface_condition,
            observation.texture,
            observation.grain_visibility,
            observation.grain_size,
            observation.sorting,
            observation.roundness,
            observation.ai_summary,
            observation.recommended_action,
            *observation.dominant_colors,
            *observation.key_observations,
            *observation.limitations,
        ]
        return " ".join(value for value in text_parts if value)

    def _has_structured_reasoning(self, observation: FieldObservation) -> bool:
        return any(
            [
                observation.key_observations,
                observation.geological_reasoning,
                observation.ai_interpretation,
                observation.supporting_evidence,
                observation.limitations,
                observation.alternative_hypotheses,
                observation.recommended_next_steps,
                observation.confidence_breakdown is not None,
            ]
        )

    def _direct_observation_points(self, values: list[str]) -> list[str]:
        inferential_phrases = (
            "may indicate",
            "might indicate",
            "could indicate",
            "suggests",
            "suggesting",
            "consistent with",
            "interpreted as",
            "mineralization",
            "deposit type",
            "economic potential",
            "ore grade",
            "worth saving",
            "keep sample",
            "follow-up candidate",
        )
        points: list[str] = []
        seen: set[str] = set()
        for value in values:
            point = value.strip()
            normalized = point.lower()
            if not point or any(phrase in normalized for phrase in inferential_phrases):
                continue
            if normalized in seen:
                continue
            seen.add(normalized)
            points.append(point)
        return points

    def _structured_field_note_summary(
        self,
        observation: FieldObservation,
        direct_observations: list[str],
    ) -> str:
        observation_text = direct_observations[0] if direct_observations else "Visible features are limited"
        interpretation = next(
            (
                value.strip()
                for value in observation.ai_interpretation
                if value.strip() and not self._contains_certain_identification(value)
            ),
            None,
        )
        if interpretation:
            return f"{observation_text.rstrip('.')}. {interpretation.rstrip('.')}."
        return f"{observation_text.rstrip('.')}; mineral identity and geological significance remain tentative."

    def _sentence_case(self, value: str) -> str:
        cleaned = value.strip().rstrip(".")
        if not cleaned:
            return cleaned
        return cleaned[0].upper() + cleaned[1:] + "."

    def _is_observable_text(self, value: Optional[str]) -> bool:
        if value is None:
            return False

        normalized = value.strip().lower()
        if normalized in NON_OBSERVABLE_TEXT_VALUES:
            return False

        return "not observable" not in normalized and "cannot determine" not in normalized

    def _is_decision_first_text(self, value: Optional[str]) -> bool:
        if not self._is_observable_text(value):
            return True

        normalized = value.lower()
        decision_first_phrases = [
            "enough context",
            "sufficient context",
            "keep sample",
            "save sample",
            "save this sample",
            "worth saving",
            "field-screening candidate",
            "follow-up candidate",
            "useful field material",
        ]
        if any(phrase in normalized for phrase in decision_first_phrases):
            return True

        observation_terms = [
            "grain",
            "crystal",
            "reflective",
            "metallic",
            "luster",
            "fracture",
            "vein",
            "texture",
            "color",
            "weather",
            "surface",
            "focus",
            "lighting",
            "visible",
            "observable",
        ]
        return not any(term in normalized for term in observation_terms)

    def _summary_needs_quality_rewrite(self, value: Optional[str]) -> bool:
        return (
            self._is_decision_first_text(value)
            or not self._is_four_stage_text(value)
            or not self._mentions_required_summary_terms(value)
            or self._contains_certain_identification(value)
        )

    def _is_four_stage_text(self, value: Optional[str]) -> bool:
        if not self._is_observable_text(value):
            return False

        normalized = value.lower()
        positions: list[int] = []
        for heading in STAGE_HEADINGS:
            position = normalized.find(heading.lower())
            if position < 0:
                return False
            positions.append(position)

        return positions == sorted(positions)

    def _mentions_required_summary_terms(self, value: Optional[str]) -> bool:
        if not self._is_observable_text(value):
            return False

        normalized = value.lower()
        return all(term in normalized for term in REQUIRED_SUMMARY_TERMS)

    def _contains_certain_identification(self, value: Optional[str]) -> bool:
        if not value:
            return False

        normalized = value.lower()
        return any(phrase in normalized for phrase in CERTAIN_IDENTIFICATION_PHRASES)

    def _recommendation_references_observation(self, value: Optional[str]) -> bool:
        if not self._is_observable_text(value):
            return False

        normalized = value.lower()
        observation_terms = [
            "grain",
            "crystal",
            "reflective",
            "metallic",
            "luster",
            "fracture",
            "vein",
            "matrix",
            "texture",
            "color",
            "focus",
            "lighting",
            "visible",
            "observable",
            "not reported",
        ]
        return any(term in normalized for term in observation_terms)

    def _summary_has_visible_observation(self, value: Optional[str]) -> bool:
        if not self._is_observable_text(value):
            return False

        normalized = value.lower()
        visual_terms = [
            "grain",
            "crystal",
            "reflective",
            "metallic",
            "luster",
            "fracture",
            "vein",
            "matrix",
            "texture",
            "color",
            "visible",
            "observed",
        ]
        generic_terms = [
            "enough context",
            "sufficient context",
            "keep sample",
            "save sample",
            "field-screening candidate",
            "useful field material",
        ]
        return any(term in normalized for term in visual_terms) and not any(
            term in normalized for term in generic_terms
        )

    def _observation_evidence_phrases(self, observation: FieldObservation) -> list[str]:
        evidence: list[str] = []

        self._append_text_evidence(evidence, "grain visibility", observation.grain_visibility)
        self._append_text_evidence(evidence, "grain size", observation.grain_size)
        self._append_text_evidence(evidence, "grain shape", observation.roundness)
        self._append_text_evidence(evidence, "crystal habit", self._crystal_habit_value(observation))
        self._append_text_evidence(evidence, "texture", observation.texture)
        self._append_text_evidence(evidence, "weathering", observation.weathering_level)
        self._append_text_evidence(evidence, "surface", observation.surface_condition)
        self._append_text_evidence(evidence, "matrix", self._matrix_value(observation))

        if any(self._is_observable_text(color) for color in observation.dominant_colors):
            colors = ", ".join(color for color in observation.dominant_colors if self._is_observable_text(color))
            evidence.append(f"dominant colors: {colors}")

        self._append_flag_evidence(evidence, "reflective particles", observation.reflective_particles)
        self._append_metallic_luster_evidence(evidence, observation.reflective_particles)
        self._append_flag_evidence(evidence, "fractures", observation.fractures_visible)
        self._append_flag_evidence(evidence, "veins", observation.veins_visible)
        self._append_flag_evidence(evidence, "crystal boundaries", observation.crystal_boundaries_visible)

        return evidence

    def _append_text_evidence(self, evidence: list[str], label: str, value: Optional[str]) -> None:
        if self._is_observable_text(value):
            evidence.append(f"{label}: {value}")

    def _append_flag_evidence(self, evidence: list[str], label: str, value: Optional[bool]) -> None:
        if value is None:
            return

        evidence.append(f"{label} {'visible' if value else 'not visible'}")

    def _append_metallic_luster_evidence(self, evidence: list[str], reflective_particles: Optional[bool]) -> None:
        if reflective_particles is None:
            return

        if reflective_particles:
            evidence.append("metallic luster may be present where reflective particles are visible")
        else:
            evidence.append("metallic luster not visible")

    def _four_stage_observation_summary(self, observation: FieldObservation, evidence: list[str]) -> str:
        return "\n".join(
            [
                f"Visible observations: {self._visible_observations_stage(observation)}",
                f"Image quality: {self._image_quality_stage(observation, evidence)}",
                f"Possible interpretation: {self._possible_interpretation_stage(observation, evidence)}",
                f"Decision support: {self._decision_support_stage(observation, evidence)}",
            ]
        )

    def _visible_observations_stage(self, observation: FieldObservation) -> str:
        details = [
            f"grain visibility {self._observable_value(observation.grain_visibility)}",
            f"grain size {self._observable_value(observation.grain_size)}",
            f"grain shape {self._observable_value(observation.roundness)}",
            self._flag_value("crystal boundaries", observation.crystal_boundaries_visible),
            f"crystal habit {self._observable_value(self._crystal_habit_value(observation))}",
            self._flag_value("reflective particles", observation.reflective_particles),
            self._metallic_luster_value(observation.reflective_particles),
            self._flag_value("fractures", observation.fractures_visible),
            self._flag_value("veins", observation.veins_visible),
            f"matrix {self._observable_value(self._matrix_value(observation))}",
            f"dominant colors {self._dominant_colors_value(observation)}",
        ]
        return "; ".join(details) + "."

    def _image_quality_stage(self, observation: FieldObservation, evidence: list[str]) -> str:
        source_text = self._combined_observation_text(observation)
        focus_quality = self._quality_statement(
            source_text,
            "focus quality",
            ["focus quality", "focusquality", "focus", "sharp", "blur", "blurry"],
            "not separately reported",
        )
        lighting_quality = self._quality_statement(
            source_text,
            "lighting quality",
            ["lighting quality", "lightingquality", "lighting", "illumination", "overexposed", "glare"],
            "not separately reported",
        )
        overall_quality_default = "supports the listed observations" if evidence else "limited by missing visible observations"
        overall_image_quality = self._quality_statement(
            source_text,
            "overall image quality",
            ["overall image quality", "overallimagequality", "image quality", "usable", "unusable"],
            overall_quality_default,
        )
        return f"{focus_quality}; {lighting_quality}; {overall_image_quality}."

    def _possible_interpretation_stage(self, observation: FieldObservation, evidence: list[str]) -> str:
        if not evidence:
            return "We cannot distinguish possible material types because no specific visible observations were reported."

        if observation.reflective_particles is True:
            return (
                "The visible reflective particles are consistent with a crystalline or mineral-bearing surface and "
                "may represent metallic or opaque phases; we cannot distinguish mineral species from this image alone."
            )

        if observation.crystal_boundaries_visible is True:
            return (
                "The visible crystal boundaries are consistent with crystalline material; we cannot distinguish "
                "possible mineral species from this image alone."
            )

        return (
            "The reported texture, colors, and grain observations are consistent with a geological sample surface, "
            "but we cannot distinguish mineral species from this image alone."
        )

    def _decision_support_stage(self, observation: FieldObservation, evidence: list[str]) -> str:
        if not evidence:
            return self._no_evidence_recommendation(observation)

        evidence_sentence = self._visible_evidence_sentence(evidence[:3])
        if observation.capture_mode.value == "microscope":
            return f"{evidence_sentence} Additional microscope images at different focus depths are recommended."

        if observation.should_keep_sample is False:
            return f"{evidence_sentence} Retake with sharper focus, even lighting, or more visible scale before saving."

        return f"{evidence_sentence} Follow-up sampling is recommended for field validation."

    def _observation_based_recommendation(self, observation: FieldObservation, evidence: list[str]) -> str:
        if not evidence:
            return self._no_evidence_recommendation(observation)

        evidence_sentence = self._visible_evidence_sentence(evidence[:3])
        if observation.should_keep_sample is False:
            return f"{evidence_sentence} Retake before saving if these observations are not clear enough."

        if observation.capture_mode.value == "microscope":
            return f"{evidence_sentence} Additional microscope images at different focus depths are recommended."

        return f"{evidence_sentence} Follow-up sampling is recommended for field validation."

    def _visible_evidence_sentence(self, evidence: list[str]) -> str:
        return f"Visible observations include {'; '.join(evidence)}."

    def _no_evidence_recommendation(self, observation: FieldObservation) -> str:
        action = (
            "No specific grain visibility, grain size, grain shape, crystal-boundary, reflective-particle, "
            "metallic-luster, fracture, vein, matrix, dominant-color, focus-quality, or lighting-quality "
            "observations were reported."
        )
        if observation.capture_mode.value == "microscope":
            return f"{action} Additional microscope images at different focus depths are recommended before a keep decision."

        return f"{action} Retake with sharp focus, even lighting, and visible scale before a keep decision."

    def _observable_value(self, value: Optional[str]) -> str:
        return value if self._is_observable_text(value) else "not observable"

    def _flag_value(self, label: str, value: Optional[bool]) -> str:
        if value is None:
            return f"{label} not observable"

        return f"{label} {'visible' if value else 'not visible'}"

    def _dominant_colors_value(self, observation: FieldObservation) -> str:
        colors = [color for color in observation.dominant_colors if self._is_observable_text(color)]
        return ", ".join(colors) if colors else "not observable"

    def _metallic_luster_value(self, reflective_particles: Optional[bool]) -> str:
        if reflective_particles is None:
            return "metallic luster not observable"

        if reflective_particles:
            return "metallic luster may be present where reflective particles are visible"

        return "metallic luster not visible"

    def _crystal_habit_value(self, observation: FieldObservation) -> Optional[str]:
        if not self._is_observable_text(observation.roundness):
            return None

        normalized = observation.roundness.lower()
        habit_terms = [
            "euhedral",
            "subhedral",
            "anhedral",
            "tabular",
            "prismatic",
            "acicular",
            "bladed",
            "platy",
            "massive",
        ]
        if any(term in normalized for term in habit_terms):
            return observation.roundness

        return None

    def _matrix_value(self, observation: FieldObservation) -> Optional[str]:
        for value in [observation.texture, observation.surface_condition]:
            if self._is_observable_text(value) and "matrix" in value.lower():
                return value

        return None

    def _quality_statement(
        self,
        source_text: str,
        label: str,
        terms: list[str],
        default_value: str,
    ) -> str:
        sentence = self._sentence_containing(source_text, terms)
        if sentence:
            cleaned_sentence = re.sub(
                r"(?i)^(focusquality|focus quality|lightingquality|lighting quality|overallimagequality|overall image quality)\s*:\s*",
                "",
                sentence,
            )
            return f"{label}: {cleaned_sentence}"

        return f"{label}: {default_value}"

    def _sentence_containing(self, text: str, terms: list[str]) -> Optional[str]:
        for sentence in re.split(r"(?<=[.!?])\s+|[;\n]", text):
            normalized = sentence.strip().lower()
            if normalized and any(term in normalized for term in terms):
                return sentence.strip().rstrip(".")

        return None

    def _insufficient_evidence_update(self, capture_metadata: Optional[CaptureMetadata]) -> dict[str, Any]:
        action = "Retake with sharp focus, even lighting, and visible scale."
        if capture_metadata and capture_metadata.capture_mode.value == "microscope":
            action = "Retake at 200x with sharp focus, even lighting, and visible scale."

        return {
            "weathering_level": None,
            "moisture": None,
            "surface_condition": None,
            "texture": None,
            "grain_visibility": None,
            "grain_size": None,
            "sorting": None,
            "roundness": None,
            "dominant_colors": [],
            "reflective_particles": None,
            "fractures_visible": None,
            "veins_visible": None,
            "crystal_boundaries_visible": None,
            "key_observations": [],
            "geological_reasoning": [],
            "ai_interpretation": [],
            "supporting_evidence": [],
            "limitations": [
                "The image is unusable for geological observation because capture quality prevents reliable visible-feature assessment."
            ],
            "alternative_hypotheses": [],
            "confidence_breakdown": ConfidenceBreakdown(
                observationConfidence=0.1,
                interpretationConfidence=0.05,
                mineralIdentificationConfidence=0.0,
                economicAssessmentConfidence=0.0,
            ),
            "recommended_next_steps": [action],
            "ai_summary": INSUFFICIENT_EVIDENCE_SUMMARY,
            "confidence": 0.1,
            "recommended_action": action,
            "should_keep_sample": False,
        }

    def _safe_response_json(self, response: httpx.Response) -> Optional[dict[str, Any]]:
        try:
            payload = response.json()
        except ValueError:
            return None

        return payload if isinstance(payload, dict) else None

    def _api_error_message(self, response: httpx.Response, payload: Optional[dict[str, Any]] = None) -> str:
        payload = payload if payload is not None else self._safe_response_json(response)
        if payload is None:
            return f"OpenAI Responses API returned HTTP {response.status_code}"

        error = payload.get("error")
        if isinstance(error, dict) and isinstance(error.get("message"), str):
            return error["message"]

        return f"OpenAI Responses API returned HTTP {response.status_code}"


def _model_dump(value: Optional[Any]) -> Optional[dict[str, Any]]:
    if value is None:
        return None

    return value.model_dump(mode="json", by_alias=True)


def _ai_debug_enabled_from_environment() -> bool:
    if not _env_truthy("AI_DEBUG"):
        return False

    environment_name = (
        os.environ.get("APP_ENV")
        or os.environ.get("ENVIRONMENT")
        or os.environ.get("FASTAPI_ENV")
        or "development"
    ).strip().lower()

    if environment_name in PRODUCTION_ENV_VALUES:
        return False

    return environment_name in DEVELOPMENT_ENV_VALUES


def _env_truthy(name: str) -> bool:
    return os.environ.get(name, "").strip().lower() in TRUTHY_ENV_VALUES

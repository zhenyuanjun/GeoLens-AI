from __future__ import annotations

from typing import Optional, TypeVar

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from pydantic import BaseModel, ValidationError

from app.api.openapi_responses import OK_RESPONSE, VALIDATION_ERROR_RESPONSE, bad_request_response, domain_error_response
from app.schemas.field_observation import CaptureMetadata, FieldObservation
from app.services.openai_responses_service import (
    OpenAIResponsesAPIError,
    OpenAIResponsesConfigError,
    OpenAIResponsesMalformedError,
    OpenAIResponsesService,
    OpenAIResponsesTimeoutError,
)

router = APIRouter(tags=["analysis"])

ModelT = TypeVar("ModelT", bound=BaseModel)


def get_openai_responses_service() -> OpenAIResponsesService:
    try:
        return OpenAIResponsesService.from_environment()
    except OpenAIResponsesConfigError as exc:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(exc)) from exc


@router.post(
    "/analysis/field-observation",
    response_model=FieldObservation,
    responses={
        **OK_RESPONSE,
        **bad_request_response("Image upload must not be empty"),
        415: domain_error_response("Unsupported media type", ["Uploaded file must be an image"]),
        502: domain_error_response(
            "AI provider error",
            [
                "OpenAI Responses API returned an error",
                "OpenAI response could not be parsed as FieldObservation",
            ],
        ),
        504: domain_error_response("AI provider timeout", ["OpenAI Responses API request timed out"]),
        **VALIDATION_ERROR_RESPONSE,
    },
)
async def analyze_field_observation(
    image: UploadFile = File(...),
    field_observation: Optional[str] = Form(default=None),
    capture_metadata: Optional[str] = Form(default=None),
    service: OpenAIResponsesService = Depends(get_openai_responses_service),
) -> FieldObservation:
    if not image.content_type or not image.content_type.startswith("image/"):
        raise HTTPException(status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE, detail="Uploaded file must be an image")

    image_bytes = await image.read()
    if not image_bytes:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Image upload must not be empty")

    parsed_observation = _parse_optional_form_json(field_observation, FieldObservation, "field_observation")
    parsed_metadata = _parse_optional_form_json(capture_metadata, CaptureMetadata, "capture_metadata")

    if parsed_observation and parsed_metadata and parsed_observation.capture_mode != parsed_metadata.capture_mode:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="capture_metadata.captureMode must match field_observation.captureMode",
        )

    observation = parsed_observation or FieldObservation.initial(capture_metadata=parsed_metadata)

    try:
        return await service.analyze_field_observation(
            image_bytes=image_bytes,
            image_media_type=image.content_type,
            field_observation=observation,
            capture_metadata=parsed_metadata,
        )
    except OpenAIResponsesTimeoutError as exc:
        raise HTTPException(status_code=status.HTTP_504_GATEWAY_TIMEOUT, detail=str(exc)) from exc
    except OpenAIResponsesMalformedError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="OpenAI response could not be parsed as FieldObservation",
        ) from exc
    except OpenAIResponsesAPIError as exc:
        raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail=str(exc)) from exc


def _parse_optional_form_json(raw_value: Optional[str], model_cls: type[ModelT], field_name: str) -> Optional[ModelT]:
    if raw_value is None or raw_value.strip() == "":
        return None

    try:
        return model_cls.model_validate_json(raw_value)
    except ValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Invalid {field_name} JSON",
        ) from exc

from __future__ import annotations

from typing import Optional, TypeVar

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from pydantic import BaseModel, ValidationError
from sqlalchemy.orm import Session

from app.api.auth import get_current_user
from app.api.openapi_responses import OK_RESPONSE, VALIDATION_ERROR_RESPONSE, bad_request_response, domain_error_response
from app.db.session import get_db
from app.models import User
from app.schemas.field_observation import CaptureMetadata, FieldObservation
from app.services.image_upload_validation import (
    ImageTooLargeError,
    UnsupportedImageError,
    validate_image_upload,
)
from app.services.openai_responses_service import (
    OpenAIResponsesAPIError,
    OpenAIResponsesConfigError,
    OpenAIResponsesMalformedError,
    OpenAIResponsesService,
    OpenAIResponsesTimeoutError,
)
from app.services.usage_limits import UsageQuotaExceededError, enforce_ai_quota, record_ai_usage

router = APIRouter(tags=["analysis"])

ModelT = TypeVar("ModelT", bound=BaseModel)


def get_openai_responses_service() -> OpenAIResponsesService:
    try:
        return OpenAIResponsesService.from_environment()
    except OpenAIResponsesConfigError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Analysis service is temporarily unavailable. Try again later.",
        ) from exc


@router.post(
    "/analysis/field-observation",
    response_model=FieldObservation,
    responses={
        **OK_RESPONSE,
        **bad_request_response("Image upload must not be empty"),
        413: domain_error_response("Image too large", ["Image must be 15 MB or smaller"]),
        415: domain_error_response("Unsupported media type", ["Uploaded file must be JPEG, PNG, or HEIC"]),
        429: domain_error_response("Monthly AI quota exceeded", ["Monthly AI analysis quota exceeded"]),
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
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    service: OpenAIResponsesService = Depends(get_openai_responses_service),
) -> FieldObservation:
    image_bytes = await image.read()
    if not image_bytes:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Image upload must not be empty")

    try:
        validate_image_upload(image_bytes, image.content_type)
    except UnsupportedImageError as exc:
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="Uploaded file must be JPEG, PNG, or HEIC",
        ) from exc
    except ImageTooLargeError as exc:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="Image must be 15 MB or smaller",
        ) from exc

    parsed_observation = _parse_optional_form_json(field_observation, FieldObservation, "field_observation")
    parsed_metadata = _parse_optional_form_json(capture_metadata, CaptureMetadata, "capture_metadata")

    if parsed_observation and parsed_metadata and parsed_observation.capture_mode != parsed_metadata.capture_mode:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="capture_metadata.captureMode must match field_observation.captureMode",
        )

    observation = parsed_observation or FieldObservation.initial(capture_metadata=parsed_metadata)

    try:
        enforce_ai_quota(db, current_user)
    except UsageQuotaExceededError as exc:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail={
                "message": "Monthly AI analysis quota exceeded",
                "planCode": exc.summary.plan.code,
                "monthlyAIQuota": exc.summary.quota,
                "currentMonthUsage": exc.summary.used,
                "remainingQuota": exc.summary.remaining,
                "periodStart": exc.summary.period_start.isoformat(),
            },
        ) from exc

    try:
        result = await service.analyze_field_observation(
            image_bytes=image_bytes,
            image_media_type=image.content_type,
            field_observation=observation,
            capture_metadata=parsed_metadata,
        )
        record_ai_usage(db, current_user)
        return result
    except OpenAIResponsesTimeoutError as exc:
        raise HTTPException(
            status_code=status.HTTP_504_GATEWAY_TIMEOUT,
            detail="Analysis took too long. Try again.",
        ) from exc
    except OpenAIResponsesMalformedError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Analysis returned an unreadable result. Try again.",
        ) from exc
    except OpenAIResponsesAPIError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Analysis service is temporarily unavailable. Try again later.",
        ) from exc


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

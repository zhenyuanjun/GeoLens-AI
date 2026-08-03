from __future__ import annotations

from fastapi import APIRouter
from pydantic import BaseModel, ConfigDict, Field

from app.core.config import get_settings

router = APIRouter(tags=["config"])


class AppConfigResponse(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    billing_enabled: bool = Field(alias="billingEnabled")
    environment: str


@router.get("/config", response_model=AppConfigResponse)
def read_app_config() -> AppConfigResponse:
    settings = get_settings()
    return AppConfigResponse(
        billingEnabled=settings.billing_enabled,
        environment=settings.billing_environment,
    )

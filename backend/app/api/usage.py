from __future__ import annotations

from datetime import datetime

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy.orm import Session

from app.api.auth import get_current_user
from app.core.config import get_settings
from app.db.session import get_db
from app.models import User
from app.services.usage_limits import get_usage_summary

router = APIRouter(prefix="/usage", tags=["usage"])


class PlanUsageResponse(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    plan_code: str = Field(alias="planCode")
    plan_name: str = Field(alias="planName")
    monthly_ai_quota: int = Field(alias="monthlyAIQuota")
    current_month_usage: int = Field(alias="currentMonthUsage")
    remaining_quota: int = Field(alias="remainingQuota")
    period_start: datetime = Field(alias="periodStart")
    unlimited_access: bool = Field(alias="unlimitedAccess")
    billing_enabled: bool = Field(alias="billingEnabled")
    is_internal_tester: bool = Field(alias="isInternalTester")


@router.get("/me", response_model=PlanUsageResponse)
def read_my_usage(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> PlanUsageResponse:
    summary = get_usage_summary(db, current_user)
    settings = get_settings()
    return PlanUsageResponse(
        planCode=summary.plan.code,
        planName=summary.plan.name,
        monthlyAIQuota=summary.quota,
        currentMonthUsage=summary.used,
        remainingQuota=summary.remaining,
        periodStart=summary.period_start,
        unlimitedAccess=summary.unlimited_access,
        billingEnabled=settings.billing_enabled,
        isInternalTester=current_user.is_internal_tester,
    )

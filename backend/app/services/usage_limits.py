from __future__ import annotations

import uuid
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models import Plan, Subscription, UsageRecord, User


AI_ANALYSIS_FEATURE = "ai_field_observation"
DEFAULT_PLAN_CODE = "free"
DEFAULT_PLAN_NAME = "Free"
DEFAULT_MONTHLY_AI_QUOTA = 25
ANONYMOUS_AUTH_PROVIDER = "anonymous"
ANONYMOUS_AUTH_SUBJECT = "anonymous"


@dataclass(frozen=True)
class UsageSummary:
    plan: Plan
    used: int
    quota: int
    remaining: int
    period_start: datetime
    unlimited_access: bool = False


class UsageQuotaExceededError(Exception):
    def __init__(self, summary: UsageSummary) -> None:
        super().__init__("Monthly AI analysis quota exceeded")
        self.summary = summary


def month_start(moment: Optional[datetime] = None) -> datetime:
    value = moment or datetime.now(timezone.utc)
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc).replace(day=1, hour=0, minute=0, second=0, microsecond=0)


def get_or_create_default_plan(db: Session) -> Plan:
    plan = db.scalar(select(Plan).where(Plan.code == DEFAULT_PLAN_CODE))
    if plan is not None:
        return plan

    plan = Plan(code=DEFAULT_PLAN_CODE, name=DEFAULT_PLAN_NAME, monthly_ai_quota=DEFAULT_MONTHLY_AI_QUOTA)
    db.add(plan)
    db.flush()
    return plan


def get_or_create_anonymous_user(db: Session) -> User:
    user = db.scalar(
        select(User).where(
            User.auth_provider == ANONYMOUS_AUTH_PROVIDER,
            User.auth_subject == ANONYMOUS_AUTH_SUBJECT,
        )
    )
    if user is not None:
        ensure_active_subscription(db, user)
        return user

    user = User(
        name="Anonymous GeoLens User",
        email="anonymous@geolens.local",
        auth_provider=ANONYMOUS_AUTH_PROVIDER,
        auth_subject=ANONYMOUS_AUTH_SUBJECT,
        company_name=None,
        role="geologist",
    )
    db.add(user)
    db.flush()
    ensure_active_subscription(db, user)
    return user


def get_or_create_apple_user(db: Session, *, subject: str, email: Optional[str], name: Optional[str]) -> User:
    clean_subject = subject.strip()
    if not clean_subject:
        raise ValueError("Apple subject is required")

    user = db.scalar(select(User).where(User.auth_provider == "apple", User.auth_subject == clean_subject))
    if user is None:
        fallback_email = f"apple-{uuid.uuid5(uuid.NAMESPACE_URL, clean_subject).hex}@geolens.local"
        user = User(
            name=(name or "GeoLens User").strip() or "GeoLens User",
            email=(email or fallback_email).strip(),
            auth_provider="apple",
            auth_subject=clean_subject,
            company_name=None,
            role="geologist",
        )
        db.add(user)
        db.flush()

    ensure_active_subscription(db, user)
    return user


def ensure_active_subscription(db: Session, user: User) -> Subscription:
    subscription = db.scalar(
        select(Subscription)
        .where(Subscription.user_id == user.id, Subscription.status == "active")
        .order_by(Subscription.starts_at.desc())
    )
    if subscription is not None:
        return subscription

    subscription = Subscription(user_id=user.id, plan_id=get_or_create_default_plan(db).id, status="active")
    db.add(subscription)
    db.flush()
    return subscription


def get_usage_summary(db: Session, user: User, *, now: Optional[datetime] = None) -> UsageSummary:
    subscription = ensure_active_subscription(db, user)
    plan = db.get(Plan, subscription.plan_id) or get_or_create_default_plan(db)
    period_start = month_start(now)
    used = db.scalar(
        select(func.coalesce(func.sum(UsageRecord.units), 0)).where(
            UsageRecord.user_id == user.id,
            UsageRecord.feature == AI_ANALYSIS_FEATURE,
            UsageRecord.period_start == period_start,
        )
    )
    used_count = int(used or 0)
    quota = plan.monthly_ai_quota
    unlimited_access = not get_settings().billing_enabled or user.is_internal_tester
    return UsageSummary(
        plan=plan,
        used=used_count,
        quota=quota,
        remaining=quota if unlimited_access else max(quota - used_count, 0),
        period_start=period_start,
        unlimited_access=unlimited_access,
    )


def enforce_ai_quota(db: Session, user: User) -> UsageSummary:
    summary = get_usage_summary(db, user)
    if summary.unlimited_access:
        return summary
    if summary.remaining <= 0:
        raise UsageQuotaExceededError(summary)
    return summary


def record_ai_usage(db: Session, user: User, *, units: int = 1) -> UsageRecord:
    usage_record = UsageRecord(
        user_id=user.id,
        feature=AI_ANALYSIS_FEATURE,
        units=units,
        period_start=month_start(),
    )
    db.add(usage_record)
    db.commit()
    db.refresh(usage_record)
    return usage_record

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.billing import PRO_MONTHLY_AI_QUOTA, PRO_PLAN_CODE, PRO_PLAN_NAME
from app.core.config import get_settings
from app.models import Plan, Subscription, User
from app.services.subscription_verification import (
    SubscriptionVerificationRequest,
    get_subscription_verifier,
)
from app.services.usage_limits import get_or_create_default_plan


ACTIVE_STATUSES = {"active", "renewed", "restored"}
TERMINAL_STATUSES = {"expired", "cancelled"}


@dataclass(frozen=True)
class SubscriptionSyncResult:
    subscription: Subscription
    changed: bool


class SubscriptionVerificationError(Exception):
    pass


def get_or_create_pro_plan(db: Session) -> Plan:
    plan = db.scalar(select(Plan).where(Plan.code == PRO_PLAN_CODE))
    if plan is not None:
        return plan

    plan = Plan(code=PRO_PLAN_CODE, name=PRO_PLAN_NAME, monthly_ai_quota=PRO_MONTHLY_AI_QUOTA)
    db.add(plan)
    db.flush()
    return plan


def current_subscription(db: Session, user: User) -> Subscription:
    subscription = db.scalar(
        select(Subscription)
        .where(Subscription.user_id == user.id)
        .order_by(Subscription.updated_at.desc(), Subscription.starts_at.desc())
    )
    if subscription is not None:
        refresh_subscription_status(db, subscription)
        return subscription

    subscription = Subscription(user_id=user.id, plan_id=get_or_create_default_plan(db).id, status="free")
    db.add(subscription)
    db.flush()
    return subscription


def refresh_subscription_status(db: Session, subscription: Subscription, *, now: Optional[datetime] = None) -> Subscription:
    moment = now or datetime.now(timezone.utc)
    if subscription.status in ACTIVE_STATUSES and subscription.expires_at and subscription.expires_at <= moment:
        subscription.status = "expired"
        subscription.plan_id = get_or_create_default_plan(db).id
        db.flush()
    return subscription


async def sync_subscription_from_transaction(
    db: Session,
    user: User,
    request: SubscriptionVerificationRequest,
    *,
    restored: bool = False,
) -> SubscriptionSyncResult:
    if not get_settings().billing_enabled:
        raise SubscriptionVerificationError("Subscriptions are disabled")

    verification = await get_subscription_verifier().verify(request)
    if not verification.is_valid:
        raise SubscriptionVerificationError(verification.reason or "Subscription verification failed")

    plan = get_or_create_pro_plan(db) if verification.plan_code == PRO_PLAN_CODE else get_or_create_default_plan(db)
    original_transaction_id = verification.original_transaction_id or request.original_transaction_id or request.transaction_id
    subscription = db.scalar(
        select(Subscription).where(
            Subscription.user_id == user.id,
            Subscription.original_transaction_id == original_transaction_id,
        )
    )
    if subscription is None:
        subscription = Subscription(user_id=user.id, plan_id=plan.id, status="free")
        db.add(subscription)

    subscription.plan_id = plan.id
    subscription.status = _next_status(subscription.status, verification.status, restored=restored)
    subscription.product_id = verification.product_id or request.product_id
    subscription.transaction_id = verification.transaction_id or request.transaction_id
    subscription.original_transaction_id = original_transaction_id
    subscription.purchase_date = verification.purchase_date
    subscription.expires_at = verification.expires_at
    subscription.ends_at = verification.expires_at
    subscription.auto_renew = verification.auto_renew
    subscription.last_verified_at = datetime.now(timezone.utc)

    db.flush()
    refresh_subscription_status(db, subscription)
    return SubscriptionSyncResult(subscription=subscription, changed=True)


def _next_status(current_status: str, verified_status: str, *, restored: bool) -> str:
    if verified_status in TERMINAL_STATUSES:
        return verified_status
    if restored:
        return "restored"
    if current_status in ACTIVE_STATUSES:
        return "renewed"
    return "active"

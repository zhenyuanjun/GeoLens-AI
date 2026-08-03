from __future__ import annotations

from datetime import datetime
from typing import Annotated, Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy.orm import Session

from app.api.auth import get_current_user
from app.core.config import get_settings
from app.db.session import get_db
from app.models import Plan, Subscription, User
from app.services.subscription_verification import SubscriptionVerificationRequest
from app.services.subscriptions import (
    SubscriptionVerificationError,
    current_subscription,
    sync_subscription_from_transaction,
)

router = APIRouter(prefix="/subscriptions", tags=["subscriptions"])


class SubscriptionSyncRequest(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    product_id: Annotated[str, Field(alias="productID")]
    transaction_id: Annotated[str, Field(alias="transactionID")]
    original_transaction_id: Annotated[Optional[str], Field(alias="originalTransactionID")] = None
    signed_transaction_info: Annotated[str, Field(alias="signedTransactionInfo")]


class SubscriptionResponse(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    plan_code: str = Field(alias="planCode")
    plan_name: str = Field(alias="planName")
    status: str
    product_id: Optional[str] = Field(alias="productID")
    transaction_id: Optional[str] = Field(alias="transactionID")
    original_transaction_id: Optional[str] = Field(alias="originalTransactionID")
    purchase_date: Optional[datetime] = Field(alias="purchaseDate")
    expires_at: Optional[datetime] = Field(alias="expiresAt")
    auto_renew: bool = Field(alias="autoRenew")
    billing_enabled: bool = Field(alias="billingEnabled")
    testing_mode: bool = Field(alias="testingMode")
    is_internal_tester: bool = Field(alias="isInternalTester")


@router.get("/me", response_model=SubscriptionResponse)
def read_my_subscription(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> SubscriptionResponse:
    subscription = current_subscription(db, current_user)
    db.commit()
    db.refresh(subscription)
    return _subscription_response(db, current_user, subscription)


@router.post("/activate", response_model=SubscriptionResponse)
async def activate_subscription(
    request: SubscriptionSyncRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> SubscriptionResponse:
    subscription = await _sync(request, db=db, current_user=current_user, restored=False)
    return _subscription_response(db, current_user, subscription)


@router.post("/restore", response_model=SubscriptionResponse)
async def restore_subscription(
    request: SubscriptionSyncRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> SubscriptionResponse:
    subscription = await _sync(request, db=db, current_user=current_user, restored=True)
    return _subscription_response(db, current_user, subscription)


async def _sync(
    request: SubscriptionSyncRequest,
    *,
    db: Session,
    current_user: User,
    restored: bool,
) -> Subscription:
    try:
        result = await sync_subscription_from_transaction(
            db,
            current_user,
            SubscriptionVerificationRequest(
                user_id=str(current_user.id),
                product_id=request.product_id,
                transaction_id=request.transaction_id,
                original_transaction_id=request.original_transaction_id,
                signed_transaction_info=request.signed_transaction_info,
            ),
            restored=restored,
        )
    except SubscriptionVerificationError as exc:
        raise HTTPException(status_code=status.HTTP_402_PAYMENT_REQUIRED, detail=str(exc)) from exc

    db.commit()
    db.refresh(result.subscription)
    return result.subscription


def _subscription_response(db: Session, user: User, subscription: Subscription) -> SubscriptionResponse:
    plan = db.get(Plan, subscription.plan_id)
    plan_code = "pro" if user.is_internal_tester else (plan.code if plan is not None else "free")
    plan_name = "Pro" if user.is_internal_tester else (plan.name if plan is not None else "Free")
    settings = get_settings()
    return SubscriptionResponse(
        planCode=plan_code,
        planName=plan_name,
        status="testing" if not settings.billing_enabled else subscription.status,
        productID=subscription.product_id,
        transactionID=subscription.transaction_id,
        originalTransactionID=subscription.original_transaction_id,
        purchaseDate=subscription.purchase_date,
        expiresAt=subscription.expires_at,
        autoRenew=subscription.auto_renew,
        billingEnabled=settings.billing_enabled,
        testingMode=not settings.billing_enabled,
        isInternalTester=user.is_internal_tester,
    )

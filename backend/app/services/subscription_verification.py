from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Optional, Protocol

from app.core.billing import GEOLENS_PRO_PRODUCT_IDS, PRO_PLAN_CODE


@dataclass(frozen=True)
class SubscriptionVerificationRequest:
    user_id: str
    product_id: str
    transaction_id: str
    signed_transaction_info: str
    original_transaction_id: Optional[str] = None


@dataclass(frozen=True)
class SubscriptionVerificationResult:
    is_valid: bool
    plan_code: Optional[str] = None
    reason: Optional[str] = None
    transaction_id: Optional[str] = None
    original_transaction_id: Optional[str] = None
    product_id: Optional[str] = None
    purchase_date: Optional[datetime] = None
    expires_at: Optional[datetime] = None
    auto_renew: bool = False
    status: str = "inactive"


class SubscriptionVerifier(Protocol):
    async def verify(self, request: SubscriptionVerificationRequest) -> SubscriptionVerificationResult:
        ...


class DisabledSubscriptionVerifier:
    async def verify(self, request: SubscriptionVerificationRequest) -> SubscriptionVerificationResult:
        return SubscriptionVerificationResult(
            is_valid=False,
            reason="Apple subscription verification is not enabled",
        )


class StoreKit2SubscriptionVerifier:
    """Boundary for Apple's StoreKit 2 signed transaction verification.

    The production implementation should verify Apple's signed JWS transaction
    and renewal info server-side before returning a valid result. Until Apple
    verification keys/environment are configured, this class rejects requests.
    """

    async def verify(self, request: SubscriptionVerificationRequest) -> SubscriptionVerificationResult:
        if request.product_id not in GEOLENS_PRO_PRODUCT_IDS:
            return SubscriptionVerificationResult(is_valid=False, reason="Unknown subscription product")
        if not request.signed_transaction_info.strip():
            return SubscriptionVerificationResult(is_valid=False, reason="Signed transaction info is required")

        return SubscriptionVerificationResult(
            is_valid=False,
            reason="Apple signed transaction verification is not configured",
        )


class PassthroughTestSubscriptionVerifier:
    def __init__(self, *, expires_at: Optional[datetime] = None, status: str = "active") -> None:
        self.expires_at = expires_at
        self.status = status

    async def verify(self, request: SubscriptionVerificationRequest) -> SubscriptionVerificationResult:
        if request.product_id not in GEOLENS_PRO_PRODUCT_IDS:
            return SubscriptionVerificationResult(is_valid=False, reason="Unknown subscription product")

        now = datetime.now(timezone.utc)
        return SubscriptionVerificationResult(
            is_valid=True,
            plan_code=PRO_PLAN_CODE,
            transaction_id=request.transaction_id,
            original_transaction_id=request.original_transaction_id or request.transaction_id,
            product_id=request.product_id,
            purchase_date=now,
            expires_at=self.expires_at,
            auto_renew=True,
            status=self.status,
        )


def get_subscription_verifier() -> SubscriptionVerifier:
    return StoreKit2SubscriptionVerifier()

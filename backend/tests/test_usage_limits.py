from __future__ import annotations

import json
from datetime import datetime, timedelta, timezone
from typing import Optional

from fastapi.testclient import TestClient
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.api.analysis import get_openai_responses_service
from app.core.config import Settings
from app.models import Feedback, Project, Report, Sample, Subscription, UsageRecord, User, Plan
from app.schemas.field_observation import CaptureMetadata, FieldObservation
from app.services.subscription_verification import PassthroughTestSubscriptionVerifier
from app.services.usage_limits import AI_ANALYSIS_FEATURE, month_start
from conftest import session_headers


class CountingOpenAIResponsesService:
    def __init__(self) -> None:
        self.calls = 0

    async def analyze_field_observation(
        self,
        image_bytes: bytes,
        image_media_type: str,
        field_observation: FieldObservation,
        capture_metadata: Optional[CaptureMetadata] = None,
    ) -> FieldObservation:
        self.calls += 1
        return field_observation.model_copy(
            update={
                "ai_summary": "Image shows mixed light and dark grains.",
                "confidence": 0.81,
                "recommended_action": "Keep sample for field follow-up.",
                "should_keep_sample": True,
                "updated_at": datetime(2026, 7, 7, 13, 0, tzinfo=timezone.utc),
            }
        )


def test_usage_endpoint_reports_current_plan_and_remaining_quota(client: TestClient) -> None:
    response = client.get("/usage/me")

    assert response.status_code == 200
    payload = response.json()
    assert payload["planCode"] == "free"
    assert payload["monthlyAIQuota"] == 25
    assert payload["currentMonthUsage"] == 0
    assert payload["remainingQuota"] == 25
    assert payload["unlimitedAccess"] is True
    assert payload["billingEnabled"] is False


def test_config_endpoint_reports_billing_disabled_by_default(client: TestClient) -> None:
    response = client.get("/config")

    assert response.status_code == 200
    assert response.json() == {"billingEnabled": False, "environment": "testflight"}


def test_apple_auth_requires_identity_token_when_configured(client: TestClient, monkeypatch) -> None:
    configured_settings = Settings(apple_client_id="com.geolens.ai", auth_secret="test-auth-secret", _env_file=None)
    monkeypatch.setattr("app.api.auth.get_settings", lambda: configured_settings)

    response = client.post(
        "/auth/apple",
        json={"subject": "apple-subject"},
    )

    assert response.status_code == 401
    assert response.json()["detail"] == "Apple identity token is required"


def test_apple_auth_rejects_subject_mismatch(client: TestClient, monkeypatch) -> None:
    configured_settings = Settings(apple_client_id="com.geolens.ai", auth_secret="test-auth-secret", _env_file=None)
    monkeypatch.setattr("app.api.auth.get_settings", lambda: configured_settings)
    monkeypatch.setattr(
        "app.api.auth.verify_apple_identity_token",
        lambda _token: type("VerifiedIdentity", (), {"subject": "other-subject", "email": "apple@example.com"})(),
    )

    response = client.post(
        "/auth/apple",
        json={"subject": "apple-subject", "identityToken": "signed-token"},
    )

    assert response.status_code == 401
    assert response.json()["detail"] == "Apple identity subject mismatch"


def test_apple_auth_accepts_verified_identity_token(client: TestClient, monkeypatch) -> None:
    configured_settings = Settings(apple_client_id="com.geolens.ai", auth_secret="test-auth-secret", _env_file=None)
    monkeypatch.setattr("app.api.auth.get_settings", lambda: configured_settings)
    monkeypatch.setattr(
        "app.api.auth.verify_apple_identity_token",
        lambda _token: type("VerifiedIdentity", (), {"subject": "apple-subject", "email": "apple@example.com"})(),
    )

    response = client.post(
        "/auth/apple",
        json={"subject": "apple-subject", "name": "Apple User", "identityToken": "signed-token"},
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["authProvider"] == "apple"
    assert payload["authSubject"] == "apple-subject"
    assert payload["email"] == "apple@example.com"
    assert payload["sessionToken"]


def test_delete_account_requires_signed_in_user(client: TestClient) -> None:
    response = client.delete("/auth/me", headers={"Authorization": ""})

    assert response.status_code == 401
    assert response.json()["detail"] == "Authentication required"


def test_delete_account_removes_user_owned_backend_data(client: TestClient, db_session: Session) -> None:
    user = _create_user_with_quota(db_session, monthly_quota=2)
    project = Project(user_id=user.id, name="Delete Me", description=None, location_text=None)
    db_session.add(project)
    db_session.flush()
    sample = Sample(project_id=project.id, sample_number="DEL-001", status="draft")
    db_session.add(sample)
    db_session.flush()
    db_session.add_all(
        [
            Report(sample_id=sample.id, report_type="field", report_url="https://example.com/report.pdf", generated_by=user.id),
            Feedback(sample_id=sample.id, feedback_type="note", corrected_minerals_json=None, comment="delete", created_by=user.id),
        ]
    )
    db_session.commit()

    response = client.delete("/auth/me", headers=session_headers(user.id))

    assert response.status_code == 204
    assert db_session.get(User, user.id) is None
    assert db_session.scalar(select(func.count()).select_from(Project)) == 0
    assert db_session.scalar(select(func.count()).select_from(Sample)) == 0
    assert db_session.scalar(select(func.count()).select_from(Report)) == 0
    assert db_session.scalar(select(func.count()).select_from(Feedback)) == 0
    assert db_session.scalar(select(func.count()).select_from(UsageRecord)) == 0
    assert db_session.scalar(select(func.count()).select_from(Subscription)) == 0


def test_subscription_endpoint_reports_testing_mode(client: TestClient) -> None:
    response = client.get("/subscriptions/me")

    assert response.status_code == 200
    payload = response.json()
    assert payload["planCode"] == "free"
    assert payload["status"] == "testing"
    assert payload["billingEnabled"] is False
    assert payload["testingMode"] is True


def test_subscription_activation_is_disabled_when_billing_disabled(client: TestClient, db_session: Session) -> None:
    user = _create_user_with_quota(db_session, monthly_quota=2)

    response = client.post(
        "/subscriptions/activate",
        headers=session_headers(user.id),
        json=_subscription_payload(),
    )

    assert response.status_code == 402
    assert response.json()["detail"] == "Subscriptions are disabled"
    subscription = db_session.scalar(select(Subscription).where(Subscription.user_id == user.id))
    assert subscription is not None
    assert subscription.transaction_id is None


def test_subscription_activation_records_verified_storekit_transaction(
    client: TestClient,
    db_session: Session,
    monkeypatch,
) -> None:
    _enable_billing(monkeypatch)
    expires_at = datetime.now(timezone.utc) + timedelta(days=30)
    monkeypatch.setattr(
        "app.services.subscriptions.get_subscription_verifier",
        lambda: PassthroughTestSubscriptionVerifier(expires_at=expires_at),
    )
    user = _create_user_with_quota(db_session, monthly_quota=2)

    response = client.post(
        "/subscriptions/activate",
        headers=session_headers(user.id),
        json=_subscription_payload(),
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["planCode"] == "pro"
    assert payload["status"] == "active"
    assert payload["productID"] == "com.geolens.ai.pro.monthly"
    assert payload["transactionID"] == "tx-123"
    assert payload["originalTransactionID"] == "otx-123"
    assert payload["billingEnabled"] is True

    subscription = db_session.scalar(
        select(Subscription).where(Subscription.original_transaction_id == "otx-123")
    )
    assert subscription is not None
    assert subscription.status == "active"
    assert subscription.product_id == "com.geolens.ai.pro.monthly"
    assert subscription.transaction_id == "tx-123"
    assert subscription.auto_renew is True
    assert subscription.expires_at is not None
    assert subscription.last_verified_at is not None


def test_analysis_allows_request_when_quota_available(client: TestClient, db_session: Session) -> None:
    service = CountingOpenAIResponsesService()
    client.app.dependency_overrides[get_openai_responses_service] = lambda: service
    try:
        response = _post_analysis(client)
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == 200
    assert service.calls == 1
    usage_records = db_session.scalars(select(UsageRecord)).all()
    assert len(usage_records) == 1
    assert usage_records[0].feature == AI_ANALYSIS_FEATURE
    assert usage_records[0].units == 1


def test_analysis_rejects_request_when_quota_exceeded(
    client: TestClient,
    db_session: Session,
    monkeypatch,
) -> None:
    _enable_billing(monkeypatch)
    user = _create_user_with_quota(db_session, monthly_quota=1)
    db_session.add(
        UsageRecord(
            user_id=user.id,
            feature=AI_ANALYSIS_FEATURE,
            units=1,
            period_start=month_start(),
        )
    )
    db_session.commit()
    service = CountingOpenAIResponsesService()

    client.app.dependency_overrides[get_openai_responses_service] = lambda: service
    try:
        response = _post_analysis(client, headers=session_headers(user.id))
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == 429
    assert service.calls == 0
    payload = response.json()["detail"]
    assert payload["message"] == "Monthly AI analysis quota exceeded"
    assert payload["monthlyAIQuota"] == 1
    assert payload["currentMonthUsage"] == 1
    assert payload["remainingQuota"] == 0
    assert db_session.scalar(select(func.count()).select_from(UsageRecord).where(UsageRecord.user_id == user.id)) == 1


def test_usage_record_created_after_successful_analysis(client: TestClient, db_session: Session) -> None:
    user = _create_user_with_quota(db_session, monthly_quota=2)
    service = CountingOpenAIResponsesService()

    client.app.dependency_overrides[get_openai_responses_service] = lambda: service
    try:
        response = _post_analysis(client, headers=session_headers(user.id))
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == 200
    assert service.calls == 1
    usage_records = db_session.scalars(select(UsageRecord).where(UsageRecord.user_id == user.id)).all()
    assert len(usage_records) == 1
    usage_response = client.get("/usage/me", headers=session_headers(user.id))
    assert usage_response.json()["currentMonthUsage"] == 1
    assert usage_response.json()["remainingQuota"] == 2
    assert usage_response.json()["unlimitedAccess"] is True


def test_billing_enabled_internal_tester_has_unlimited_quota(
    client: TestClient,
    db_session: Session,
    monkeypatch,
) -> None:
    _enable_billing(monkeypatch)
    user = _create_user_with_quota(db_session, monthly_quota=2)
    user.is_internal_tester = True
    db_session.add_all(
        [
            UsageRecord(
                user_id=user.id,
                feature=AI_ANALYSIS_FEATURE,
                units=1,
                period_start=month_start(),
            ),
            UsageRecord(
                user_id=user.id,
                feature=AI_ANALYSIS_FEATURE,
                units=1,
                period_start=month_start(),
            ),
        ]
    )
    db_session.commit()
    service = CountingOpenAIResponsesService()

    client.app.dependency_overrides[get_openai_responses_service] = lambda: service
    try:
        response = _post_analysis(client, headers=session_headers(user.id))
    finally:
        client.app.dependency_overrides.pop(get_openai_responses_service, None)

    assert response.status_code == 200
    assert service.calls == 1
    usage_records = db_session.scalars(select(UsageRecord).where(UsageRecord.user_id == user.id)).all()
    assert len(usage_records) == 3
    usage_response = client.get("/usage/me", headers=session_headers(user.id))
    assert usage_response.json()["currentMonthUsage"] == 3
    assert usage_response.json()["unlimitedAccess"] is True
    assert usage_response.json()["isInternalTester"] is True


def _enable_billing(monkeypatch) -> None:
    enabled_settings = Settings(billing_enabled=True, billing_environment="testflight", _env_file=None)
    monkeypatch.setattr("app.services.usage_limits.get_settings", lambda: enabled_settings)
    monkeypatch.setattr("app.api.usage.get_settings", lambda: enabled_settings)
    monkeypatch.setattr("app.services.subscriptions.get_settings", lambda: enabled_settings)
    monkeypatch.setattr("app.api.subscriptions.get_settings", lambda: enabled_settings)


def _create_user_with_quota(db_session: Session, *, monthly_quota: int) -> User:
    plan = Plan(code=f"test-{monthly_quota}", name="Test Plan", monthly_ai_quota=monthly_quota)
    user = User(
        name="Quota User",
        email=f"quota-{monthly_quota}@example.com",
        company_name=None,
        role="geologist",
    )
    db_session.add_all([plan, user])
    db_session.flush()
    db_session.add(Subscription(user_id=user.id, plan_id=plan.id, status="active"))
    db_session.commit()
    db_session.refresh(user)
    return user


def _post_analysis(client: TestClient, *, headers: Optional[dict[str, str]] = None):
    return client.post(
        "/analysis/field-observation",
        headers=headers,
        files={"image": ("rock.jpg", b"fake-image", "image/jpeg")},
        data={
            "capture_metadata": json.dumps(
                {
                    "captureMode": "rock",
                    "timestamp": "2026-07-07T12:00:00Z",
                    "deviceModel": "iPhone17,1",
                    "orientation": "portrait",
                }
            )
        },
    )


def _subscription_payload() -> dict[str, str]:
    return {
        "productID": "com.geolens.ai.pro.monthly",
        "transactionID": "tx-123",
        "originalTransactionID": "otx-123",
        "signedTransactionInfo": "signed-jws",
    }

from __future__ import annotations

from typing import Optional
from uuid import UUID

from datetime import datetime, timedelta, timezone
import logging
import jwt
from fastapi import APIRouter, Depends, Header, HTTPException, Response, status
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import delete
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db.session import get_db
from app.models import Feedback, Report, User
from app.services.apple_identity import AppleIdentityVerificationError, verify_apple_identity_token
from app.services.usage_limits import get_or_create_anonymous_user, get_or_create_apple_user

router = APIRouter(prefix="/auth", tags=["auth"])
logger = logging.getLogger(__name__)


class AppleIdentityRequest(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    subject: str
    email: Optional[str] = None
    name: Optional[str] = None
    identity_token: Optional[str] = Field(default=None, alias="identityToken")


class CurrentUserResponse(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    id: str
    auth_provider: Optional[str] = Field(alias="authProvider")
    auth_subject: Optional[str] = Field(alias="authSubject")
    email: str
    name: str
    is_internal_tester: bool = Field(alias="isInternalTester")
    session_token: str = Field(alias="sessionToken")


def get_current_user(
    db: Session = Depends(get_db),
    authorization: Optional[str] = Header(default=None),
) -> User:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    settings = get_settings()
    if not settings.auth_secret:
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail="Authentication is not configured")
    try:
        payload = jwt.decode(authorization[7:].strip(), settings.auth_secret, algorithms=["HS256"])
        user_id = UUID(str(payload["sub"]))
    except (jwt.InvalidTokenError, KeyError, ValueError) as exc:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid authentication token") from exc
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Unknown authenticated user")
    return user


@router.get("/me", response_model=CurrentUserResponse)
def read_current_user(current_user: User = Depends(get_current_user)) -> CurrentUserResponse:
    return _current_user_response(current_user)


@router.post("/apple", response_model=CurrentUserResponse)
def begin_apple_identity(request: AppleIdentityRequest, db: Session = Depends(get_db)) -> CurrentUserResponse:
    subject = request.subject
    email = request.email
    logger.info(
        "Apple auth request subject_present=%s identity_token_present=%s identity_token_length=%s email_present=%s name_present=%s",
        bool(subject.strip()),
        bool(request.identity_token),
        len(request.identity_token) if request.identity_token else 0,
        bool(email),
        bool(request.name),
    )
    if get_settings().apple_client_id and not request.identity_token:
        logger.error("Apple auth rejected: identity token required configured_client_id=%s", get_settings().apple_client_id)
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Apple identity token is required")

    if request.identity_token:
        try:
            verified_identity = verify_apple_identity_token(request.identity_token)
        except AppleIdentityVerificationError as exc:
            logger.error("Apple auth rejected during token verification reason=%s", exc)
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(exc)) from exc
        if verified_identity.subject != request.subject:
            logger.error("Apple auth rejected: token subject mismatch request_subject_present=true")
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Apple identity subject mismatch")
        email = email or verified_identity.email

    user = get_or_create_apple_user(db, subject=subject, email=email, name=request.name)
    db.commit()
    db.refresh(user)
    return _current_user_response(user)


@router.delete("/me", status_code=status.HTTP_204_NO_CONTENT)
def delete_current_user(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    db.execute(delete(Feedback).where(Feedback.created_by == current_user.id))
    db.execute(delete(Report).where(Report.generated_by == current_user.id))
    db.delete(current_user)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


def _current_user_response(user: User) -> CurrentUserResponse:
    secret = get_settings().auth_secret
    if not secret:
        logger.error(
            "Authentication response unavailable: AUTH_SECRET is not configured; "
            "Apple identity was processed but no GeoLens session token can be issued"
        )
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail="Authentication is not configured")
    token = jwt.encode(
        {"sub": str(user.id), "exp": datetime.now(timezone.utc) + timedelta(days=30)},
        secret,
        algorithm="HS256",
    )
    return CurrentUserResponse(
        id=str(user.id),
        authProvider=user.auth_provider,
        authSubject=user.auth_subject,
        email=user.email,
        name=user.name,
        isInternalTester=user.is_internal_tester,
        sessionToken=token,
    )


def require_project_access(db: Session, project_id: UUID, user: User):
    from app.models import Project

    project = db.get(Project, project_id)
    if project is None or project.user_id != user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Project not found")
    return project


def require_sample_access(db: Session, sample_id: UUID, user: User):
    from app.models import Sample

    sample = db.get(Sample, sample_id)
    if sample is None or sample.project.user_id != user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sample not found")
    return sample

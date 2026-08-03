from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, Header, HTTPException, status
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db.session import get_db
from app.models import User

router = APIRouter(prefix="/admin", tags=["admin"])


class InternalTesterUpdateRequest(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    is_internal_tester: bool = Field(alias="isInternalTester")


class InternalTesterResponse(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    user_id: str = Field(alias="userID")
    is_internal_tester: bool = Field(alias="isInternalTester")


def require_admin(x_geolens_admin_token: str = Header(default="", alias="X-GeoLens-Admin-Token")) -> None:
    expected_token = get_settings().admin_api_token
    if not expected_token or x_geolens_admin_token != expected_token:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Admin access is not configured")


@router.patch(
    "/users/{user_id}/internal-tester",
    response_model=InternalTesterResponse,
    dependencies=[Depends(require_admin)],
)
def update_internal_tester(
    user_id: UUID,
    request: InternalTesterUpdateRequest,
    db: Session = Depends(get_db),
) -> InternalTesterResponse:
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    user.is_internal_tester = request.is_internal_tester
    db.commit()
    db.refresh(user)
    return InternalTesterResponse(userID=str(user.id), isInternalTester=user.is_internal_tester)

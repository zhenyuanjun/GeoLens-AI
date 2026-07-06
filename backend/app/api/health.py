from fastapi import APIRouter

from app.api.openapi_responses import OK_RESPONSE

router = APIRouter(tags=["health"])


@router.get("/health", responses=OK_RESPONSE)
def health_check() -> dict[str, str]:
    return {"status": "ok", "service": "geolens-api"}

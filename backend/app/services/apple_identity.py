from __future__ import annotations

from dataclasses import dataclass
import logging
from typing import Optional

from app.core.config import get_settings

APPLE_ISSUER = "https://appleid.apple.com"
APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys"
logger = logging.getLogger(__name__)


class AppleIdentityVerificationError(Exception):
    pass


@dataclass(frozen=True)
class VerifiedAppleIdentity:
    subject: str
    email: Optional[str] = None


def verify_apple_identity_token(identity_token: str) -> VerifiedAppleIdentity:
    settings = get_settings()
    client_id = settings.apple_client_id.strip()
    if not client_id:
        logger.error("Apple Sign In rejected: APPLE_CLIENT_ID is not configured")
        raise AppleIdentityVerificationError("Apple Sign-In is not configured")

    try:
        import jwt
        from jwt import PyJWKClient
        from jwt.exceptions import InvalidTokenError
    except ImportError as exc:
        raise AppleIdentityVerificationError("Apple Sign-In verifier dependency is not installed") from exc

    try:
        signing_key = PyJWKClient(APPLE_JWKS_URL).get_signing_key_from_jwt(identity_token)
        payload = jwt.decode(
            identity_token,
            signing_key.key,
            algorithms=["RS256"],
            audience=client_id,
            issuer=APPLE_ISSUER,
        )
    except InvalidTokenError as exc:
        reason = type(exc).__name__
        logger.error("Apple Sign In JWT verification failed reason=%s configured_client_id=%s", reason, client_id)
        raise AppleIdentityVerificationError(f"Apple identity token is invalid ({reason})") from exc
    except Exception as exc:
        logger.error("Apple Sign In JWT verification could not complete reason=%s configured_client_id=%s", type(exc).__name__, client_id)
        raise AppleIdentityVerificationError("Apple identity token could not be verified") from exc

    subject = str(payload.get("sub") or "").strip()
    if not subject:
        logger.error("Apple Sign In token verified but subject was missing")
        raise AppleIdentityVerificationError("Apple identity token is missing subject")

    return VerifiedAppleIdentity(subject=subject, email=payload.get("email"))

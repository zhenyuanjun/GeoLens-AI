from __future__ import annotations

from typing import Any


ERROR_DETAIL_SCHEMA: dict[str, Any] = {
    "type": "object",
    "properties": {"detail": {"type": "string"}},
    "required": ["detail"],
}

OK_RESPONSE: dict[int, dict[str, Any]] = {
    200: {"description": "Successful response"},
}
CREATED_RESPONSE: dict[int, dict[str, Any]] = {
    201: {"description": "Created"},
}
NO_CONTENT_RESPONSE: dict[int, dict[str, Any]] = {
    204: {"description": "Deleted"},
}
VALIDATION_ERROR_RESPONSE: dict[int, dict[str, Any]] = {
    422: {"description": "Request validation error"},
}


def domain_error_response(description: str, details: list[str]) -> dict[str, Any]:
    return {
        "description": description,
        "content": {
            "application/json": {
                "schema": ERROR_DETAIL_SCHEMA,
                "examples": {
                    f"error_{index + 1}": {
                        "summary": detail,
                        "value": {"detail": detail},
                    }
                    for index, detail in enumerate(details)
                },
            }
        },
    }


def not_found_response(*details: str) -> dict[int, dict[str, Any]]:
    return {
        404: domain_error_response("Referenced resource was not found", list(details)),
    }


def bad_request_response(*details: str) -> dict[int, dict[str, Any]]:
    return {
        400: domain_error_response("Request is inconsistent with current resource state", list(details)),
    }

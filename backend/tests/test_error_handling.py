from fastapi.testclient import TestClient

from app.main import create_app


def test_unexpected_server_error_is_sanitized() -> None:
    app = create_app(enable_demo_bootstrap=False)

    @app.get("/test-unexpected-error")
    def unexpected_error() -> None:
        raise RuntimeError("database password and internal stack details")

    with TestClient(app, raise_server_exceptions=False) as client:
        response = client.get("/test-unexpected-error")

    assert response.status_code == 500
    assert response.json() == {
        "detail": "The service could not complete this request. Try again later."
    }
    assert "password" not in response.text.lower()

import logging

from fastapi.testclient import TestClient
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.db.session import get_db
from app.main import create_app
from app.models import Project, Sample, User
from app.services.demo_bootstrap import (
    DEMO_PROJECT_ID,
    DEMO_PROJECT_NAME,
    DEMO_USER_EMAIL,
    DEMO_USER_ID,
)
from conftest import session_headers


def bootstrap_app(db_session: Session):
    app = create_app(enable_demo_bootstrap=True)

    def override_get_db():
        yield db_session

    app.dependency_overrides[get_db] = override_get_db
    return app


def test_startup_bootstrap_makes_fresh_database_sample_ready(db_session: Session) -> None:
    with TestClient(bootstrap_app(db_session)) as client:
        projects_response = client.get("/projects", headers=session_headers(DEMO_USER_ID))
        assert projects_response.status_code == 200
        projects = projects_response.json()
        assert len(projects) == 1
        assert projects[0]["id"] == str(DEMO_PROJECT_ID)
        assert projects[0]["name"] == DEMO_PROJECT_NAME

        sample_response = client.post(
            "/samples",
            headers=session_headers(DEMO_USER_ID),
            json={
                "project_id": str(DEMO_PROJECT_ID),
                "sample_number": "BOOTSTRAP-001",
                "sample_type": "Rock",
                "status": "draft",
            },
        )
        assert sample_response.status_code == 201

    demo_user = db_session.get(User, DEMO_USER_ID)
    assert demo_user is not None
    assert demo_user.email == DEMO_USER_EMAIL
    assert db_session.scalar(select(func.count()).select_from(Sample)) == 1


def test_startup_bootstrap_is_idempotent(db_session: Session, caplog) -> None:
    caplog.set_level(logging.INFO, logger="uvicorn.error.bootstrap")

    with TestClient(bootstrap_app(db_session)):
        pass
    with TestClient(bootstrap_app(db_session)):
        pass

    assert db_session.scalar(select(func.count()).select_from(User)) == 1
    assert db_session.scalar(select(func.count()).select_from(Project)) == 1
    assert "no demo user was created" in caplog.text
    assert "no demo project was created" in caplog.text


def test_startup_bootstrap_preserves_existing_owner_and_project(db_session: Session) -> None:
    user = User(
        name="Existing Geologist",
        email="existing@example.com",
        company_name="Existing Company",
        role="geologist",
    )
    db_session.add(user)
    db_session.flush()
    project = Project(
        user_id=user.id,
        name="Existing Project",
        description=None,
        location_text=None,
    )
    db_session.add(project)
    db_session.commit()

    with TestClient(bootstrap_app(db_session)) as client:
        projects = client.get("/projects", headers=session_headers(user.id)).json()

    assert len(projects) == 1
    assert projects[0]["id"] == str(project.id)
    assert db_session.scalar(select(func.count()).select_from(User)) == 1
    assert db_session.scalar(select(func.count()).select_from(Project)) == 1


def test_startup_bootstrap_adds_project_for_existing_user(db_session: Session) -> None:
    user = User(
        name="Existing Geologist",
        email="existing@example.com",
        company_name="Existing Company",
        role="geologist",
    )
    db_session.add(user)
    db_session.commit()

    with TestClient(bootstrap_app(db_session)) as client:
        projects = client.get("/projects", headers=session_headers(user.id)).json()

    assert len(projects) == 1
    assert projects[0]["user_id"] == str(user.id)
    assert db_session.scalar(select(func.count()).select_from(User)) == 1
    assert db_session.scalar(select(func.count()).select_from(Project)) == 1


def test_demo_bootstrap_is_disabled_for_production() -> None:
    production_settings = Settings(app_env="production", bootstrap_demo_data=True, _env_file=None)
    local_settings = Settings(app_env="local", bootstrap_demo_data=True, _env_file=None)
    explicitly_disabled = Settings(app_env="development", bootstrap_demo_data=False, _env_file=None)

    assert production_settings.demo_bootstrap_enabled is False
    assert local_settings.demo_bootstrap_enabled is True
    assert explicitly_disabled.demo_bootstrap_enabled is False

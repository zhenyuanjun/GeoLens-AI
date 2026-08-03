from collections.abc import Generator
from datetime import datetime, timedelta, timezone
from pathlib import Path
from uuid import UUID

import pytest
import jwt
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.pool import StaticPool

from app.db.base import Base
from app.db.session import get_db
from app.main import create_app
from app.models import User
from app.services.sample_image_storage import SampleImageStorage, get_sample_image_storage
import app.models  # noqa: F401


@pytest.fixture()
def db_session() -> Generator[Session, None, None]:
    engine = create_engine(
        "sqlite+pysqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )

    @event.listens_for(engine, "connect")
    def set_sqlite_pragma(dbapi_connection, _connection_record):
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()

    Base.metadata.create_all(bind=engine)
    TestingSessionLocal = sessionmaker(bind=engine, autoflush=False, autocommit=False, expire_on_commit=False)
    session = TestingSessionLocal()
    try:
        yield session
    finally:
        session.close()
        Base.metadata.drop_all(bind=engine)
        engine.dispose()


@pytest.fixture()
def sample_image_storage(tmp_path: Path) -> SampleImageStorage:
    return SampleImageStorage(tmp_path / "sample-images")


@pytest.fixture()
def client(db_session: Session, sample_image_storage: SampleImageStorage, user_id: UUID, monkeypatch) -> Generator[TestClient, None, None]:
    monkeypatch.setenv("AUTH_SECRET", "test-auth-secret")
    from app.core.config import get_settings
    get_settings.cache_clear()
    app = create_app(enable_demo_bootstrap=False)

    def override_get_db() -> Generator[Session, None, None]:
        yield db_session

    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_sample_image_storage] = lambda: sample_image_storage
    with TestClient(app) as test_client:
        test_client.headers.update(session_headers(user_id))
        yield test_client
    app.dependency_overrides.clear()


@pytest.fixture()
def user_id(db_session: Session) -> UUID:
    user = User(name="Test Geologist", email="test@example.com", company_name="GeoLens", role="geologist")
    db_session.add(user)
    db_session.commit()
    db_session.refresh(user)
    return user.id


def session_headers(user_id: UUID) -> dict[str, str]:
    token = jwt.encode(
        {"sub": str(user_id), "exp": datetime.now(timezone.utc) + timedelta(hours=1)},
        "test-auth-secret",
        algorithm="HS256",
    )
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture()
def project_id(client: TestClient, user_id: UUID) -> str:
    response = client.post(
        "/projects",
        json={
            "user_id": str(user_id),
            "name": "El Capitan",
            "description": "MVP test project",
            "location_text": "Arizona",
        },
    )
    assert response.status_code == 201
    return response.json()["id"]

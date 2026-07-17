from __future__ import annotations

from dataclasses import dataclass
import logging
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Project, User


logger = logging.getLogger("uvicorn.error.bootstrap")

DEMO_USER_ID = UUID("00000000-0000-4000-8000-000000000001")
DEMO_USER_EMAIL = "demo@geolens.local"
DEMO_PROJECT_ID = UUID("00000000-0000-4000-8000-000000000002")
DEMO_PROJECT_NAME = "El Capitan"


@dataclass(frozen=True)
class DemoBootstrapResult:
    user_id: UUID
    project_id: UUID
    user_created: bool
    project_created: bool


def bootstrap_demo_data(db: Session) -> DemoBootstrapResult:
    """Ensure a local database has the minimum ownership data required for samples."""
    try:
        user = db.scalars(select(User).limit(1)).first()
        user_created = user is None

        if user is None:
            user = User(
                id=DEMO_USER_ID,
                name="GeoLens Demo Geologist",
                email=DEMO_USER_EMAIL,
                company_name="GeoLens",
                role="geologist",
            )
            db.add(user)
            db.flush()

        project = db.scalars(select(Project).limit(1)).first()
        project_created = project is None

        if project is None:
            project = Project(
                id=DEMO_PROJECT_ID,
                user_id=user.id,
                name=DEMO_PROJECT_NAME,
                description="Default local project for GeoLens end-to-end testing.",
                location_text="Arizona",
            )
            db.add(project)

        if user_created or project_created:
            db.commit()

        if user_created:
            logger.info("Demo bootstrap created user '%s' (%s)", user.email, user.id)
        else:
            logger.info("Demo bootstrap found an existing user (%s); no demo user was created", user.id)

        if project_created:
            logger.info("Demo bootstrap created project '%s' (%s)", project.name, project.id)
        else:
            logger.info("Demo bootstrap found an existing project (%s); no demo project was created", project.id)

        return DemoBootstrapResult(
            user_id=user.id,
            project_id=project.id,
            user_created=user_created,
            project_created=project_created,
        )
    except Exception:
        db.rollback()
        logger.exception("Demo bootstrap failed")
        raise

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.api.auth import get_current_user, require_project_access
from app.api.openapi_responses import (
    CREATED_RESPONSE,
    NO_CONTENT_RESPONSE,
    OK_RESPONSE,
    VALIDATION_ERROR_RESPONSE,
    not_found_response,
)
from app.models.project import Project
from app.models.user import User
from app.schemas.project import ProjectCreate, ProjectRead, ProjectUpdate

router = APIRouter(prefix="/projects", tags=["projects"])


@router.get("", response_model=list[ProjectRead], responses=OK_RESPONSE)
def list_projects(db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> list[Project]:
    return list(db.scalars(select(Project).where(Project.user_id == current_user.id).order_by(Project.created_at.desc())))


@router.post(
    "",
    response_model=ProjectRead,
    status_code=status.HTTP_201_CREATED,
    responses={**CREATED_RESPONSE, **not_found_response("User not found"), **VALIDATION_ERROR_RESPONSE},
)
def create_project(payload: ProjectCreate, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Project:
    project = Project(name=payload.name, description=payload.description, location_text=payload.location_text, user_id=current_user.id)
    db.add(project)
    db.commit()
    db.refresh(project)
    return project


@router.get(
    "/{project_id}",
    response_model=ProjectRead,
    responses={**OK_RESPONSE, **not_found_response("Project not found"), **VALIDATION_ERROR_RESPONSE},
)
def get_project(project_id: UUID, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Project:
    return require_project_access(db, project_id, current_user)


@router.patch(
    "/{project_id}",
    response_model=ProjectRead,
    responses={**OK_RESPONSE, **not_found_response("Project not found"), **VALIDATION_ERROR_RESPONSE},
)
def update_project(project_id: UUID, payload: ProjectUpdate, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Project:
    project = require_project_access(db, project_id, current_user)

    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(project, key, value)

    db.commit()
    db.refresh(project)
    return project


@router.delete(
    "/{project_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses={**NO_CONTENT_RESPONSE, **not_found_response("Project not found"), **VALIDATION_ERROR_RESPONSE},
)
def delete_project(project_id: UUID, db: Session = Depends(get_db), current_user=Depends(get_current_user)) -> Response:
    project = require_project_access(db, project_id, current_user)

    db.delete(project)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)

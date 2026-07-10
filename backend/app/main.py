from fastapi import FastAPI

from app.api import ai_results, analysis, feedback, health, lab_results, projects, reports, sample_photos, samples
from app.core.config import get_settings


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(title=settings.app_name)
    app.include_router(health.router)
    app.include_router(projects.router)
    app.include_router(samples.router)
    app.include_router(sample_photos.router)
    app.include_router(ai_results.router)
    app.include_router(analysis.router)
    app.include_router(reports.router)
    app.include_router(lab_results.router)
    app.include_router(feedback.router)
    return app


app = create_app()

from __future__ import annotations

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
import logging

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.api import (
    admin,
    ai_results,
    analysis,
    auth,
    config,
    feedback,
    health,
    lab_results,
    projects,
    reports,
    sample_photos,
    samples,
    subscriptions,
    usage,
)
from app.core.config import get_settings
from app.db.session import get_db
from app.services.demo_bootstrap import bootstrap_demo_data


logger = logging.getLogger("uvicorn.error.bootstrap")


def create_app(*, enable_demo_bootstrap: bool | None = None) -> FastAPI:
    settings = get_settings()
    bootstrap_enabled = settings.demo_bootstrap_enabled if enable_demo_bootstrap is None else enable_demo_bootstrap

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        if bootstrap_enabled:
            database_provider = app.dependency_overrides.get(get_db, get_db)
            database_iterator = database_provider()
            db = next(database_iterator)
            try:
                bootstrap_demo_data(db)
            finally:
                close = getattr(database_iterator, "close", None)
                if close is not None:
                    close()
        else:
            logger.info("Demo bootstrap disabled for environment '%s'", settings.app_env)

        yield

    app = FastAPI(title=settings.app_name, lifespan=lifespan)

    if settings.cors_origins:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=settings.cors_origins,
            allow_credentials=True,
            allow_methods=["*"],
            allow_headers=["*"],
        )

    @app.exception_handler(Exception)
    async def unexpected_error_handler(request: Request, exc: Exception) -> JSONResponse:
        logger.exception(
            "Unhandled server error for %s %s",
            request.method,
            request.url.path,
            exc_info=exc,
        )
        return JSONResponse(
            status_code=500,
            content={"detail": "The service could not complete this request. Try again later."},
        )

    app.include_router(health.router)
    app.include_router(config.router)
    app.include_router(admin.router)
    app.include_router(auth.router)
    app.include_router(usage.router)
    app.include_router(subscriptions.router)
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

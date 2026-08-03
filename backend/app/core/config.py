from functools import lru_cache

from pydantic import AliasChoices, Field
from pydantic_settings import BaseSettings, SettingsConfigDict


DEMO_BOOTSTRAP_ENVIRONMENTS = frozenset({"development", "dev", "local", "test", "testing"})


class Settings(BaseSettings):
    app_name: str = "GeoLens AI API"
    database_url: str = "postgresql+psycopg://geolens:geolens@localhost:5432/geolens"
    sample_image_root: str = "data/sample-images"
    cors_allowed_origins: str = ""
    billing_enabled: bool = False
    billing_environment: str = "testflight"
    admin_api_token: str = ""
    apple_client_id: str = ""
    auth_secret: str = ""
    app_env: str = Field(
        default="development",
        validation_alias=AliasChoices("APP_ENV", "ENVIRONMENT", "FASTAPI_ENV"),
    )
    bootstrap_demo_data: bool = True

    model_config = SettingsConfigDict(env_file=".env", extra="ignore", populate_by_name=True)

    @property
    def demo_bootstrap_enabled(self) -> bool:
        environment = self.app_env.strip().lower()
        return self.bootstrap_demo_data and environment in DEMO_BOOTSTRAP_ENVIRONMENTS

    @property
    def cors_origins(self) -> list[str]:
        return [origin.strip() for origin in self.cors_allowed_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()

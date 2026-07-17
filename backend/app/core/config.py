from functools import lru_cache

from pydantic import AliasChoices, Field
from pydantic_settings import BaseSettings, SettingsConfigDict


DEMO_BOOTSTRAP_ENVIRONMENTS = frozenset({"development", "dev", "local", "test", "testing"})


class Settings(BaseSettings):
    app_name: str = "GeoLens AI API"
    database_url: str = "postgresql+psycopg://geolens:geolens@localhost:5432/geolens"
    sample_image_root: str = "data/sample-images"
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


@lru_cache
def get_settings() -> Settings:
    return Settings()

"""Configuration lue dans les variables d'environnement."""

from functools import lru_cache
from typing import Literal

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    # En local, on peut utiliser le fichier .env à la racine du dépôt.
    # hide_input_in_errors évite d'afficher un secret si la configuration est invalide.
    model_config = SettingsConfigDict(
        env_file="../.env", extra="ignore", hide_input_in_errors=True
    )

    database_url: SecretStr
    public_url: str | None = None
    app_version: str = "dev"  # SHA du commit, donné par Helm
    log_level: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"


@lru_cache
def get_settings() -> Settings:
    return Settings()

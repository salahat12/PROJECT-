"""Application settings, read from environment variables (or a local .env file)."""
from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str = "postgresql+psycopg://mishwar:mishwar@localhost:5432/mishwar"
    jwt_secret: str = "dev-only-secret-change-me-before-any-deployment"
    jwt_algorithm: str = "HS256"
    # NFR-07: a session ends after this many days without use.
    session_idle_days: int = 30
    # UC-03 3a: this many wrong passwords within the window lock log-in for that phone number.
    login_max_failures: int = 5
    login_window_minutes: int = 15
    login_lock_minutes: int = 15
    # NFR-11: positions recorded during rides are deleted after this many days.
    location_history_days: int = 90

    # Browser origins allowed to call the API (web build of the app, admin dashboard), as a JSON list.
    cors_origins: list[str] = []

    # Photos a driver must send before the application can be approved. As in FR-02: the
    # ID card is not photographed, only its number is kept. Kinds left out of this list are refused.
    driver_photos: list[str] = ["personal", "license"]
    # Photos of a rejected application are deleted this many days after the decision.
    rejected_photo_days: int = 30

    # Routing (FR-94). OSRM is the chosen provider (decision: OSM + OSRM). The public demo
    # server is fine for development only; production must point to the team's own OSRM.
    osrm_url: str = "https://router.project-osrm.org"
    osrm_timeout_seconds: float = 6.0

    # Service area (FR-32): Ramallah and Al-Bireh. PLACEHOLDER bounding box until the team
    # draws the real polygon.
    service_area_min_lat: float = 31.860
    service_area_max_lat: float = 31.945
    service_area_min_lng: float = 35.165
    service_area_max_lng: float = 35.245

    # Matching (FR-47 to FR-50). All PLACEHOLDER values from Chapter 3.
    match_radius_km: float = 3.0
    offer_timeout_seconds: int = 20
    max_offers: int = 5
    no_show_wait_minutes: int = 5
    rating_window_hours: int = 24  # FR-76 PLACEHOLDER
    # Background workers: unanswered offers, and deletion of old data.
    # Tests turn them off and call the functions.
    matching_worker: bool = True


@lru_cache
def get_settings() -> Settings:
    return Settings()

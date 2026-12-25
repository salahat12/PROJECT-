"""Tests run against a real PostgreSQL + PostGIS database (the same as production).

Set TEST_DATABASE_URL, for example:
  postgresql+psycopg://mishwar:mishwar@localhost:5432/mishwar_test
The database is migrated with Alembic once, and tables are emptied before each test."""
import os

import pytest

TEST_URL = os.environ.get("TEST_DATABASE_URL",
                          "postgresql+psycopg://mishwar:mishwar@localhost:5432/mishwar_test")
os.environ["DATABASE_URL"] = TEST_URL
os.environ.setdefault("JWT_SECRET", "test-secret-for-automated-tests-only-0123456789")
os.environ["MATCHING_WORKER"] = "false"  # tests drive offer timeouts themselves

from alembic.config import Config  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import create_engine, text  # noqa: E402
from sqlalchemy.engine import make_url  # noqa: E402

from alembic import command  # noqa: E402
from app.db.session import SessionLocal, engine  # noqa: E402
from app.main import create_app  # noqa: E402
from app.modules.identity.service import create_admin  # noqa: E402

_TABLES = ["ratings", "notifications", "device_tokens", "payments", "ride_locations",
           "ride_offers", "ride_status_history", "rides",
           "revoked_tokens", "account_actions", "driver_photos", "vehicles", "drivers", "users"]


def _create_database_if_missing() -> None:
    url = make_url(TEST_URL)
    admin = create_engine(url.set(database="postgres"), isolation_level="AUTOCOMMIT")
    with admin.connect() as c:
        if not c.scalar(text("SELECT 1 FROM pg_database WHERE datname = :n"), {"n": url.database}):
            c.execute(text(f'CREATE DATABASE "{url.database}"'))
    admin.dispose()


@pytest.fixture(scope="session", autouse=True)
def _migrated_db():
    _create_database_if_missing()
    cfg = Config(os.path.join(os.path.dirname(__file__), "..", "alembic.ini"))
    cfg.set_main_option("script_location",
                        os.path.join(os.path.dirname(__file__), "..", "alembic"))
    command.upgrade(cfg, "head")
    yield
    engine.dispose()


@pytest.fixture(autouse=True)
def _clean_tables():
    with engine.begin() as c:
        c.execute(text(f"TRUNCATE {', '.join(_TABLES)} RESTART IDENTITY CASCADE"))
        # fare_settings references users, so the CASCADE empties it too: put back the first
        # version exactly as migration 0002 seeds it.
        c.execute(text("TRUNCATE fare_settings RESTART IDENTITY CASCADE"))
        c.execute(text("INSERT INTO fare_settings (base_fare, price_per_km, rounding_step, commission_rate, "
                       "currency, note) VALUES (1.00, 0.30, 0.10, 0.10, 'ILS', 'test seed')"))
    yield


class FakeRouter:
    """Stands in for OSRM: returns a fixed road distance (FR-94)."""
    def __init__(self):
        self.distance_km, self.duration_min, self.fail = 8.0, 15.0, None

    def route(self, a, b, geometry=False):
        from app.modules.rides.routing import NoRoute, Route, RoutingUnavailable
        if self.fail == "no_route":
            raise NoRoute("NoRoute")
        if self.fail == "down":
            raise RoutingUnavailable("down")
        return Route(self.distance_km, self.duration_min)


@pytest.fixture
def fake_router():
    return FakeRouter()


@pytest.fixture
def client(fake_router):
    from app.modules.rides.routing import get_router
    app = create_app()
    app.dependency_overrides[get_router] = lambda: fake_router
    with TestClient(app) as c:
        yield c


@pytest.fixture
def db():
    with SessionLocal() as s:
        yield s


PASSWORD = "secret123"


def auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def passenger_token(client):
    r = client.post("/api/v1/auth/register/passenger", json={
        "full_name": "Test Passenger", "phone": "0591111111",
        "password": PASSWORD, "password_confirm": PASSWORD})
    assert r.status_code == 201, r.text
    return r.json()["access_token"]


def driver_payload(**over):
    data = {"full_name": "Test Driver", "phone": "0562222222", "password": PASSWORD,
            "password_confirm": PASSWORD, "national_id": "123456789", "license_number": "L-5544",
            "license_expiry": "2030-01-01", "vehicle_type_id": 1, "plate_number": "0-1234-56",
            "make_model": "Skoda Octavia", "color": "White"}
    data.update(over)
    return data


def photo(size=(900, 600), fmt="JPEG", **save) -> bytes:
    from io import BytesIO

    from PIL import Image
    out = BytesIO()
    Image.new("RGB", size, (200, 180, 40)).save(out, fmt, **save)
    return out.getvalue()


def send_photos(client, token, kinds=("personal", "national_id", "license")) -> None:
    for kind in kinds:
        r = client.put(f"/api/v1/me/driver/photos/{kind}", headers=auth(token), content=photo())
        assert r.status_code == 200, r.text


@pytest.fixture
def admin_token(client, db):
    create_admin(db, "Admin One", "0599999999", PASSWORD)
    r = client.post("/api/v1/auth/login", json={"phone": "0599999999", "password": PASSWORD})
    assert r.status_code == 200, r.text
    return r.json()["access_token"]

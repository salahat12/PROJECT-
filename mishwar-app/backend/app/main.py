"""Mishwar backend entry point: one FastAPI process (modular monolith, Section 3.4.1)."""
import asyncio
import logging
from contextlib import asynccontextmanager
from datetime import UTC, datetime

from fastapi import APIRouter, FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import get_settings
from app.core.errors import install_error_handlers
from app.modules.admin.router import router as dashboard_router
from app.modules.identity.router import admin_router, auth_router, me_router
from app.modules.notifications.router import router as notifications_router
from app.modules.ratings.router import router as ratings_router
from app.modules.rides.router import (
    admin_rides_router,
    driver_router,
    fares_router,
    offers_router,
    rides_router,
)

API_PREFIX = "/api/v1"
log = logging.getLogger("mishwar")


def delete_old_data(now: datetime) -> dict[str, int]:
    """Each kind is deleted on its own, so that a failure in one does not keep the others."""
    from app.db.session import SessionLocal
    from app.modules.identity import photos, sessions
    from app.modules.rides.service import delete_old_locations
    gone = {}
    for kind, job in (("photos of rejected applications", photos.delete_expired),
                      ("ride positions", delete_old_locations),
                      ("ended sessions and log-in attempts", sessions.delete_old)):
        try:
            with SessionLocal() as db:
                gone[kind] = job(db, now)
        except Exception:
            log.exception("deleting old %s failed", kind)
    return gone


async def _cleanup_worker(stop: asyncio.Event) -> None:
    """Once an hour, deletes data that has reached the end of its time (NFR-11)."""
    while not stop.is_set():
        gone = await asyncio.to_thread(delete_old_data, datetime.now(UTC))
        if any(gone.values()):
            log.info("deleted old data: %s", gone)
        try:
            await asyncio.wait_for(stop.wait(), timeout=3600)
        except TimeoutError:
            pass


async def _matching_worker(stop: asyncio.Event) -> None:
    """Expires unanswered offers so the next driver is offered (FR-49)."""
    from app.db.session import SessionLocal
    from app.modules.rides.matching import sweep
    while not stop.is_set():
        try:
            def run():
                with SessionLocal() as db:
                    sweep(db)
            await asyncio.to_thread(run)
        except Exception:  # keep the worker alive; the error is logged
            log.exception("matching sweep failed")
        try:
            await asyncio.wait_for(stop.wait(), timeout=2)
        except TimeoutError:
            pass


@asynccontextmanager
async def lifespan(_: FastAPI):
    stop = asyncio.Event()
    workers = [_matching_worker(stop), _cleanup_worker(stop)] if get_settings().matching_worker else []
    tasks = [asyncio.create_task(w) for w in workers]
    yield
    stop.set()
    await asyncio.gather(*tasks)


def create_app() -> FastAPI:
    app = FastAPI(title="Mishwar API", version="0.3.0", lifespan=lifespan,
                  description="Backend for the Mishwar passenger transport app (Build Steps 1 to 3).")
    install_error_handlers(app)
    if get_settings().cors_origins:
        app.add_middleware(CORSMiddleware, allow_origins=get_settings().cors_origins,
                           allow_methods=["*"], allow_headers=["*"])

    api = APIRouter(prefix=API_PREFIX)

    @api.get("/health", tags=["system"])
    def health() -> dict:
        return {"status": "ok"}

    for r in (auth_router, me_router, admin_router, fares_router, rides_router, driver_router,
              offers_router, admin_rides_router, notifications_router, ratings_router,
              dashboard_router):
        api.include_router(r)
    app.include_router(api)
    return app


app = create_app()

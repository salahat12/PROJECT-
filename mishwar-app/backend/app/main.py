"""Mishwar backend entry point: one FastAPI process (modular monolith, Section 3.4.1)."""
import asyncio
import logging
from contextlib import asynccontextmanager

from fastapi import APIRouter, FastAPI

from app.core.config import get_settings
from app.core.errors import install_error_handlers
from app.modules.identity.router import admin_router, auth_router, me_router
from app.modules.rides.router import (
    admin_rides_router,
    driver_router,
    fares_router,
    offers_router,
    rides_router,
)

API_PREFIX = "/api/v1"
log = logging.getLogger("mishwar")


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
    task = asyncio.create_task(_matching_worker(stop)) if get_settings().matching_worker else None
    yield
    stop.set()
    if task:
        await task


def create_app() -> FastAPI:
    app = FastAPI(title="Mishwar API", version="0.2.0", lifespan=lifespan,
                  description="Backend for the Mishwar passenger transport app (Build Steps 1 and 2).")
    install_error_handlers(app)

    api = APIRouter(prefix=API_PREFIX)

    @api.get("/health", tags=["system"])
    def health() -> dict:
        return {"status": "ok"}

    for r in (auth_router, me_router, admin_router, fares_router, rides_router, driver_router,
              offers_router, admin_rides_router):
        api.include_router(r)
    app.include_router(api)
    return app


app = create_app()

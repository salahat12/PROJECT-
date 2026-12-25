"""Notification endpoints and the WebSocket (Appendix 3-A)."""
import asyncio
from datetime import datetime

from fastapi import APIRouter, Depends, Query, WebSocket, WebSocketDisconnect, status
from fastapi.security import HTTPAuthorizationCredentials
from pydantic import BaseModel, ConfigDict, Field, ValidationError
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.db.session import SessionLocal, get_db
from app.modules.identity.deps import get_auth, require_role
from app.modules.identity.models import Role, User
from app.modules.notifications import service
from app.modules.notifications.models import Platform
from app.modules.notifications.realtime import hub

member = require_role(Role.passenger, Role.driver)
router = APIRouter(tags=["notifications"])

AUTH_SECONDS = 10    # the first message must arrive within this time
RECHECK_SECONDS = 30  # how often an open connection's token and account are checked again


class NotificationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    notification_id: int
    type: str
    title: str
    body: str
    ride_id: int | None
    is_read: bool
    created_at: datetime


class ReadIn(BaseModel):
    is_read: bool = True


class DeviceTokenIn(BaseModel):
    fcm_token: str = Field(min_length=10, max_length=512)
    platform: Platform


class DeviceTokenRemove(BaseModel):
    fcm_token: str = Field(min_length=10, max_length=512)


@router.get("/notifications", response_model=list[NotificationOut])
def my_notifications(before_id: int | None = None, limit: int = Query(default=30, ge=1, le=100),
                     user: User = Depends(member), db: Session = Depends(get_db)):
    """FR-82: newest first; pass the last ID as before_id for the next page."""
    return service.list_mine(db, user.user_id, before_id, limit)


@router.patch("/notifications/{notification_id}", response_model=NotificationOut)
def mark_read(notification_id: int, body: ReadIn, user: User = Depends(member),
              db: Session = Depends(get_db)):
    return service.set_read(db, user.user_id, notification_id, body.is_read)


@router.post("/notifications/read-all", status_code=status.HTTP_204_NO_CONTENT)
def mark_all_read(user: User = Depends(member), db: Session = Depends(get_db)):
    service.read_all(db, user.user_id)


@router.post("/me/device-tokens", status_code=status.HTTP_204_NO_CONTENT)
def add_device_token(body: DeviceTokenIn, user: User = Depends(member), db: Session = Depends(get_db)):
    service.save_device_token(db, user.user_id, body.fcm_token, body.platform)


@router.post("/me/device-tokens/remove", status_code=status.HTTP_204_NO_CONTENT)
def remove_device_token(body: DeviceTokenRemove, user: User = Depends(member), db: Session = Depends(get_db)):
    """Called by the app before logout, so the phone stops receiving this user's notifications."""
    service.delete_device_token(db, user.user_id, body.fcm_token)


def _check_token(token: str) -> tuple[int, Role]:
    with SessionLocal() as db:
        auth = get_auth(HTTPAuthorizationCredentials(scheme="Bearer", credentials=token), db)
        return auth.user.user_id, auth.user.role


def _save_location(user_id: int, data: dict) -> None:
    from app.modules.rides import schemas
    from app.modules.rides import service as rides
    body = schemas.LocationUpdate(lat=data.get("lat"), lng=data.get("lng"),
                                  recorded_at=data.get("recordedAt"))
    with SessionLocal() as db:
        rides.update_location(db, db.get(User, user_id), body)


@router.websocket("/ws")
async def websocket(ws: WebSocket):
    """First message: {"type": "auth", "token": "..."}. The token is not put in the URL because
    URLs end up in server logs. Then the server sends {"channel", "event", "data"} messages."""
    await ws.accept()
    try:
        first = await asyncio.wait_for(ws.receive_json(), AUTH_SECONDS)
        token = str(first["token"])
        user_id, role = await asyncio.to_thread(_check_token, token)
    except WebSocketDisconnect:
        return
    except (TimeoutError, AppError, ValueError, KeyError, TypeError):
        await ws.close(code=4401, reason="UNAUTHENTICATED")
        return

    entry = hub.connect(user_id)

    async def sender():
        while True:
            await ws.send_json(await entry[1].get())

    async def recheck():
        while True:  # ends with AppError after logout, expiry, suspension or block
            await asyncio.sleep(RECHECK_SECONDS)
            await asyncio.to_thread(_check_token, token)

    async def receiver():
        while True:
            try:
                msg = await ws.receive_json()
                if role == Role.driver and msg.get("type") == "driver.location":
                    await asyncio.to_thread(_save_location, user_id, msg)
            except (ValidationError, ValueError, AttributeError):
                await ws.send_json({"channel": "system", "event": "error",
                                    "data": {"code": "VALIDATION_ERROR"}})

    await ws.send_json({"channel": "system", "event": "ready", "data": {"user_id": user_id}})
    tasks = [asyncio.create_task(f()) for f in (sender, recheck, receiver)]
    try:
        done, _ = await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
        error = next(iter(done)).exception()
        if isinstance(error, AppError):
            await ws.close(code=4401, reason=error.code)
        elif error and not isinstance(error, (WebSocketDisconnect, RuntimeError)):
            raise error
    finally:
        hub.disconnect(user_id, entry)
        for t in tasks:
            t.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)

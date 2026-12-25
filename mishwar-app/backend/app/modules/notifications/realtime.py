"""Real-time events over WebSocket (FR-62).

Services queue events on the database session; they are sent only after the transaction
commits, so an app never hears about a change that was rolled back. Every event names the
users who may receive it. There is no free subscription to a ride, which keeps a driver who
left a ride from following it (FR-70).

The hub lives in memory, so the API must run as ONE process. More processes need a shared
broker such as Redis."""
import asyncio
import logging
import threading

from fastapi.encoders import jsonable_encoder
from sqlalchemy import event
from sqlalchemy.orm import Session

log = logging.getLogger("mishwar.realtime")
_KEY = "realtime_events"


class Hub:
    def __init__(self):
        self._queues: dict[int, set[tuple[asyncio.AbstractEventLoop, asyncio.Queue]]] = {}
        self._lock = threading.Lock()

    def connect(self, user_id: int) -> tuple:
        entry = (asyncio.get_running_loop(), asyncio.Queue(maxsize=200))
        with self._lock:
            self._queues.setdefault(user_id, set()).add(entry)
        return entry

    def disconnect(self, user_id: int, entry: tuple) -> None:
        with self._lock:
            entries = self._queues.get(user_id, set())
            entries.discard(entry)
            if not entries:
                self._queues.pop(user_id, None)

    def publish(self, user_id: int, message: dict) -> None:
        """Safe to call from any thread."""
        with self._lock:
            entries = list(self._queues.get(user_id, ()))
        for loop, queue in entries:
            try:
                loop.call_soon_threadsafe(self._put, queue, message)
            except RuntimeError:  # the connection's loop is already closed
                log.debug("dropped event for a closed connection")

    @staticmethod
    def _put(queue: asyncio.Queue, message: dict) -> None:
        if queue.full():  # slow client: drop the oldest, the app re-reads the ride on reconnect
            queue.get_nowait()
        queue.put_nowait(message)


hub = Hub()


def emit(db: Session, user_ids: list[int | None], channel: str, name: str, data: dict) -> None:
    message = {"channel": channel, "event": name, "data": jsonable_encoder(data)}
    queue = db.info.setdefault(_KEY, [])
    queue.extend((uid, message) for uid in dict.fromkeys(user_ids) if uid is not None)


@event.listens_for(Session, "after_commit")
def _send(db: Session) -> None:
    for uid, message in db.info.pop(_KEY, []):
        hub.publish(uid, message)


@event.listens_for(Session, "after_rollback")
def _discard(db: Session) -> None:
    db.info.pop(_KEY, None)

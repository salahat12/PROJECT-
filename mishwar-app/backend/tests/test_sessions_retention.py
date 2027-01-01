"""UC-03 3a (lock), NFR-07 (30 days without use) and NFR-11 (90 days of positions)."""
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta

import pytest
from sqlalchemy import func, select, text

from app.main import delete_old_data
from app.modules.identity.models import LoginAttempt, UserSession
from app.modules.rides.models import Ride, RideLocation
from tests.conftest import PASSWORD, auth
from tests.rides_helpers import current_offer, make_driver, register_passenger, request_ride

API = "/api/v1"
PHONE = "0591111111"


def login(client, password=PASSWORD, phone=PHONE):
    return client.post(f"{API}/auth/login", json={"phone": phone, "password": password})


def age(db, table, column, **delta):
    db.execute(text(f"UPDATE {table} SET {column} = {column} - :d"), {"d": timedelta(**delta)})
    db.commit()


def test_fifth_wrong_password_locks_for_15_minutes(client, db, passenger_token):
    answers = [login(client, "wrong1234") for _ in range(5)]
    assert [r.status_code for r in answers] == [401] * 5
    assert len({r.text for r in answers}) == 1  # the same generic error each time
    locked = login(client)  # even the right password
    assert locked.status_code == 429 and locked.json()["error"]["code"] == "LOGIN_LOCKED"
    until = datetime.fromisoformat(locked.json()["error"]["details"]["until"])
    assert timedelta(minutes=14) < until - datetime.now(UTC) <= timedelta(minutes=15)
    # a session that is already open goes on working
    assert client.get(f"{API}/me", headers=auth(passenger_token)).status_code == 200

    age(db, "login_attempts", "attempted_at", minutes=14)
    assert login(client).status_code == 429
    age(db, "login_attempts", "attempted_at", minutes=1, seconds=1)
    assert login(client).status_code == 200


def test_attempts_while_locked_do_not_make_the_lock_longer(client, db, passenger_token):
    for _ in range(5):
        login(client, "wrong1234")
    for _ in range(3):
        assert login(client, "wrong1234").status_code == 429
    age(db, "login_attempts", "attempted_at", minutes=15, seconds=1)
    assert login(client, "wrong1234").status_code == 401


def test_failures_spread_over_more_than_15_minutes_do_not_lock(client, db, passenger_token):
    for _ in range(4):
        login(client, "wrong1234")
    age(db, "login_attempts", "attempted_at", minutes=16)
    assert login(client, "wrong1234").status_code == 401
    assert login(client).status_code == 200


def test_right_password_clears_the_count(client, passenger_token):
    for _ in range(3):
        for _ in range(4):
            assert login(client, "wrong1234").status_code == 401
        assert login(client).status_code == 200


def test_unknown_number_behaves_the_same_and_others_are_not_locked(client, passenger_token):
    for _ in range(5):
        assert login(client, phone="0597777777").status_code == 401
    assert login(client, phone="0597777777").status_code == 429
    assert login(client).status_code == 200


def test_parallel_guesses_do_not_pass_the_limit(client, passenger_token):
    with ThreadPoolExecutor(10) as pool:
        codes = list(pool.map(lambda _: login(client, "wrong1234").status_code, range(10)))
    assert sorted(codes) == [401] * 5 + [429] * 5


def test_session_ends_after_30_days_without_use(client, db, passenger_token):
    me = lambda: client.get(f"{API}/me", headers=auth(passenger_token)).status_code  # noqa: E731
    for _ in range(3):  # used every 29 days: still open after 87
        age(db, "sessions", "last_used_at", days=29)
        assert me() == 200
    age(db, "sessions", "last_used_at", days=30)
    assert me() == 401


def test_logout_ends_only_that_session(client, passenger_token):
    other = login(client).json()["access_token"]
    assert client.post(f"{API}/auth/logout", headers=auth(other)).status_code == 204
    assert client.get(f"{API}/me", headers=auth(other)).status_code == 401
    assert client.get(f"{API}/me", headers=auth(passenger_token)).status_code == 200


def test_websocket_refuses_an_idle_session(client, db, passenger_token):
    from starlette.websockets import WebSocketDisconnect
    age(db, "sessions", "last_used_at", days=31)
    with client.websocket_connect(f"{API}/ws") as ws, pytest.raises(WebSocketDisconnect) as e:
        ws.send_json({"type": "auth", "token": passenger_token})
        ws.receive_json()
    assert e.value.code == 4401


def test_old_data_is_deleted(client, db, admin_token):
    (driver, _), passenger = make_driver(client, admin_token, 1), register_passenger(client)
    ride = request_ride(client, passenger)
    offer = current_offer(client, driver)
    assert client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(driver)).status_code == 200
    now = datetime.now(UTC)
    for days in (91, 89):
        db.add(RideLocation(ride_id=ride["ride_id"], driver_id=db.get(Ride, ride["ride_id"]).driver_id,
                            point="SRID=4326;POINT(35.2 31.9)", recorded_at=now - timedelta(days=days)))
    db.add(LoginAttempt(phone="+970591111111", attempted_at=now - timedelta(minutes=31)))
    db.add(UserSession(jti="old", user_id=1, created_at=now, last_used_at=now - timedelta(days=30)))
    db.commit()
    open_sessions = db.scalar(select(func.count()).select_from(UserSession)) - 1

    gone = delete_old_data(now)
    assert gone["ride positions"] == 1 and gone["ended sessions and log-in attempts"] == 2
    db.expire_all()
    left = db.scalars(select(RideLocation.recorded_at)).all()
    assert all(at > now - timedelta(days=90) for at in left) and now - timedelta(days=89) in left
    assert db.get(Ride, ride["ride_id"]) is not None  # only its route is deleted
    assert db.scalar(select(func.count()).select_from(UserSession)) == open_sessions

"""Build Step 3: ratings (FR-76 to FR-79), notifications (FR-81 to FR-83), real-time events (FR-62),
and the database rules that protect offers and money when requests arrive together."""
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import func, select, text
from sqlalchemy.exc import DBAPIError
from starlette.websockets import WebSocketDisconnect

from app.core.errors import AppError
from app.db.session import SessionLocal
from app.modules.identity.models import User
from app.modules.notifications import router as ws_module
from app.modules.ratings.router import RatingIn, rate_ride
from app.modules.rides.models import RideOffer
from tests.conftest import auth, driver_payload
from tests.rides_helpers import (
    API,
    DROPOFF,
    PICKUP,
    current_offer,
    make_driver,
    register_passenger,
    request_ride,
)


def _accept(client, d):
    offer = current_offer(client, d)
    r = client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    assert r.status_code == 200, r.text


def _completed(client, admin_token, p=None, d=None):
    p = p or register_passenger(client)
    d = d or make_driver(client, admin_token, 1)[0]
    rid = request_ride(client, p)["ride_id"]
    _accept(client, d)
    for step in ("arrived", "start", "complete"):
        assert client.post(f"{API}/rides/{rid}/{step}", headers=auth(d)).status_code == 200
    return p, d, rid


def _types(client, token):
    return [n["type"] for n in client.get(f"{API}/notifications", headers=auth(token)).json()]


# ---------- ratings ----------

def test_both_parties_rate_once_and_average_updates(client, admin_token):
    p, d, rid = _completed(client, admin_token)
    url = f"{API}/rides/{rid}/ratings"
    assert client.post(url, headers=auth(p), json={"stars": 5, "comment": "great"}).status_code == 201
    assert client.post(url, headers=auth(d), json={"stars": 4}).status_code == 201
    r = client.post(url, headers=auth(p), json={"stars": 1})
    assert r.status_code == 409 and r.json()["error"]["code"] == "ALREADY_RATED"
    _, _, second = _completed(client, admin_token, p, d)
    client.post(f"{API}/rides/{second}/ratings", headers=auth(p), json={"stars": 2})
    me = client.get(f"{API}/me", headers=auth(d)).json()
    assert me["avg_rating"] == 3.5 and me["rating_count"] == 2
    mine = client.get(f"{API}/me/ratings", headers=auth(d)).json()
    assert [(x["stars"], x["comment"]) for x in mine] == [(2, None), (5, "great")]
    assert "rater_id" not in mine[0]


def test_rating_rules(client, admin_token, db):
    p = register_passenger(client)
    d, _ = make_driver(client, admin_token, 1)
    rid = request_ride(client, p)["ride_id"]
    url = f"{API}/rides/{rid}/ratings"
    r = client.post(url, headers=auth(p), json={"stars": 5})
    assert r.status_code == 409 and r.json()["error"]["code"] == "RIDE_NOT_COMPLETED"
    _accept(client, d)
    for step in ("arrived", "start", "complete"):
        client.post(f"{API}/rides/{rid}/{step}", headers=auth(d))
    assert client.post(url, headers=auth(p), json={"stars": 6}).status_code == 422
    assert client.post(url, headers=auth(p), json={"stars": 5, "comment": "x" * 201}).status_code == 422
    stranger = register_passenger(client, "0591111119", "Someone Else")
    assert client.post(url, headers=auth(stranger), json={"stars": 5}).status_code == 404
    uid = client.get(f"{API}/me", headers=auth(p)).json()["user_id"]
    with pytest.raises(AppError) as e:
        rate_ride(db, db.get(User, uid), rid, RatingIn(stars=5), now=datetime.now(UTC) + timedelta(hours=25))
    assert e.value.code == "RATING_CLOSED"


# ---------- notifications ----------

def test_each_event_notifies_the_right_user_once(client, admin_token):
    p, d, _ = _completed(client, admin_token)
    assert _types(client, p) == ["trip_completed", "trip_started", "driver_arrived", "ride_accepted"]
    assert _types(client, d) == ["trip_completed", "offer_new", "application_approved"]


def test_cancel_and_no_driver_notifications(client, admin_token):
    p = register_passenger(client)
    d, _ = make_driver(client, admin_token, 1)
    rid = request_ride(client, p)["ride_id"]
    _accept(client, d)
    client.post(f"{API}/rides/{rid}/cancel", headers=auth(p), json={})
    assert _types(client, d)[0] == "ride_cancelled" and "ride_cancelled" not in _types(client, p)
    second = request_ride(client, p)["ride_id"]
    _accept(client, d)
    client.post(f"{API}/rides/{second}/cancel", headers=auth(d), json={})     # nobody else is online
    assert _types(client, p)[:2] == ["no_driver_found", "driver_cancelled"]


def test_account_notifications(client, admin_token):
    t = client.post(f"{API}/auth/register/driver", json=driver_payload()).json()
    client.post(f"{API}/admin/drivers/{t['user_id']}/reject", headers=auth(admin_token),
                json={"reason": "licence photo is unclear"})
    n = client.get(f"{API}/notifications", headers=auth(t["access_token"])).json()[0]
    assert n["type"] == "application_rejected" and "licence photo is unclear" in n["body"]


def test_read_state_and_privacy(client, admin_token):
    p, d, _ = _completed(client, admin_token)
    n = client.get(f"{API}/notifications?limit=1", headers=auth(p)).json()[0]
    url = f"{API}/notifications/{n['notification_id']}"
    assert client.patch(url, headers=auth(d), json={"is_read": True}).status_code == 404
    assert client.patch(url, headers=auth(p), json={"is_read": True}).json()["is_read"] is True
    page = client.get(f"{API}/notifications?before_id={n['notification_id']}", headers=auth(p)).json()
    assert len(page) == 3 and all(x["notification_id"] < n["notification_id"] for x in page)
    client.post(f"{API}/notifications/read-all", headers=auth(p))
    assert all(x["is_read"] for x in client.get(f"{API}/notifications", headers=auth(p)).json())


def test_device_token_moves_to_the_last_login(client, admin_token, db):
    a, b = register_passenger(client), register_passenger(client, "0591111112")
    body = {"fcm_token": "token-of-one-phone", "platform": "android"}
    for t in (a, b):
        assert client.post(f"{API}/me/device-tokens", headers=auth(t), json=body).status_code == 204
    owner = client.get(f"{API}/me", headers=auth(b)).json()["user_id"]
    assert db.execute(text("SELECT user_id FROM device_tokens")).scalars().all() == [owner]
    client.post(f"{API}/me/device-tokens/remove", headers=auth(b), json={"fcm_token": body["fcm_token"]})
    db.rollback()
    assert db.execute(text("SELECT count(*) FROM device_tokens")).scalar() == 0


# ---------- WebSocket ----------

def _login_ws(ws, token):
    ws.send_json({"type": "auth", "token": token})
    assert ws.receive_json()["event"] == "ready"


def _until(ws, name):
    for _ in range(10):
        m = ws.receive_json()
        if m["event"] == name:
            return m
    raise AssertionError(f"{name} not received")


def test_events_reach_driver_and_passenger(client, admin_token):
    p = register_passenger(client)
    d, did = make_driver(client, admin_token, 1)
    with client.websocket_connect(f"{API}/ws") as pw, client.websocket_connect(f"{API}/ws") as dw:
        _login_ws(pw, p)
        _login_ws(dw, d)
        rid = request_ride(client, p)["ride_id"]
        offer = _until(dw, "offer.new")
        assert offer["channel"] == f"driver:{did}" and offer["data"]["ride_id"] == rid
        _accept(client, d)
        while _until(pw, "ride.status")["data"]["status"] != "accepted":
            pass
        dw.send_json({"type": "driver.location", "lat": 31.905, "lng": 35.204})
        loc = _until(pw, "driver.location")
        assert (loc["data"]["lat"], loc["data"]["lng"]) == (31.905, 35.204)
        dw.send_json({"type": "driver.location", "lat": 999, "lng": 35.204})
        assert _until(dw, "error")["data"]["code"] == "VALIDATION_ERROR"


def test_ws_refuses_bad_token(client):
    with client.websocket_connect(f"{API}/ws") as ws:
        ws.send_json({"type": "auth", "token": "nope"})
        with pytest.raises(WebSocketDisconnect) as e:
            ws.receive_json()
        assert e.value.code == 4401


def test_ws_closes_after_logout(client, monkeypatch):
    monkeypatch.setattr(ws_module, "RECHECK_SECONDS", 0.2)
    p = register_passenger(client)
    with client.websocket_connect(f"{API}/ws") as ws:
        _login_ws(ws, p)
        client.post(f"{API}/auth/logout", headers=auth(p))
        with pytest.raises(WebSocketDisconnect) as e:
            ws.receive_json()
        assert e.value.code == 4401


# ---------- requests at the same moment ----------

def test_simultaneous_accepts_assign_once(client, admin_token):
    p = register_passenger(client)
    d, _ = make_driver(client, admin_token, 1)
    request_ride(client, p)
    oid = current_offer(client, d)["offer_id"]
    with ThreadPoolExecutor(6) as ex:
        codes = list(ex.map(lambda _: client.post(f"{API}/offers/{oid}/accept", headers=auth(d)).status_code,
                            range(6)))
    assert sorted(codes) == [200] + [410] * 5


def test_two_riders_never_share_one_drivers_attention(client, admin_token):
    """Several passengers ask at once with two drivers online: one open offer per driver."""
    riders = [register_passenger(client, f"059111112{n}") for n in range(5)]
    for n in (1, 2):
        make_driver(client, admin_token, n)
    body = {"pickup": PICKUP, "dropoff": DROPOFF, "vehicle_type_id": 1, "quoted_fare": "3.40"}
    with ThreadPoolExecutor(5) as ex:
        rs = list(ex.map(lambda t: client.post(f"{API}/rides", headers=auth(t), json=body), riders))
    assert [r.status_code for r in rs] == [201] * 5
    states = sorted(r.json()["status"] for r in rs)
    assert states == ["no_driver_found"] * 3 + ["searching"] * 2
    with SessionLocal() as s:
        per_driver = s.execute(select(func.count()).select_from(RideOffer).group_by(RideOffer.driver_id))
        assert per_driver.scalars().all() == [1, 1]


def test_money_is_locked_after_completion(client, admin_token, db):
    _, _, rid = _completed(client, admin_token)
    for sql in ("UPDATE rides SET locked_fare = 99", "UPDATE rides SET commission_amount = 0",
                "UPDATE payments SET amount = 99"):
        with pytest.raises(DBAPIError):
            db.execute(text(f"{sql} WHERE ride_id = {rid}"))
        db.rollback()


def test_location_time_rules(client, admin_token):
    p = register_passenger(client)
    d, _ = make_driver(client, admin_token, 1)
    rid = request_ride(client, p)["ride_id"]
    _accept(client, d)

    def send(lat, at):
        return client.post(f"{API}/driver/location", headers=auth(d),
                           json={"lat": lat, "lng": 35.204, "recorded_at": at}).status_code
    now = datetime.now(UTC)
    assert send(31.900, "2026-12-25T10:00:00") == 422                              # no time zone
    assert send(31.901, (now + timedelta(days=1)).isoformat()) == 204               # clock runs ahead
    assert send(31.902, datetime.now(UTC).isoformat()) == 204                       # still accepted
    assert send(31.903, (now - timedelta(minutes=5)).isoformat()) == 204            # buffered point
    loc = client.get(f"{API}/rides/{rid}/location", headers=auth(p)).json()
    assert Decimal(str(loc["lat"])).quantize(Decimal("0.001")) == Decimal("31.902")

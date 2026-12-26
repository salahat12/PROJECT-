"""Ride request, state machine, cancellation, tracking and cash payment
(FR-36 to FR-45, FR-53 to FR-70; UC-05, UC-07 to UC-11)."""
from datetime import UTC, datetime, timedelta
from decimal import Decimal

from app.modules.identity.models import User
from app.modules.rides import service
from app.modules.rides.models import Ride
from app.modules.rides.schemas import CancelRequest
from tests.conftest import auth
from tests.rides_helpers import (
    API,
    DROPOFF,
    PICKUP,
    current_offer,
    make_driver,
    register_passenger,
    request_ride,
)


def _accepted_ride(client, admin_token):
    p = register_passenger(client)
    d, did = make_driver(client, admin_token, 1)
    ride = request_ride(client, p)
    offer = current_offer(client, d)
    r = client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    assert r.status_code == 200, r.text
    return p, d, did, ride["ride_id"]


def test_full_trip_with_cash_payment(client, admin_token):
    p, d, _, rid = _accepted_ride(client, admin_token)
    for step, state in (("arrived", "driver_arrived"), ("start", "in_progress"), ("complete", "completed")):
        r = client.post(f"{API}/rides/{rid}/{step}", headers=auth(d))
        assert r.status_code == 200 and r.json()["status"] == state, r.text
    body = r.json()
    assert body["payment"]["status"] == "pending" and Decimal(body["payment"]["amount"]) == Decimal("3.40")
    assert Decimal(body["commission_amount"]) == Decimal("0.34")          # 10 % placeholder rate
    r = client.post(f"{API}/rides/{rid}/payment/confirm", headers=auth(d))
    assert r.json()["payment"]["status"] == "paid"
    seen = client.get(f"{API}/rides/{rid}", headers=auth(p)).json()
    assert seen["payment"]["status"] == "paid" and seen["commission_amount"] is None
    assert [h["to_status"] for h in seen["history"]] == [
        "requested", "searching", "accepted", "driver_arrived", "in_progress", "completed"]
    today = client.get(f"{API}/driver/today", headers=auth(d)).json()
    assert today["completed_rides"] == 1 and Decimal(today["total_fares"]) == Decimal("3.40")


def test_matched_driver_details(client, admin_token):
    p, _, _, rid = _accepted_ride(client, admin_token)
    drv = client.get(f"{API}/rides/{rid}", headers=auth(p)).json()["driver"]
    assert drv["full_name"] == "Driver 1" and drv["plate_number"] == "0-1201-56"
    assert Decimal(drv["distance_km"]) == Decimal("0.11")
    assert drv["vehicle_type"] == "Car 4" and drv["make_model"] == "Skoda Octavia"


def test_single_active_ride(client, admin_token):
    p = register_passenger(client)
    make_driver(client, admin_token, 1)
    request_ride(client, p)
    r = client.post(f"{API}/rides", headers=auth(p), json={
        "pickup": PICKUP, "dropoff": DROPOFF, "vehicle_type_id": 1, "quoted_fare": "3.40"})
    assert r.status_code == 409 and r.json()["error"]["code"] == "ACTIVE_RIDE_EXISTS"


def test_changed_fare_needs_confirmation(client, admin_token, fake_router):
    p = register_passenger(client)
    make_driver(client, admin_token, 1)
    fake_router.distance_km = 13.0                     # road distance changed after the quote
    body = {"pickup": PICKUP, "dropoff": DROPOFF, "vehicle_type_id": 1, "quoted_fare": "3.40"}
    r = client.post(f"{API}/rides", headers=auth(p), json=body)
    assert r.status_code == 409 and r.json()["error"]["code"] == "FARE_CHANGED"
    assert r.json()["error"]["details"]["new_fare"] == "4.90"           # F3
    assert client.get(f"{API}/rides", headers=auth(p)).json() == []     # no ride, no driver contacted
    r = client.post(f"{API}/rides", headers=auth(p), json={**body, "accept_new_fare": True})
    assert r.status_code == 201 and Decimal(r.json()["locked_fare"]) == Decimal("4.90")
    assert Decimal(r.json()["quoted_fare"]) == Decimal("3.40")


def test_passenger_cancel_withdraws_offer(client, admin_token):
    p = register_passenger(client)
    d, _ = make_driver(client, admin_token, 1)
    rid = request_ride(client, p)["ride_id"]
    offer = current_offer(client, d)
    r = client.post(f"{API}/rides/{rid}/cancel", headers=auth(p), json={"reason": "changed my mind"})
    assert r.status_code == 200 and r.json()["status"] == "cancelled"
    assert current_offer(client, d) is None
    r = client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    assert r.status_code == 410


def test_driver_cancel_returns_to_searching_and_excludes_driver(client, admin_token):
    p, d1, did1, rid = _accepted_ride(client, admin_token)
    d2, did2 = make_driver(client, admin_token, 2)
    r = client.post(f"{API}/rides/{rid}/cancel", headers=auth(d1), json={"reason": "car problem"})
    assert r.status_code == 200 and r.json()["status"] == "searching" and r.json()["driver"] is None
    assert current_offer(client, d1) is None
    assert current_offer(client, d2)["ride_id"] == rid


def test_no_show_only_after_wait(client, admin_token, db):
    _, d, did, rid = _accepted_ride(client, admin_token)
    client.post(f"{API}/rides/{rid}/arrived", headers=auth(d))
    r = client.post(f"{API}/rides/{rid}/cancel", headers=auth(d), json={"no_show": True})
    assert r.status_code == 409 and r.json()["error"]["code"] == "NO_SHOW_TOO_EARLY"
    later = datetime.now(UTC) + timedelta(minutes=6)
    ride = service.cancel(db, db.get(User, did), rid, CancelRequest(no_show=True), now=later)
    assert ride.status == "cancelled" and ride.cancel_reason == "no-show"


def test_invalid_transitions_and_wrong_driver(client, admin_token):
    p, d, _, rid = _accepted_ride(client, admin_token)
    r = client.post(f"{API}/rides/{rid}/start", headers=auth(d))                 # before Arrived
    assert r.status_code == 409 and r.json()["error"]["code"] == "INVALID_TRANSITION"
    other, _ = make_driver(client, admin_token, 2)
    r = client.post(f"{API}/rides/{rid}/arrived", headers=auth(other))
    assert r.status_code == 403
    r = client.post(f"{API}/rides/{rid}/arrived", headers=auth(p))
    assert r.status_code == 403                                                    # passenger
    client.post(f"{API}/rides/{rid}/arrived", headers=auth(d))
    client.post(f"{API}/rides/{rid}/start", headers=auth(d))
    r = client.post(f"{API}/rides/{rid}/cancel", headers=auth(p), json={})
    assert r.status_code == 409                                                    # no cancel in trip
    client.post(f"{API}/rides/{rid}/complete", headers=auth(d))
    r = client.post(f"{API}/rides/{rid}/arrived", headers=auth(d))
    assert r.status_code == 409 and r.json()["error"]["code"] == "RIDE_CLOSED"


def test_double_accept_assigns_once(client, admin_token):
    p = register_passenger(client)
    d, _ = make_driver(client, admin_token, 1)
    request_ride(client, p)
    offer = current_offer(client, d)
    first = client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    second = client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    assert first.status_code == 200 and second.status_code == 410


def test_unapproved_driver_cannot_go_online(client, admin_token):
    from tests.conftest import driver_payload
    r = client.post(f"{API}/auth/register/driver", json=driver_payload())
    t = r.json()["access_token"]
    r = client.post(f"{API}/driver/availability", headers=auth(t),
                    json={"online": True, "lat": PICKUP["lat"], "lng": PICKUP["lng"]})
    assert r.status_code == 403 and r.json()["error"]["code"] == "DRIVER_NOT_APPROVED"


def test_tracking_only_during_ride(client, admin_token, db):
    p, d, _, rid = _accepted_ride(client, admin_token)
    r = client.post(f"{API}/driver/location", headers=auth(d), json={"lat": 31.9050, "lng": 35.2040})
    assert r.status_code == 204
    loc = client.get(f"{API}/rides/{rid}/location", headers=auth(p)).json()
    assert abs(loc["lat"] - 31.9050) < 1e-6 and abs(loc["lng"] - 35.2040) < 1e-6
    for step in ("arrived", "start", "complete"):
        client.post(f"{API}/rides/{rid}/{step}", headers=auth(d))
    r = client.get(f"{API}/rides/{rid}/location", headers=auth(p))
    assert r.status_code == 410
    stranger = register_passenger(client, "0591111119", "Someone Else")
    assert client.get(f"{API}/rides/{rid}", headers=auth(stranger)).status_code == 404


def test_route_follows_the_part_of_the_ride(client, admin_token):
    p, d, _, rid = _accepted_ride(client, admin_token)
    url = f"{API}/rides/{rid}/route"
    assert client.get(url, headers=auth(d)).json()["leg"] == "pickup"
    client.post(f"{API}/rides/{rid}/arrived", headers=auth(d))
    client.post(f"{API}/rides/{rid}/start", headers=auth(d))
    assert client.get(url, headers=auth(p)).json()["leg"] == "dropoff"
    client.post(f"{API}/rides/{rid}/complete", headers=auth(d))
    assert client.get(url, headers=auth(d)).status_code == 410


def test_offer_screen_fields(client, admin_token):
    p = register_passenger(client)
    d, _ = make_driver(client, admin_token, 1)
    request_ride(client, p)
    o = current_offer(client, d)
    assert o["passenger_name"] == "Test Passenger" and o["payment_method"] == "cash"
    assert Decimal(o["locked_fare"]) == Decimal("3.40") and o["currency"] == "ILS"
    assert Decimal(o["pickup_distance_km"]) == Decimal("0.11")       # 0.001 degree of latitude
    assert o["expires_at"]


def test_not_paid_is_flagged(client, admin_token, db):
    _, d, _, rid = _accepted_ride(client, admin_token)
    for step in ("arrived", "start", "complete"):
        client.post(f"{API}/rides/{rid}/{step}", headers=auth(d))
    r = client.post(f"{API}/rides/{rid}/payment/flag", headers=auth(d))
    assert r.json()["payment"]["flagged"] is True and r.json()["payment"]["status"] == "pending"
    db.expire_all()
    assert db.get(Ride, rid).payment.flagged


def test_passenger_can_call_the_driver_only_during_the_ride(client, admin_token, passenger_token):
    d, _ = make_driver(client, admin_token, 1)
    rid = request_ride(client, passenger_token)["ride_id"]

    def ride():
        return client.get(f"{API}/rides/{rid}", headers=auth(passenger_token)).json()

    assert ride()["driver"] is None
    offer = current_offer(client, d)
    client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    assert ride()["driver"]["phone"] == "+970562222201"
    for step in ("arrived", "start"):
        client.post(f"{API}/rides/{rid}/{step}", headers=auth(d))
        assert ride()["driver"]["phone"]
    client.post(f"{API}/rides/{rid}/complete", headers=auth(d))
    assert ride()["driver"]["full_name"] and ride()["driver"]["phone"] is None

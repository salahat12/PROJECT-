"""Matching in rotation (FR-47 to FR-51, FR-57) and Appendix 3-B cases M1 to M4."""
from datetime import UTC, datetime, timedelta

from sqlalchemy import select

from app.modules.identity.models import Driver
from app.modules.rides import matching, service
from app.modules.rides.models import OfferResponse, Ride, RideOffer, RideStatus
from tests.conftest import auth
from tests.rides_helpers import API, PICKUP, current_offer, make_driver, register_passenger, request_ride

# about 111 m per 0.001 degree of latitude
KM = 0.009


def _set_last_offer(db, uid, when):
    db.get(Driver, uid).last_offer_at = when
    db.commit()


def _offer_order(db, ride_id):
    return [o.driver_id for o in db.scalars(select(RideOffer).where(RideOffer.ride_id == ride_id)
                                            .order_by(RideOffer.offer_order))]


def test_m1_rotation_oldest_offer_first(client, admin_token, db):
    now = datetime.now(UTC)
    _, a = make_driver(client, admin_token, 1, lat=PICKUP["lat"] + 1.0 * KM)
    _, b = make_driver(client, admin_token, 2, lat=PICKUP["lat"] + 2.5 * KM)
    _, c = make_driver(client, admin_token, 3, lat=PICKUP["lat"] + 0.5 * KM)
    _set_last_offer(db, a, now - timedelta(minutes=10))
    _set_last_offer(db, c, now - timedelta(minutes=40))
    # B never offered today; A offered more recently than C -> B, C, A
    ride = request_ride(client, register_passenger(client))
    rid = ride["ride_id"]
    db.expire_all()
    r = db.get(Ride, rid)
    order = [d for d, _ in matching.eligible_drivers(db, r, now)]
    assert _offer_order(db, rid) == [b]           # B got the first offer
    assert order == [c, a]                        # B excluded now (already offered); C then A


def test_m2_tie_broken_by_distance(client, admin_token, db):
    same = datetime.now(UTC) - timedelta(minutes=5)
    _, a = make_driver(client, admin_token, 1, lat=PICKUP["lat"] + 2.0 * KM)
    _, b = make_driver(client, admin_token, 2, lat=PICKUP["lat"] + 1.0 * KM)
    _set_last_offer(db, a, same)
    _set_last_offer(db, b, same)
    ride = request_ride(client, register_passenger(client))
    db.expire_all()
    assert _offer_order(db, ride["ride_id"]) == [b]


def test_m3_no_eligible_driver(client, admin_token, db):
    make_driver(client, admin_token, 1, online=False)                 # A offline
    tb, b = make_driver(client, admin_token, 2)                         # B will be on a ride
    make_driver(client, admin_token, 3, vehicle_type_id=2)              # C wrong type
    make_driver(client, admin_token, 4, lat=PICKUP["lat"] + 5 * KM)     # D too far (R = 3 km)
    first = request_ride(client, register_passenger(client, "0591111112"))
    offer = current_offer(client, tb)
    assert offer["ride_id"] == first["ride_id"]
    assert client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(tb)).status_code == 200
    ride = request_ride(client, register_passenger(client))
    assert ride["status"] == RideStatus.no_driver_found


def test_m4_reject_timeout_accept(client, admin_token, db):
    t0 = datetime.now(UTC)
    ta, a = make_driver(client, admin_token, 1, lat=PICKUP["lat"] + 0.3 * KM)
    tb, b = make_driver(client, admin_token, 2, lat=PICKUP["lat"] + 0.6 * KM)
    tc, c = make_driver(client, admin_token, 3, lat=PICKUP["lat"] + 0.9 * KM)
    ride = request_ride(client, register_passenger(client))
    rid = ride["ride_id"]
    # A rejects
    oa = current_offer(client, ta)
    assert client.post(f"{API}/offers/{oa['offer_id']}/reject", headers=auth(ta)).status_code == 204
    # B times out
    ob = current_offer(client, tb)
    assert ob["ride_id"] == rid
    assert matching.sweep(db, now=datetime.now(UTC) + timedelta(seconds=21)) == 1
    # C accepts
    oc = current_offer(client, tc)
    r = client.post(f"{API}/offers/{oc['offer_id']}/accept", headers=auth(tc))
    assert r.status_code == 200 and r.json()["status"] == "accepted"
    assert r.json()["driver"]["plate_number"] == "0-1203-56"
    db.expire_all()
    q = select(RideOffer).where(RideOffer.ride_id == rid).order_by(RideOffer.offer_order)
    offers = list(db.scalars(q))
    assert [(o.driver_id, o.response) for o in offers] == [
        (a, OfferResponse.rejected), (b, OfferResponse.timeout), (c, OfferResponse.accepted)]
    assert all(db.get(Driver, d).last_offer_at >= t0 for d in (a, b, c))


def test_max_offers_then_no_driver_found(client, admin_token, db):
    tokens = [make_driver(client, admin_token, n, lat=PICKUP["lat"] + 0.1 * n * KM)[0] for n in range(1, 7)]
    ride = request_ride(client, register_passenger(client))
    for _ in range(5):
        offer = next(o for o in (current_offer(client, t) for t in tokens) if o)
        tok = tokens[[current_offer(client, t) for t in tokens].index(offer)]
        client.post(f"{API}/offers/{offer['offer_id']}/reject", headers=auth(tok))
    db.expire_all()
    assert db.get(Ride, ride["ride_id"]).status == RideStatus.no_driver_found     # N = 5
    assert len(_offer_order(db, ride["ride_id"])) == 5


def test_late_accept_is_refused(client, admin_token, db):
    ta, _ = make_driver(client, admin_token, 1)
    request_ride(client, register_passenger(client))
    offer = current_offer(client, ta)
    late = datetime.now(UTC) + timedelta(seconds=25)
    db.expire_all()
    from app.modules.identity.models import User
    try:
        service.accept_offer(db, db.get(User, offer and db.get(RideOffer, offer["offer_id"]).driver_id),
                             offer["offer_id"], now=late)
        raise AssertionError("expected 410")
    except Exception as e:  # AppError
        assert getattr(e, "code", "") == "OFFER_EXPIRED"

"""Admin dashboard (FR-86, FR-88 to FR-91, UC-15 to UC-18)."""
from datetime import UTC, datetime, timedelta
from decimal import Decimal

from app.modules.rides import fares
from tests.conftest import auth, driver_payload
from tests.rides_helpers import API, current_offer, make_driver, register_passenger, request_ride


def _get(client, token, path, code=200):
    r = client.get(f"{API}/admin/{path}", headers=auth(token))
    assert r.status_code == code, r.text
    return r.json()


def _act(client, token, uid, **body):
    return client.post(f"{API}/admin/users/{uid}/actions", headers=auth(token), json=body)


def test_pilot_prices():
    """The prices of migration 0004: 3 km is 12.50, and 14.80 for the comfort car."""
    assert fares.fare("5.00", "2.50", 3, "1.0", "0.10") == Decimal("12.50")
    assert fares.fare("5.00", "2.50", 3, "1.3", "0.10") == Decimal("14.80")
    assert fares.commission("12.50", "0") == Decimal("0.00")


def test_only_admins(client, admin_token):
    p = register_passenger(client)
    d, _ = make_driver(client, admin_token, 1)
    for path in ("overview", "rides", "rides/1/offers", "users", "users/1", "fare-settings/history", "audit",
                 "drivers"):
        for token in (p, d):
            _get(client, token, path, 403)
        assert client.get(f"{API}/admin/{path}").status_code == 401


def test_overview_and_monitoring(client, admin_token):
    p, p2 = register_passenger(client), register_passenger(client, "0591111112", "Second Rider")
    d, did = make_driver(client, admin_token, 1)
    client.post(f"{API}/auth/register/driver", json=driver_payload())
    rid = request_ride(client, p)["ride_id"]
    none = request_ride(client, p2)["ride_id"]                         # the only driver is busy answering
    o = _get(client, admin_token, "overview")
    assert o == {"pending_drivers": 1, "online_drivers": 1, "active_rides": 1, "completed_today": 0,
                 "unpaid_rides": 0}
    assert [r["ride_id"] for r in _get(client, admin_token, "rides?active=true")] == [rid]
    assert [r["ride_id"] for r in _get(client, admin_token, "rides?status=no_driver_found")] == [none]
    offer = current_offer(client, d)
    client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    offers = _get(client, admin_token, f"rides/{rid}/offers")
    assert [(x["driver_id"], x["response"]) for x in offers] == [(did, "accepted")]
    for step in ("arrived", "start", "complete", "payment/flag"):
        client.post(f"{API}/rides/{rid}/{step}", headers=auth(d))
    assert [r["ride_id"] for r in _get(client, admin_token, "rides?unpaid=true")] == [rid]
    assert len(_get(client, admin_token, f"rides?user_id={did}")) == 1
    assert _get(client, admin_token, "rides?day=2020-01-01") == []
    o = _get(client, admin_token, "overview")
    assert (o["active_rides"], o["completed_today"], o["unpaid_rides"]) == (0, 1, 1)


def test_find_users(client, admin_token):
    register_passenger(client, "0591111112", "Salma Hamdan")
    register_passenger(client, "0591111113", "Percent % Name")
    make_driver(client, admin_token, 1, online=False)

    def names(q):
        return [u["full_name"] for u in _get(client, admin_token, "users?" + q)]
    assert names("q=salma") == ["Salma Hamdan"]
    assert names("q=0591111112") == ["Salma Hamdan"]
    assert names("q=%25") == ["Percent % Name"]                         # not a wildcard
    assert names("role=driver") == ["Driver 1"]
    assert "Admin One" not in names("")


def test_actions_history_notifications_and_audit(client, admin_token):
    p = register_passenger(client)
    uid = client.get(f"{API}/me", headers=auth(p)).json()["user_id"]
    assert _act(client, admin_token, uid, action="warning", reason="late to pickup").status_code == 201
    n = client.get(f"{API}/notifications", headers=auth(p)).json()[0]
    assert n["type"] == "account_warning" and n["body"] == "late to pickup"
    end = (datetime.now(UTC) + timedelta(days=2)).isoformat()
    suspend = {"action": "suspension", "reason": "repeated"}
    r = _act(client, admin_token, uid, **suspend, end_at="2030-01-01T00:00:00")
    assert r.status_code == 422                                        # a time without a zone is ambiguous
    assert _act(client, admin_token, uid, **suspend, end_at=end).status_code == 201
    assert client.get(f"{API}/me", headers=auth(p)).status_code == 403
    _act(client, admin_token, uid, action="lift", reason="reviewed")
    u = _get(client, admin_token, f"users/{uid}")
    assert [a["action"] for a in u["actions"]] == ["lift", "suspension", "warning"]
    assert u["status"] == "active"
    make_driver(client, admin_token, 1, online=False)
    client.post(f"{API}/admin/fare-settings", headers=auth(admin_token), json={
        "base_fare": "6", "price_per_km": "2", "rounding_step": "0.5", "commission_rate": "0"})
    log = _get(client, admin_token, "audit")
    assert [x["kind"] for x in log] == ["fare_settings", "driver_approved", "lift", "suspension", "warning"]
    assert all(x["admin_name"] == "Admin One" for x in log)
    assert [Decimal(f["base_fare"]) for f in _get(client, admin_token, "fare-settings/history")][0] == 6


def test_nobody_is_blocked_during_a_ride(client, admin_token):
    p = register_passenger(client)
    d, did = make_driver(client, admin_token, 1)
    rid = request_ride(client, p)["ride_id"]
    offer = current_offer(client, d)
    client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    r = _act(client, admin_token, did, action="block", reason="complaint")
    assert r.status_code == 409 and r.json()["error"]["code"] == "USER_ON_RIDE"
    assert _get(client, admin_token, f"users/{did}")["active_ride_id"] == rid
    assert _act(client, admin_token, did, action="warning", reason="complaint").status_code == 201
    client.post(f"{API}/rides/{rid}/cancel", headers=auth(p), json={})
    assert _act(client, admin_token, did, action="block", reason="complaint").status_code == 201


def test_application_is_decided_once(client, admin_token):
    r = client.post(f"{API}/auth/register/driver", json=driver_payload()).json()
    url = f"{API}/admin/drivers/{r['user_id']}"
    r2 = client.post(f"{url}/reject", headers=auth(admin_token), json={"reason": "unclear"})
    assert r2.status_code == 204
    assert client.post(f"{url}/approve", headers=auth(admin_token)).status_code == 409
    assert [x["user_id"] for x in _get(client, admin_token, "drivers?status=rejected")] == [r["user_id"]]
    assert _get(client, admin_token, "drivers") == []

"""Fixed fare (FR-32 to FR-35, FR-41) and Appendix 3-B cases F1 to F4."""
from decimal import Decimal

from app.modules.rides import fares
from tests.conftest import auth
from tests.rides_helpers import API, DROPOFF, PICKUP, register_passenger


def test_formula_appendix_3b():
    # F1, F2, F3 before rounding
    assert fares.raw_fare("1.00", "0.30", 8, "1.0") == Decimal("3.400")
    assert fares.raw_fare("1.00", "0.30", 8, "1.3") == Decimal("4.1200")
    assert fares.raw_fare("1.00", "0.30", 13, "1.0") == Decimal("4.900")


def test_rounding_to_step():
    assert fares.round_to_step("4.12", "0.10") == Decimal("4.10")
    assert fares.round_to_step("4.15", "0.10") == Decimal("4.20")
    assert fares.round_to_step("4.12", "0.50") == Decimal("4.00")
    assert fares.round_to_step("4.25", "0.50") == Decimal("4.50")


def test_commission_two_decimals():
    assert fares.commission("4.10", "0.10") == Decimal("0.41")


def test_quote_every_vehicle_type(client):
    t = register_passenger(client)
    r = client.post(f"{API}/fares/quote", headers=auth(t), json={"pickup": PICKUP, "dropoff": DROPOFF})
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["currency"] == "ILS" and Decimal(body["distance_km"]) == Decimal("8.00")
    by_id = {q["vehicle_type_id"]: Decimal(q["fare"]) for q in body["quotes"]}
    assert by_id == {1: Decimal("3.40"), 2: Decimal("4.10")}


def test_same_points_rejected_f4(client):
    t = register_passenger(client)
    r = client.post(f"{API}/fares/quote", headers=auth(t), json={"pickup": PICKUP, "dropoff": PICKUP})
    assert r.status_code == 422 and r.json()["error"]["code"] == "SAME_POINTS"


def test_outside_service_area(client):
    t = register_passenger(client)
    nablus = {"lat": 32.2211, "lng": 35.2544}
    r = client.post(f"{API}/fares/quote", headers=auth(t), json={"pickup": PICKUP, "dropoff": nablus})
    assert r.status_code == 422 and r.json()["error"]["code"] == "OUTSIDE_SERVICE_AREA"


def test_no_route_and_routing_down(client, fake_router):
    t = register_passenger(client)
    fake_router.fail = "no_route"
    r = client.post(f"{API}/fares/quote", headers=auth(t), json={"pickup": PICKUP, "dropoff": DROPOFF})
    assert r.status_code == 422 and r.json()["error"]["code"] == "NO_ROUTE"
    fake_router.fail = "down"
    r = client.post(f"{API}/fares/quote", headers=auth(t), json={"pickup": PICKUP, "dropoff": DROPOFF})
    assert r.status_code == 503 and r.json()["error"]["code"] == "ROUTING_UNAVAILABLE"


def test_new_settings_apply_to_new_quotes_only(client, admin_token):
    t = register_passenger(client)
    r = client.post(f"{API}/admin/fare-settings", headers=auth(admin_token), json={
        "base_fare": "5.00", "price_per_km": "2.00", "rounding_step": "0.50", "commission_rate": "0.12"})
    assert r.status_code == 201, r.text
    r = client.post(f"{API}/fares/quote", headers=auth(t), json={"pickup": PICKUP, "dropoff": DROPOFF})
    by_id = {q["vehicle_type_id"]: Decimal(q["fare"]) for q in r.json()["quotes"]}
    assert by_id[1] == Decimal("21.00")          # 5 + 8 x 2 = 21.00
    assert by_id[2] == Decimal("26.00")          # 5 + 8 x 2 x 1.3 = 25.80 -> 26.00


def test_only_admin_changes_settings(client):
    t = register_passenger(client)
    r = client.post(f"{API}/admin/fare-settings", headers=auth(t), json={
        "base_fare": "5", "price_per_km": "2", "rounding_step": "0.5", "commission_rate": "0.1"})
    assert r.status_code == 403

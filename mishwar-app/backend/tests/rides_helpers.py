"""Shared helpers for ride tests. Points are in Ramallah / Al-Bireh (service area)."""
from tests.conftest import PASSWORD, auth, driver_payload, send_photos

PICKUP = {"lat": 31.9038, "lng": 35.2034, "address": "Al-Manara Square"}
DROPOFF = {"lat": 31.9100, "lng": 35.2150, "address": "Al-Bireh Municipality"}
API = "/api/v1"


def register_passenger(client, phone="0591111111", name="Test Passenger"):
    r = client.post(f"{API}/auth/register/passenger", json={
        "full_name": name, "phone": phone, "password": PASSWORD, "password_confirm": PASSWORD})
    assert r.status_code == 201, r.text
    return r.json()["access_token"]


def make_driver(client, admin_token, n: int, vehicle_type_id=1, lat=None, lng=None, online=True):
    """Registers, approves and (optionally) puts a driver online near the pickup.
    n gives unique phone, ID and plate. Returns (token, user_id)."""
    body = driver_payload(full_name=f"Driver {n}", phone=f"05622222{n:02d}", national_id=f"1234567{n:02d}",
                          plate_number=f"0-12{n:02d}-56", vehicle_type_id=vehicle_type_id)
    r = client.post(f"{API}/auth/register/driver", json=body)
    assert r.status_code == 201, r.text
    token = r.json()["access_token"]
    me = client.get(f"{API}/me", headers=auth(token)).json()
    uid = me["user_id"]
    send_photos(client, token)
    r = client.post(f"{API}/admin/drivers/{uid}/approve", headers=auth(admin_token))
    assert r.status_code == 204, r.text
    if online:
        r = client.post(f"{API}/driver/availability", headers=auth(token), json={
            "online": True, "lat": lat if lat is not None else PICKUP["lat"] + 0.001 * n,
            "lng": lng if lng is not None else PICKUP["lng"]})
        assert r.status_code == 200, r.text
    return token, uid


def quote(client, token, vehicle_type_id=1):
    r = client.post(f"{API}/fares/quote", headers=auth(token), json={"pickup": PICKUP, "dropoff": DROPOFF})
    assert r.status_code == 200, r.text
    return next(q["fare"] for q in r.json()["quotes"] if q["vehicle_type_id"] == vehicle_type_id)


def request_ride(client, token, vehicle_type_id=1):
    fare = quote(client, token, vehicle_type_id)
    r = client.post(f"{API}/rides", headers=auth(token), json={
        "pickup": PICKUP, "dropoff": DROPOFF, "vehicle_type_id": vehicle_type_id, "quoted_fare": fare})
    assert r.status_code == 201, r.text
    return r.json()


def current_offer(client, token):
    r = client.get(f"{API}/driver/offer", headers=auth(token))
    assert r.status_code == 200, r.text
    return r.json()

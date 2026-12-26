"""Photos of the driver application (FR-02, UC-02 5b, UC-15 step 2)."""
from datetime import UTC, datetime, timedelta
from io import BytesIO

import pytest
from PIL import Image

from app.core.config import get_settings
from app.modules.identity.photos import delete_expired
from tests.conftest import auth, driver_payload, photo, send_photos
from tests.rides_helpers import make_driver, register_passenger, request_ride

API = "/api/v1"


@pytest.fixture
def driver(client):
    return client.post(f"{API}/auth/register/driver", json=driver_payload()).json()


def _put(client, d, data, kind="license"):
    return client.put(f"{API}/me/driver/photos/{kind}", headers=auth(d["access_token"]), content=data)


def test_approval_needs_every_photo(client, admin_token, driver):
    url, h = f"{API}/admin/drivers/{driver['user_id']}", auth(admin_token)
    r = client.post(f"{url}/approve", headers=h)
    assert r.status_code == 409 and r.json()["error"]["code"] == "PHOTOS_MISSING"
    assert r.json()["error"]["details"]["missing"] == ["personal", "license"]

    send_photos(client, driver["access_token"], ["personal"])
    me = client.get(f"{API}/me", headers=auth(driver["access_token"])).json()["driver"]
    assert me["missing_photos"] == ["license"]
    assert [p["kind"] for p in me["photos"]] == ["personal"]
    assert client.post(f"{url}/approve", headers=h).status_code == 409

    send_photos(client, driver["access_token"], ["license"])
    row = client.get(f"{API}/admin/drivers", headers=h).json()[0]
    assert row["missing_photos"] == [] and len(row["photos"]) == 2
    assert client.post(f"{url}/approve", headers=h).status_code == 204


def test_only_admins_open_photos(client, admin_token, passenger_token, driver):
    send_photos(client, driver["access_token"], ["license"])
    url = f"{API}/admin/drivers/{driver['user_id']}/photos/license"
    ok = client.get(url, headers=auth(admin_token))
    assert ok.status_code == 200 and ok.headers["content-type"] == "image/jpeg"
    assert ok.headers["cache-control"] == "private, no-store"
    assert client.get(url).status_code == 401
    for token in (passenger_token, driver["access_token"]):
        assert client.get(url, headers=auth(token)).status_code == 403
    missing = client.get(url.replace("license", "personal"), headers=auth(admin_token))
    assert missing.status_code == 404
    assert _put(client, {"access_token": passenger_token}, photo()).status_code == 403


def test_photo_is_rebuilt_without_hidden_data(client, admin_token, driver):
    exif = Image.Exif()
    exif[0x0112] = 6  # turned by 90 degrees
    exif[0x010F] = "PhoneMaker"
    exif.get_ifd(0x8825)[2] = (31.0, 54.0, 0.0)  # GPS latitude
    assert _put(client, driver, photo((3000, 2000), exif=exif)).status_code == 200
    url = f"{API}/admin/drivers/{driver['user_id']}/photos/license"
    data = client.get(url, headers=auth(admin_token)).content
    saved = Image.open(BytesIO(data))
    assert saved.size == (1200, 1800)  # upright and smaller
    assert not saved.getexif() and b"PhoneMaker" not in data


@pytest.mark.parametrize("data,status,code", [
    (b"", 422, "PHOTO_INVALID"),
    (b"<svg xmlns='http://www.w3.org/2000/svg'/>", 422, "PHOTO_INVALID"),
    (photo()[:400], 422, "PHOTO_INVALID"),
    (photo(fmt="GIF"), 422, "PHOTO_INVALID"),
    (photo((200, 200)), 422, "PHOTO_TOO_SMALL"),
    (photo((10000, 6000), "PNG"), 413, "PHOTO_TOO_LARGE"),
    (b"x" * (8 * 1024 * 1024 + 1), 413, "PHOTO_TOO_LARGE"),
])
def test_bad_files_are_refused(client, driver, data, status, code):
    r = _put(client, driver, data)
    assert r.status_code == status and r.json()["error"]["code"] == code


def test_replace_until_decided(client, admin_token, driver):
    send_photos(client, driver["access_token"])
    assert _put(client, driver, photo((640, 480), "PNG")).status_code == 200
    base = f"{API}/admin/drivers/{driver['user_id']}"
    data = client.get(f"{base}/photos/license", headers=auth(admin_token)).content
    assert Image.open(BytesIO(data)).size == (640, 480)
    client.post(f"{base}/approve", headers=auth(admin_token))
    r = _put(client, driver, photo())
    assert r.status_code == 409 and r.json()["error"]["code"] == "ALREADY_DECIDED"


def test_unknown_kind_and_configured_list(client, admin_token, driver, monkeypatch):
    assert _put(client, driver, photo(), kind="passport").status_code == 422
    r = _put(client, driver, photo(), kind="national_id")  # the ID card is not photographed (FR-02)
    assert r.status_code == 422 and r.json()["error"]["code"] == "PHOTO_NOT_NEEDED"
    monkeypatch.setattr(get_settings(), "driver_photos", ["license"])
    send_photos(client, driver["access_token"], ["license"])
    url = f"{API}/admin/drivers/{driver['user_id']}/approve"
    assert client.post(url, headers=auth(admin_token)).status_code == 204


def test_photos_of_rejected_applications_are_deleted_after_30_days(client, admin_token, driver, db):
    kept = client.post(f"{API}/auth/register/driver", json=driver_payload(
        phone="0562222299", national_id="123456799", plate_number="0-1299-56")).json()
    h = auth(admin_token)
    for d in (driver, kept):
        send_photos(client, d["access_token"])
    client.post(f"{API}/admin/drivers/{driver['user_id']}/reject", headers=h, json={"reason": "unclear"})
    client.post(f"{API}/admin/drivers/{kept['user_id']}/approve", headers=h)
    now = datetime.now(UTC)
    assert delete_expired(db, now + timedelta(days=29)) == 0
    assert delete_expired(db, now + timedelta(days=31)) == 2
    url = f"{API}/admin/drivers/%s/photos/license"
    assert client.get(url % driver["user_id"], headers=h).status_code == 404
    assert client.get(url % kept["user_id"], headers=h).status_code == 200


def test_passenger_sees_the_drivers_face_only_during_the_ride(client, admin_token, passenger_token):
    d, did = make_driver(client, admin_token, 1)
    other = register_passenger(client, "0591111112")
    ride = request_ride(client, passenger_token)
    rid = ride["ride_id"]
    url = f"{API}/rides/{rid}/driver/photo"
    see = lambda token: client.get(url, headers=auth(token)).status_code  # noqa: E731
    assert see(passenger_token) == 410  # still searching
    offer = client.get(f"{API}/driver/offer", headers=auth(d)).json()
    client.post(f"{API}/offers/{offer['offer_id']}/accept", headers=auth(d))
    r = client.get(url, headers=auth(passenger_token))
    assert r.status_code == 200 and r.headers["cache-control"] == "private, no-store"
    assert see(other) == 404 and see(d) == 403
    licence = client.get(f"{API}/admin/drivers/{did}/photos/license", headers=auth(passenger_token))
    assert licence.status_code == 403
    for step in ("arrived", "start"):
        client.post(f"{API}/rides/{rid}/{step}", headers=auth(d))
        assert see(passenger_token) == 200
    client.post(f"{API}/rides/{rid}/complete", headers=auth(d))
    assert see(passenger_token) == 410

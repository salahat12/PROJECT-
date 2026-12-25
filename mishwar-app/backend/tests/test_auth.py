"""UC-01, UC-02, UC-03 and logout: FR-01 to FR-07, FR-12, FR-15."""
import pytest

from tests.conftest import PASSWORD, auth, driver_payload

API = "/api/v1"


def register(client, **over):
    body = {"full_name": "Sama Test", "phone": "0591234567", "password": PASSWORD,
            "password_confirm": PASSWORD}
    body.update(over)
    return client.post(f"{API}/auth/register/passenger", json=body)


def test_register_passenger_returns_token_with_role(client):
    r = register(client)
    assert r.status_code == 201
    body = r.json()
    assert body["role"] == "passenger" and body["access_token"]
    me = client.get(f"{API}/me", headers=auth(body["access_token"])).json()
    assert me["phone"] == "+970591234567"  # stored in international form
    assert me["full_name"] == "Sama Test"


def test_phone_must_be_unique(client):
    assert register(client).status_code == 201
    r = register(client, phone="+970591234567")  # same number, other format
    assert r.status_code == 409
    assert r.json()["error"]["code"] == "PHONE_TAKEN"


@pytest.mark.parametrize("field,value", [
    ("phone", "12345"),
    ("password", "short1"),
    ("password", "lettersonly"),
    ("full_name", " "),
])
def test_invalid_fields_are_rejected_with_field_errors(client, field, value):
    over = {field: value}
    if field == "password":
        over["password_confirm"] = value
    r = register(client, **over)
    assert r.status_code == 422
    err = r.json()["error"]
    assert err["code"] == "VALIDATION_ERROR"
    assert field in err["details"]


def test_password_confirmation_must_match(client):
    r = register(client, password_confirm="different1")
    assert r.status_code == 422


def test_public_sign_up_cannot_create_admin(client):
    r = register(client, role="admin")
    assert r.status_code == 201
    assert r.json()["role"] == "passenger"


def test_login_success_and_generic_error(client):
    register(client)
    ok = client.post(f"{API}/auth/login", json={"phone": "0591234567", "password": PASSWORD})
    assert ok.status_code == 200 and ok.json()["role"] == "passenger"
    wrong_pw = client.post(f"{API}/auth/login", json={"phone": "0591234567", "password": "nope1234"})
    wrong_phone = client.post(f"{API}/auth/login", json={"phone": "0597777777", "password": PASSWORD})
    assert wrong_pw.status_code == wrong_phone.status_code == 401
    assert wrong_pw.json() == wrong_phone.json()  # does not say which field was wrong


def test_logout_invalidates_token(client, passenger_token):
    assert client.get(f"{API}/me", headers=auth(passenger_token)).status_code == 200
    assert client.post(f"{API}/auth/logout", headers=auth(passenger_token)).status_code == 204
    r = client.get(f"{API}/me", headers=auth(passenger_token))
    assert r.status_code == 401


def test_missing_or_bad_token(client):
    assert client.get(f"{API}/me").status_code == 401
    assert client.get(f"{API}/me", headers=auth("not-a-token")).status_code == 401


def test_driver_application_is_pending(client):
    r = client.post(f"{API}/auth/register/driver", json=driver_payload())
    assert r.status_code == 201, r.text
    me = client.get(f"{API}/me", headers=auth(r.json()["access_token"])).json()
    assert me["role"] == "driver"
    assert me["driver"]["verification_status"] == "pending"
    assert me["driver"]["vehicle"]["plate_number"] == "0-1234-56"


def test_driver_application_rules(client):
    assert client.post(f"{API}/auth/register/driver",
                       json=driver_payload(license_expiry="2020-01-01")).status_code == 422
    assert client.post(f"{API}/auth/register/driver",
                       json=driver_payload(vehicle_type_id=99)).status_code == 422
    assert client.post(f"{API}/auth/register/driver", json=driver_payload()).status_code == 201
    dup_plate = client.post(f"{API}/auth/register/driver",
                            json=driver_payload(phone="0563333333", national_id="987654321"))
    assert dup_plate.status_code == 409 and dup_plate.json()["error"]["code"] == "PLATE_TAKEN"

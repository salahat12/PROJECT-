"""Profile (FR-16 to FR-19), role checks (FR-14), driver verification (FR-86, FR-87)
and account actions (FR-06, FR-89, FR-90)."""
from datetime import UTC, datetime, timedelta

from sqlalchemy import select

from app.modules.identity.models import AccountAction
from tests.conftest import PASSWORD, auth, driver_payload

API = "/api/v1"


def test_edit_name_only_protected_fields_rejected(client, passenger_token):
    h = auth(passenger_token)
    r = client.patch(f"{API}/me", headers=h, json={"full_name": "  New   Name "})
    assert r.status_code == 200 and r.json()["full_name"] == "New Name"
    assert client.patch(f"{API}/me", headers=h, json={"phone": "0590000000"}).status_code == 422
    assert client.patch(f"{API}/me", headers=h, json={"role": "admin"}).status_code == 422


def test_change_password(client, passenger_token):
    h = auth(passenger_token)
    bad = client.post(f"{API}/me/password", headers=h, json={
        "current_password": "wrong1234", "new_password": "newpass99",
        "new_password_confirm": "newpass99"})
    assert bad.status_code == 400
    ok = client.post(f"{API}/me/password", headers=h, json={
        "current_password": PASSWORD, "new_password": "newpass99",
        "new_password_confirm": "newpass99"})
    assert ok.status_code == 204
    login = client.post(f"{API}/auth/login", json={"phone": "0591111111", "password": "newpass99"})
    assert login.status_code == 200


def test_passenger_cannot_use_admin_endpoints(client, passenger_token):
    r = client.get(f"{API}/admin/drivers", headers=auth(passenger_token))
    assert r.status_code == 403
    assert r.json()["error"]["code"] == "FORBIDDEN"


def test_admin_approves_and_rejects_drivers(client, admin_token):
    a = client.post(f"{API}/auth/register/driver", json=driver_payload()).json()
    b = client.post(f"{API}/auth/register/driver", json=driver_payload(
        phone="0563333333", national_id="987654321", plate_number="0-9999-11")).json()
    h = auth(admin_token)
    pending = client.get(f"{API}/admin/drivers", headers=h).json()
    assert {d["user_id"] for d in pending} == {a["user_id"], b["user_id"]}

    assert client.post(f"{API}/admin/drivers/{a['user_id']}/approve", headers=h).status_code == 204
    assert client.post(f"{API}/admin/drivers/{b['user_id']}/reject", headers=h,
                       json={"reason": "Licence photo unclear"}).status_code == 204
    assert client.get(f"{API}/admin/drivers", headers=h).json() == []

    again = client.post(f"{API}/admin/drivers/{a['user_id']}/approve", headers=h)
    assert again.status_code == 409
    me_b = client.get(f"{API}/me", headers=auth(b["access_token"])).json()
    assert me_b["driver"]["verification_status"] == "rejected"
    assert me_b["driver"]["rejection_reason"] == "Licence photo unclear"


def test_suspension_blocks_login_with_reason_and_end_date(client, admin_token, passenger_token, db):
    me = client.get(f"{API}/me", headers=auth(passenger_token)).json()
    until = (datetime.now(UTC) + timedelta(days=3)).isoformat()
    r = client.post(f"{API}/admin/users/{me['user_id']}/actions", headers=auth(admin_token),
                    json={"action": "suspension", "reason": "Repeated no-shows", "end_at": until})
    assert r.status_code == 201

    # Existing token stops working, and login is refused with reason and end date.
    assert client.get(f"{API}/me", headers=auth(passenger_token)).status_code == 403
    login = client.post(f"{API}/auth/login", json={"phone": "0591111111", "password": PASSWORD})
    assert login.status_code == 403
    details = login.json()["error"]["details"]
    assert details["reason"] == "Repeated no-shows" and "until" in details

    # Audit log row (FR-90).
    row = db.scalar(select(AccountAction))
    assert row.reason == "Repeated no-shows" and row.admin_id != row.target_user_id

    lift = client.post(f"{API}/admin/users/{me['user_id']}/actions", headers=auth(admin_token),
                       json={"action": "lift", "reason": "Appeal accepted"})
    assert lift.status_code == 201
    assert client.post(f"{API}/auth/login",
                       json={"phone": "0591111111", "password": PASSWORD}).status_code == 200


def test_expired_suspension_is_lifted_automatically(client, admin_token, passenger_token, db):
    me = client.get(f"{API}/me", headers=auth(passenger_token)).json()
    until = (datetime.now(UTC) + timedelta(days=1)).isoformat()
    client.post(f"{API}/admin/users/{me['user_id']}/actions", headers=auth(admin_token),
                json={"action": "suspension", "reason": "Test", "end_at": until})
    row = db.scalar(select(AccountAction))
    row.end_at = datetime.now(UTC) - timedelta(minutes=1)
    db.commit()
    assert client.post(f"{API}/auth/login",
                       json={"phone": "0591111111", "password": PASSWORD}).status_code == 200


def test_suspension_needs_end_date(client, admin_token, passenger_token):
    me = client.get(f"{API}/me", headers=auth(passenger_token)).json()
    r = client.post(f"{API}/admin/users/{me['user_id']}/actions", headers=auth(admin_token),
                    json={"action": "suspension", "reason": "No end"})
    assert r.status_code == 422

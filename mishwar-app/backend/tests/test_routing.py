"""OSRM client (FR-94): parsing and error handling, without calling the internet."""
import httpx
import pytest

from app.modules.rides import routing


class _Resp:
    def __init__(self, status, data):
        self.status_code, self._data = status, data

    def json(self):
        return self._data


def test_osrm_ok(monkeypatch):
    seen = {}

    def fake_get(url, params, timeout):
        seen["url"] = url
        return _Resp(200, {"code": "Ok", "routes": [{"distance": 8123.4, "duration": 900,
                                                      "geometry": {"coordinates": [[35.2, 31.9]]}}]})
    monkeypatch.setattr(routing.httpx, "get", fake_get)
    r = routing.OSRMRouter("http://osrm", 1).route((31.9038, 35.2034), (31.91, 35.215), geometry=True)
    assert round(r.distance_km, 3) == 8.123 and r.duration_min == 15 and r.geometry == [[35.2, 31.9]]
    assert seen["url"].endswith("/route/v1/driving/35.2034,31.9038;35.215,31.91")   # lng,lat order


def test_osrm_no_route(monkeypatch):
    monkeypatch.setattr(routing.httpx, "get", lambda *a, **k: _Resp(400, {"code": "NoRoute"}))
    with pytest.raises(routing.NoRoute):
        routing.OSRMRouter("http://osrm", 1).route((31.9, 35.2), (31.91, 35.21))


def test_osrm_down(monkeypatch):
    def boom(*a, **k):
        raise httpx.ConnectError("down")
    monkeypatch.setattr(routing.httpx, "get", boom)
    with pytest.raises(routing.RoutingUnavailable):
        routing.OSRMRouter("http://osrm", 1).route((31.9, 35.2), (31.91, 35.21))

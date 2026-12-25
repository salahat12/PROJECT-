"""Road distance and route from OSRM (FR-94), and the service-area check (FR-32).

The router is a FastAPI dependency so tests can replace it with a fake."""
import math
from dataclasses import dataclass

import httpx

from app.core.config import get_settings
from app.core.errors import AppError


@dataclass
class Route:
    distance_km: float
    duration_min: float
    geometry: list[list[float]] | None = None  # [[lng, lat], ...]


class RoutingUnavailable(Exception):
    pass


class NoRoute(Exception):
    pass


class OSRMRouter:
    def __init__(self, base_url: str, timeout: float):
        self.base_url, self.timeout = base_url.rstrip("/"), timeout

    def route(self, a: tuple[float, float], b: tuple[float, float], geometry: bool = False) -> Route:
        """a and b are (lat, lng). OSRM expects lng,lat."""
        coords = f"{a[1]},{a[0]};{b[1]},{b[0]}"
        params = {"overview": "full" if geometry else "false", "geometries": "geojson"}
        try:
            r = httpx.get(f"{self.base_url}/route/v1/driving/{coords}", params=params,
                          timeout=self.timeout)
        except httpx.HTTPError as e:
            raise RoutingUnavailable(str(e)) from e
        if r.status_code >= 500:
            raise RoutingUnavailable(f"OSRM HTTP {r.status_code}")
        data = r.json()
        if data.get("code") in ("NoRoute", "NoSegment") or not data.get("routes"):
            raise NoRoute(data.get("code", "NoRoute"))
        if data.get("code") != "Ok":
            raise RoutingUnavailable(data.get("code", "error"))
        best = data["routes"][0]
        geo = best.get("geometry", {}).get("coordinates") if geometry else None
        return Route(distance_km=best["distance"] / 1000, duration_min=best["duration"] / 60, geometry=geo)


def get_router() -> OSRMRouter:
    s = get_settings()
    return OSRMRouter(s.osrm_url, s.osrm_timeout_seconds)


def road_route(router, a, b, geometry: bool = False) -> Route:
    """Calls the router and turns its failures into the API errors of UC-05 (4b, 4c)."""
    try:
        return router.route(a, b, geometry=geometry)
    except NoRoute as e:
        raise AppError(422, "NO_ROUTE", "This destination cannot be reached.") from e
    except RoutingUnavailable as e:
        raise AppError(503, "ROUTING_UNAVAILABLE",
                       "Prices are temporarily unavailable, please try again.") from e


def in_service_area(lat: float, lng: float) -> bool:
    s = get_settings()
    return (s.service_area_min_lat <= lat <= s.service_area_max_lat
            and s.service_area_min_lng <= lng <= s.service_area_max_lng)


def straight_km(a: tuple[float, float], b: tuple[float, float]) -> float:
    """Great-circle distance, used only for 'same point' checks and arrival hints."""
    r = 6371.0
    p1, p2 = math.radians(a[0]), math.radians(b[0])
    dp, dl = p2 - p1, math.radians(b[1] - a[1])
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(h))


def validate_points(pickup: tuple[float, float], dropoff: tuple[float, float]) -> None:
    """FR-32: both points inside the service area and not the same place."""
    if not in_service_area(*pickup) or not in_service_area(*dropoff):
        raise AppError(422, "OUTSIDE_SERVICE_AREA",
                       "Mishwar works inside Ramallah and Al-Bireh only for now.")
    if straight_km(pickup, dropoff) < 0.05:
        raise AppError(422, "SAME_POINTS", "Pickup and destination must be different places.")

"""Fixed fare formula (FR-35) and commission (FR-45).

fare = base fare + road distance (km) x price per km x vehicle factor,
rounded to the nearest rounding step. Money uses Decimal, never float."""
from decimal import ROUND_HALF_UP, Decimal


def _d(value) -> Decimal:
    return value if isinstance(value, Decimal) else Decimal(str(value))


def raw_fare(base_fare, price_per_km, distance_km, vehicle_factor) -> Decimal:
    return _d(base_fare) + _d(distance_km) * _d(price_per_km) * _d(vehicle_factor)


def round_to_step(amount, step) -> Decimal:
    step = _d(step)
    units = (_d(amount) / step).quantize(Decimal("1"), rounding=ROUND_HALF_UP)
    return (units * step).quantize(Decimal("0.01"))


def fare(base_fare, price_per_km, distance_km, vehicle_factor, rounding_step) -> Decimal:
    return round_to_step(raw_fare(base_fare, price_per_km, distance_km, vehicle_factor), rounding_step)


def commission(locked_fare, rate) -> Decimal:
    return (_d(locked_fare) * _d(rate)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)

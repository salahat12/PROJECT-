"""Request and response bodies for the rides endpoints."""
from datetime import datetime
from decimal import Decimal

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field

from app.modules.rides.models import CancelledBy, OfferResponse, PaymentStatus, RideStatus


class Point(BaseModel):
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
    address: str | None = Field(default=None, max_length=255)

    def tuple(self) -> tuple[float, float]:
        return (self.lat, self.lng)


class QuoteRequest(BaseModel):
    pickup: Point
    dropoff: Point


class VehicleQuote(BaseModel):
    vehicle_type_id: int
    name: str
    seats: int
    fare: Decimal


class QuoteResponse(BaseModel):
    distance_km: Decimal
    duration_min: Decimal
    currency: str
    fare_settings_id: int
    geometry: list[list[float]] | None = Field(default=None, description="Road route as [lng, lat] points.")
    quotes: list[VehicleQuote]


class RideRequest(BaseModel):
    pickup: Point
    dropoff: Point
    vehicle_type_id: int
    quoted_fare: Decimal = Field(gt=0, description="The fare the passenger saw (FR-36).")
    accept_new_fare: bool = Field(default=False, description="FR-38: confirm a changed fare.")


class CancelRequest(BaseModel):
    reason: str | None = Field(default=None, max_length=300)
    no_show: bool = Field(default=False, description="Driver only: passenger no-show (FR-64).")


class AvailabilityRequest(BaseModel):
    online: bool
    lat: float | None = Field(default=None, ge=-90, le=90)
    lng: float | None = Field(default=None, ge=-180, le=180)


class LocationUpdate(BaseModel):
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
    recorded_at: AwareDatetime | None = None


class PersonOut(BaseModel):
    user_id: int
    full_name: str
    photo_url: str | None
    avg_rating: Decimal | None


class DriverCard(PersonOut):
    """FR-52: what the passenger sees after acceptance."""
    vehicle_type: str
    plate_number: str
    make_model: str
    color: str | None
    distance_km: Decimal | None
    # FR-116: only while the ride is active (FR-20).
    phone: str | None


class PaymentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    amount: Decimal
    method: str
    status: PaymentStatus
    flagged: bool
    confirmed_at: datetime | None


class StatusChangeOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    from_status: RideStatus | None
    to_status: RideStatus
    changed_by: int | None
    changed_at: datetime


class RideOut(BaseModel):
    ride_id: int
    status: RideStatus
    passenger: PersonOut
    driver: DriverCard | None
    vehicle_type_id: int
    pickup: Point
    dropoff: Point
    distance_km: Decimal
    quoted_fare: Decimal
    locked_fare: Decimal
    commission_amount: Decimal | None = None
    currency: str
    cancelled_by: CancelledBy | None
    cancel_reason: str | None
    requested_at: datetime
    accepted_at: datetime | None
    arrived_at: datetime | None
    started_at: datetime | None
    completed_at: datetime | None
    cancelled_at: datetime | None
    payment: PaymentOut | None
    history: list[StatusChangeOut] = []


class OfferOut(BaseModel):
    """FR-54: the driver's offer screen."""
    offer_id: int
    ride_id: int
    response: OfferResponse
    expires_at: datetime
    passenger_name: str
    passenger_rating: Decimal | None
    pickup: Point
    dropoff: Point
    distance_km: Decimal
    pickup_distance_km: Decimal | None
    locked_fare: Decimal
    currency: str
    payment_method: str = "cash"


class LocationOut(BaseModel):
    lat: float
    lng: float
    recorded_at: datetime


class RouteOut(BaseModel):
    """FR-68: to the pickup before the trip, then to the destination."""
    leg: str
    distance_km: Decimal
    duration_min: Decimal
    geometry: list[list[float]] | None


class FareSettingsIn(BaseModel):
    base_fare: Decimal = Field(ge=0)
    price_per_km: Decimal = Field(gt=0)
    rounding_step: Decimal = Field(gt=0)
    commission_rate: Decimal = Field(ge=0, lt=1)
    note: str | None = Field(default=None, max_length=500)


class FareSettingsOut(FareSettingsIn):
    model_config = ConfigDict(from_attributes=True)
    fare_settings_id: int
    currency: str
    created_at: datetime


class DriverTodayOut(BaseModel):
    completed_rides: int
    total_fares: Decimal
    total_commission: Decimal
    currency: str

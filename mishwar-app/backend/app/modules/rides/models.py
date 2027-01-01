"""Tables FARE_SETTINGS, RIDES, RIDE_STATUS_HISTORY, RIDE_OFFERS, RIDE_LOCATIONS and PAYMENTS
from the ERD (Section 3.4.4)."""
import enum
from datetime import datetime
from decimal import Decimal

from geoalchemy2 import Geography
from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    Numeric,
    String,
    Text,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.modules.identity.models import _enum


class RideStatus(enum.StrEnum):
    """FR-58: the eight ride states."""
    requested = "requested"
    searching = "searching"
    accepted = "accepted"
    driver_arrived = "driver_arrived"
    in_progress = "in_progress"
    completed = "completed"
    cancelled = "cancelled"
    no_driver_found = "no_driver_found"


CLOSED_STATES = (RideStatus.completed, RideStatus.cancelled, RideStatus.no_driver_found)
DRIVER_BUSY_STATES = (RideStatus.accepted, RideStatus.driver_arrived, RideStatus.in_progress)


class CancelledBy(enum.StrEnum):
    passenger = "passenger"
    driver = "driver"
    system = "system"


class OfferResponse(enum.StrEnum):
    pending = "pending"
    accepted = "accepted"
    rejected = "rejected"
    timeout = "timeout"
    withdrawn = "withdrawn"


class PaymentMethod(enum.StrEnum):
    cash = "cash"


class PaymentStatus(enum.StrEnum):
    pending = "pending"
    paid = "paid"


class FareSettings(Base):
    """FR-41: versioned settings. A new row is a new version; rides keep the version they used."""
    __tablename__ = "fare_settings"

    fare_settings_id: Mapped[int] = mapped_column(Integer, primary_key=True)
    base_fare: Mapped[Decimal] = mapped_column(Numeric(8, 2))
    price_per_km: Mapped[Decimal] = mapped_column(Numeric(8, 2))
    rounding_step: Mapped[Decimal] = mapped_column(Numeric(6, 2))
    commission_rate: Mapped[Decimal] = mapped_column(Numeric(5, 4))
    currency: Mapped[str] = mapped_column(String(3), default="ILS")
    note: Mapped[str | None] = mapped_column(Text)
    created_by: Mapped[int | None] = mapped_column(ForeignKey("users.user_id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    __table_args__ = (
        CheckConstraint("base_fare >= 0 AND price_per_km > 0 AND rounding_step > 0",
                        name="ck_fare_settings_positive"),
        CheckConstraint("commission_rate >= 0 AND commission_rate < 1", name="ck_fare_settings_commission"),
    )


class Ride(Base):
    __tablename__ = "rides"

    ride_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    passenger_id: Mapped[int] = mapped_column(ForeignKey("users.user_id"), index=True)
    driver_id: Mapped[int | None] = mapped_column(ForeignKey("drivers.driver_id"), index=True)
    vehicle_type_id: Mapped[int] = mapped_column(ForeignKey("vehicle_types.vehicle_type_id"))
    fare_settings_id: Mapped[int] = mapped_column(ForeignKey("fare_settings.fare_settings_id"))
    pickup_point = mapped_column(Geography("POINT", srid=4326, spatial_index=False), nullable=False)
    pickup_address: Mapped[str | None] = mapped_column(String(255))
    dropoff_point = mapped_column(Geography("POINT", srid=4326, spatial_index=False), nullable=False)
    dropoff_address: Mapped[str | None] = mapped_column(String(255))
    distance_km: Mapped[Decimal] = mapped_column(Numeric(7, 2))
    quoted_fare: Mapped[Decimal] = mapped_column(Numeric(8, 2))
    locked_fare: Mapped[Decimal] = mapped_column(Numeric(8, 2))
    commission_amount: Mapped[Decimal | None] = mapped_column(Numeric(8, 2))
    status: Mapped[RideStatus] = mapped_column(_enum(RideStatus, "ride_status"))
    cancelled_by: Mapped[CancelledBy | None] = mapped_column(_enum(CancelledBy, "cancelled_by"))
    cancel_reason: Mapped[str | None] = mapped_column(Text)
    requested_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    accepted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    arrived_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    cancelled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    __table_args__ = (
        CheckConstraint("locked_fare > 0", name="ck_rides_locked_fare_positive"),
        CheckConstraint("commission_amount IS NULL OR commission_amount >= 0",
                        name="ck_rides_commission_nonnegative"),
        CheckConstraint("driver_id IS NOT NULL OR status NOT IN "
                        "('accepted','driver_arrived','in_progress','completed')",
                        name="ck_rides_driver_when_assigned"),
        # FR-40: at most one active ride per passenger.
        Index("uq_rides_one_active_per_passenger", "passenger_id", unique=True,
              postgresql_where=text("status NOT IN ('completed','cancelled','no_driver_found')")),
        # FR-57: at most one active ride per driver.
        Index("uq_rides_one_active_per_driver", "driver_id", unique=True,
              postgresql_where=text("status IN ('accepted','driver_arrived','in_progress')")),
    )

    history: Mapped[list["RideStatusChange"]] = relationship(order_by="RideStatusChange.history_id")
    payment: Mapped["Payment | None"] = relationship(uselist=False)


class RideStatusChange(Base):
    """FR-61: every state change with time and actor."""
    __tablename__ = "ride_status_history"

    history_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    ride_id: Mapped[int] = mapped_column(ForeignKey("rides.ride_id"), index=True)
    from_status: Mapped[RideStatus | None] = mapped_column(_enum(RideStatus, "ride_status"))
    to_status: Mapped[RideStatus] = mapped_column(_enum(RideStatus, "ride_status"))
    changed_by: Mapped[int | None] = mapped_column(ForeignKey("users.user_id"))
    changed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class RideOffer(Base):
    """FR-51: every offer made to a driver."""
    __tablename__ = "ride_offers"

    offer_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    ride_id: Mapped[int] = mapped_column(ForeignKey("rides.ride_id"), index=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("drivers.driver_id"), index=True)
    offer_order: Mapped[int] = mapped_column(Integer)
    sent_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    response: Mapped[OfferResponse] = mapped_column(_enum(OfferResponse, "offer_response"),
                                                    default=OfferResponse.pending)
    responded_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    __table_args__ = (
        # FR-49: one open offer per ride at any time.
        Index("uq_ride_offers_one_pending", "ride_id", unique=True,
              postgresql_where=text("response = 'pending'")),
        # A driver answers one offer at a time (UC-07).
        Index("uq_ride_offers_one_pending_per_driver", "driver_id", unique=True,
              postgresql_where=text("response = 'pending'")),
    )


class RideLocation(Base):
    """FR-66, FR-70: driver positions recorded during a ride."""
    __tablename__ = "ride_locations"

    location_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    ride_id: Mapped[int] = mapped_column(ForeignKey("rides.ride_id"), index=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("drivers.driver_id"))
    point = mapped_column(Geography("POINT", srid=4326, spatial_index=False))
    recorded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)


class Payment(Base):
    """FR-43 to FR-45: one cash payment per completed ride."""
    __tablename__ = "payments"

    payment_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    ride_id: Mapped[int] = mapped_column(ForeignKey("rides.ride_id"), unique=True)
    amount: Mapped[Decimal] = mapped_column(Numeric(8, 2))
    method: Mapped[PaymentMethod] = mapped_column(_enum(PaymentMethod, "payment_method"),
                                                  default=PaymentMethod.cash)
    status: Mapped[PaymentStatus] = mapped_column(_enum(PaymentStatus, "payment_status"),
                                                  default=PaymentStatus.pending)
    flagged: Mapped[bool] = mapped_column(Boolean, default=False)
    confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    __table_args__ = (CheckConstraint("amount > 0", name="ck_payments_amount_positive"),)

"""Tables USERS, DRIVERS, VEHICLE_TYPES, VEHICLES and ACCOUNT_ACTIONS from the ERD (Section 3.4.4).

SESSIONS and LOGIN_ATTEMPTS are additions to the ERD, needed for FR-07, NFR-07 and UC-03 3a."""
import enum
from datetime import date, datetime

from geoalchemy2 import Geography
from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    Enum,
    ForeignKey,
    Index,
    Integer,
    LargeBinary,
    Numeric,
    String,
    Text,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.config import get_settings
from app.db.base import Base


class Role(enum.StrEnum):
    passenger = "passenger"
    driver = "driver"
    admin = "admin"


class UserStatus(enum.StrEnum):
    active = "active"
    suspended = "suspended"
    blocked = "blocked"


class VerificationStatus(enum.StrEnum):
    pending = "pending"
    approved = "approved"
    rejected = "rejected"


class PhotoKind(enum.StrEnum):
    personal = "personal"
    national_id = "national_id"
    license = "license"


class AccountActionType(enum.StrEnum):
    warning = "warning"
    suspension = "suspension"
    block = "block"
    lift = "lift"


def _enum(e, name):
    return Enum(e, name=name, values_callable=lambda x: [m.value for m in x])


class User(Base):
    __tablename__ = "users"

    user_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    full_name: Mapped[str] = mapped_column(String(100))
    phone: Mapped[str] = mapped_column(String(20), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    photo_url: Mapped[str | None] = mapped_column(String(500))
    role: Mapped[Role] = mapped_column(_enum(Role, "user_role"))
    status: Mapped[UserStatus] = mapped_column(_enum(UserStatus, "user_status"),
                                               default=UserStatus.active)
    avg_rating: Mapped[float | None] = mapped_column(Numeric(3, 2))
    rating_count: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    driver: Mapped["Driver | None"] = relationship(back_populates="user", uselist=False,
                                                   foreign_keys="Driver.driver_id")


class Driver(Base):
    __tablename__ = "drivers"

    driver_id: Mapped[int] = mapped_column(ForeignKey("users.user_id"), primary_key=True)
    national_id: Mapped[str] = mapped_column(String(20), unique=True)
    license_number: Mapped[str] = mapped_column(String(30))
    license_expiry: Mapped[date] = mapped_column(Date)
    verification_status: Mapped[VerificationStatus] = mapped_column(
        _enum(VerificationStatus, "verification_status"), default=VerificationStatus.pending)
    verified_by: Mapped[int | None] = mapped_column(ForeignKey("users.user_id"))
    verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    rejection_reason: Mapped[str | None] = mapped_column(Text)
    is_online: Mapped[bool] = mapped_column(Boolean, default=False)
    current_location = mapped_column(Geography("POINT", srid=4326, spatial_index=False),
                                     nullable=True)
    location_updated_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    last_offer_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    __table_args__ = (
        Index("idx_drivers_current_location", "current_location", postgresql_using="gist"),
    )

    user: Mapped[User] = relationship(back_populates="driver", foreign_keys=[driver_id])
    vehicle: Mapped["Vehicle | None"] = relationship(back_populates="driver", uselist=False)
    photos: Mapped[list["DriverPhoto"]] = relationship(order_by="DriverPhoto.kind", viewonly=True)

    @property
    def missing_photos(self) -> list[PhotoKind]:
        sent = {p.kind for p in self.photos}
        return [k for k in PhotoKind if k in get_settings().driver_photos and k not in sent]


class DriverPhoto(Base):
    """Addition to the ERD: photos of the application (FR-02). See photos.py for who may read them."""
    __tablename__ = "driver_photos"

    driver_id: Mapped[int] = mapped_column(ForeignKey("drivers.driver_id"), primary_key=True)
    kind: Mapped[PhotoKind] = mapped_column(_enum(PhotoKind, "driver_photo_kind"), primary_key=True)
    # Deferred, so lists of drivers never load the images.
    image: Mapped[bytes] = mapped_column(LargeBinary, deferred=True)
    uploaded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class VehicleType(Base):
    __tablename__ = "vehicle_types"

    vehicle_type_id: Mapped[int] = mapped_column(Integer, primary_key=True)
    name: Mapped[str] = mapped_column(String(50), unique=True)
    seats: Mapped[int] = mapped_column(Integer)
    price_factor: Mapped[float] = mapped_column(Numeric(4, 2))
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)

    __table_args__ = (CheckConstraint("price_factor > 0", name="ck_vehicle_types_factor_positive"),)


class Vehicle(Base):
    __tablename__ = "vehicles"

    vehicle_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("drivers.driver_id"), unique=True)
    vehicle_type_id: Mapped[int] = mapped_column(ForeignKey("vehicle_types.vehicle_type_id"))
    plate_number: Mapped[str] = mapped_column(String(20), unique=True)
    make_model: Mapped[str] = mapped_column(String(80))
    color: Mapped[str | None] = mapped_column(String(30))

    driver: Mapped[Driver] = relationship(back_populates="vehicle")
    vehicle_type: Mapped[VehicleType] = relationship()


class AccountAction(Base):
    """Admin actions on accounts; also the admin audit log for these actions (FR-89, FR-90)."""
    __tablename__ = "account_actions"

    action_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    target_user_id: Mapped[int] = mapped_column(ForeignKey("users.user_id"), index=True)
    admin_id: Mapped[int] = mapped_column(ForeignKey("users.user_id"))
    action: Mapped[AccountActionType] = mapped_column(_enum(AccountActionType, "account_action"))
    reason: Mapped[str] = mapped_column(Text)
    start_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    end_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class UserSession(Base):
    """Addition to the ERD: one row per log-in. Logout deletes it (FR-07), and it stops working
    after 30 days without use (NFR-07)."""
    __tablename__ = "sessions"

    jti: Mapped[str] = mapped_column(String(64), primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.user_id"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    last_used_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)


class LoginAttempt(Base):
    """Addition to the ERD: recent failed log-ins (UC-03 3a). Kept by phone number, registered or
    not, so that the lock does not show which numbers have an account."""
    __tablename__ = "login_attempts"
    __table_args__ = (Index("ix_login_attempts_phone", "phone", "attempted_at"),)

    attempt_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    phone: Mapped[str] = mapped_column(String(20))
    attempted_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)

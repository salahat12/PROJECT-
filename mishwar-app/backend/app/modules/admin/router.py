"""What the admin dashboard reads. Every endpoint is for administrators only (FR-14)."""
from datetime import UTC, date, datetime, time, timedelta

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, ConfigDict
from sqlalchemy import String, cast, func, or_, select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.db.session import get_db
from app.modules.identity import schemas as identity
from app.modules.identity.deps import require_role
from app.modules.identity.models import (
    AccountAction,
    AccountActionType,
    Driver,
    Role,
    User,
    UserStatus,
    VerificationStatus,
)
from app.modules.rides import schemas as rides
from app.modules.rides import service as ride_service
from app.modules.rides.matching import LOCAL_TZ, start_of_local_day
from app.modules.rides.models import (
    CLOSED_STATES,
    FareSettings,
    OfferResponse,
    Payment,
    Ride,
    RideOffer,
    RideStatus,
)

admin_only = require_role(Role.admin)
router = APIRouter(prefix="/admin", tags=["admin"])


class Overview(BaseModel):
    pending_drivers: int
    online_drivers: int
    active_rides: int
    completed_today: int
    unpaid_rides: int


class UserRow(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    user_id: int
    full_name: str
    phone: str
    role: Role
    status: UserStatus
    avg_rating: float | None
    rating_count: int
    created_at: datetime


class ActionRow(BaseModel):
    action: AccountActionType
    reason: str
    admin_name: str
    end_at: datetime | None
    created_at: datetime


class UserDetail(UserRow):
    driver: identity.DriverOut | None
    national_id: str | None
    license_number: str | None
    is_online: bool | None
    ride_count: int
    active_ride_id: int | None
    actions: list[ActionRow]


class OfferRow(BaseModel):
    offer_order: int
    driver_id: int
    driver_name: str
    response: OfferResponse
    sent_at: datetime
    responded_at: datetime | None


class AuditRow(BaseModel):
    at: datetime
    admin_name: str
    kind: str
    target_id: int | None
    target_name: str | None
    detail: str | None


@router.get("/overview", response_model=Overview)
def overview(_: User = Depends(admin_only), db: Session = Depends(get_db)):
    def count(*where) -> int:
        return db.scalar(select(func.count()).where(*where))
    return Overview(
        pending_drivers=count(Driver.verification_status == VerificationStatus.pending),
        online_drivers=count(Driver.is_online.is_(True), Driver.driver_id == User.user_id,
                             User.status == UserStatus.active),
        active_rides=count(Ride.status.not_in(CLOSED_STATES)),
        completed_today=count(Ride.status == RideStatus.completed,
                              Ride.completed_at >= start_of_local_day(datetime.now(UTC))),
        unpaid_rides=count(Payment.flagged.is_(True)))


@router.get("/rides", response_model=list[rides.RideOut])
def monitor_rides(status: RideStatus | None = None, active: bool = False, unpaid: bool = False,
                  user_id: int | None = None, day: date | None = None,
                  limit: int = Query(default=50, ge=1, le=200),
                  admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """FR-88, UC-16: active rides, a status, a day (Palestine time), one user, or unpaid rides."""
    q = select(Ride)
    if status:
        q = q.where(Ride.status == status)
    if active:
        q = q.where(Ride.status.not_in(CLOSED_STATES))
    if unpaid:
        q = q.join(Payment, Payment.ride_id == Ride.ride_id).where(Payment.flagged.is_(True))
    if user_id:
        q = q.where(or_(Ride.passenger_id == user_id, Ride.driver_id == user_id))
    if day:
        start = datetime.combine(day, time.min, tzinfo=LOCAL_TZ)
        end = datetime.combine(day + timedelta(days=1), time.min, tzinfo=LOCAL_TZ)
        q = q.where(Ride.requested_at >= start, Ride.requested_at < end)
    found = db.scalars(q.order_by(Ride.requested_at.desc()).limit(limit)).all()
    return [ride_service.ride_out(db, r, admin) for r in found]


@router.get("/rides/{ride_id}/offers", response_model=list[OfferRow])
def ride_offers(ride_id: int, _: User = Depends(admin_only), db: Session = Depends(get_db)):
    """FR-51: who was offered the ride, in order, and what they answered."""
    rows = db.execute(select(RideOffer, User.full_name).join(User, User.user_id == RideOffer.driver_id)
                      .where(RideOffer.ride_id == ride_id).order_by(RideOffer.offer_order))
    return [OfferRow(offer_order=o.offer_order, driver_id=o.driver_id, driver_name=name, response=o.response,
                     sent_at=o.sent_at, responded_at=o.responded_at) for o, name in rows]


@router.get("/users", response_model=list[UserRow])
def find_users(q: str = Query(default="", max_length=100), role: Role | None = None,
               status: UserStatus | None = None, limit: int = Query(default=50, ge=1, le=200),
               _: User = Depends(admin_only), db: Session = Depends(get_db)):
    query = select(User).where(User.role != Role.admin)
    text = q.strip()
    if text:
        digits = "".join(c for c in text if c.isdigit())
        match = [User.full_name.icontains(text, autoescape=True)]
        if digits:
            # 059... is stored as +97059..., so compare without the leading zero.
            match += [User.phone.contains(digits.lstrip("0") or "0"), cast(User.user_id, String) == digits]
        query = query.where(or_(*match))
    if role:
        query = query.where(User.role == role)
    if status:
        query = query.where(User.status == status)
    return db.scalars(query.order_by(User.user_id.desc()).limit(limit)).all()


@router.get("/users/{user_id}", response_model=UserDetail)
def user_detail(user_id: int, _: User = Depends(admin_only), db: Session = Depends(get_db)):
    user = db.get(User, user_id)
    if user is None or user.role == Role.admin:
        raise AppError(404, "NOT_FOUND", "User not found.")
    mine = or_(Ride.passenger_id == user_id, Ride.driver_id == user_id)
    actions = db.execute(select(AccountAction, User.full_name)
                         .join(User, User.user_id == AccountAction.admin_id)
                         .where(AccountAction.target_user_id == user_id)
                         .order_by(AccountAction.action_id.desc()))
    active = db.scalar(select(Ride.ride_id).where(mine, Ride.status.not_in(CLOSED_STATES)).limit(1))
    d = user.driver
    return UserDetail(
        **UserRow.model_validate(user).model_dump(),
        driver=identity.DriverOut.model_validate(d) if d else None,
        national_id=d.national_id if d else None, license_number=d.license_number if d else None,
        is_online=d.is_online if d else None,
        ride_count=db.scalar(select(func.count()).select_from(Ride).where(mine)),
        active_ride_id=active,
        actions=[ActionRow(action=a.action, reason=a.reason, admin_name=name, end_at=a.end_at,
                           created_at=a.created_at) for a, name in actions])


@router.get("/fare-settings/history", response_model=list[rides.FareSettingsOut])
def fare_history(_: User = Depends(admin_only), db: Session = Depends(get_db)):
    return db.scalars(select(FareSettings).order_by(FareSettings.fare_settings_id.desc()).limit(100)).all()


@router.get("/audit", response_model=list[AuditRow])
def audit(limit: int = Query(default=100, ge=1, le=500), _: User = Depends(admin_only),
          db: Session = Depends(get_db)):
    """FR-90: account actions, driver decisions and price changes, newest first. Read-only."""
    names = dict(db.execute(select(User.user_id, User.full_name).where(User.role == Role.admin)).all())
    target = select(User.full_name).where(User.user_id == AccountAction.target_user_id).scalar_subquery()
    rows = [AuditRow(at=a.created_at, admin_name=names.get(a.admin_id, ""), kind=a.action,
                     target_id=a.target_user_id, target_name=name, detail=a.reason)
            for a, name in db.execute(select(AccountAction, target)
                                      .order_by(AccountAction.action_id.desc()).limit(limit))]
    decided = db.execute(select(Driver, User.full_name).join(User, User.user_id == Driver.driver_id)
                         .where(Driver.verified_at.is_not(None)).order_by(Driver.verified_at.desc()).limit(limit))
    rows += [AuditRow(at=d.verified_at, admin_name=names.get(d.verified_by, ""),
                      kind=f"driver_{d.verification_status}", target_id=d.driver_id, target_name=name,
                      detail=d.rejection_reason) for d, name in decided]
    prices = db.scalars(select(FareSettings).where(FareSettings.created_by.is_not(None))
                        .order_by(FareSettings.fare_settings_id.desc()).limit(limit))
    rows += [AuditRow(at=f.created_at, admin_name=names.get(f.created_by, ""), kind="fare_settings",
                      target_id=f.fare_settings_id, target_name=None,
                      detail=f"{f.base_fare} + {f.price_per_km}/km") for f in prices]
    return sorted(rows, key=lambda r: r.at, reverse=True)[:limit]

"""Driver matching in rotation (FR-47 to FR-51, UC-06).

One open offer per ride. Eligible drivers are ordered by the time of their last offer, oldest
first, with drivers not offered today first; distance to the pickup breaks ties (FR-48).
An offer that gets no answer within T seconds times out and the next driver is offered
(FR-49). After N offers, or when nobody eligible is left, the ride ends as No Driver Found."""
from datetime import UTC, datetime, time, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy import case, exists, func, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.modules.identity.models import Driver, User, UserStatus, Vehicle, VerificationStatus
from app.modules.notifications.realtime import emit
from app.modules.notifications.service import notify
from app.modules.rides.models import (
    DRIVER_BUSY_STATES,
    OfferResponse,
    Ride,
    RideOffer,
    RideStatus,
)

LOCAL_TZ = ZoneInfo("Asia/Hebron")


def start_of_local_day(now: datetime) -> datetime:
    local = now.astimezone(LOCAL_TZ)
    return datetime.combine(local.date(), time.min, tzinfo=LOCAL_TZ).astimezone(UTC)


def eligible_drivers(db: Session, ride: Ride, now: datetime) -> list[tuple[int, float]]:
    """FR-47 filter and FR-48 order. Returns [(driver_id, distance_m)] best first."""
    s = get_settings()
    busy = exists().where(Ride.driver_id == Driver.driver_id, Ride.status.in_(DRIVER_BUSY_STATES))
    offered_before = exists().where(RideOffer.ride_id == ride.ride_id,
                                    RideOffer.driver_id == Driver.driver_id)
    answering = exists().where(RideOffer.driver_id == Driver.driver_id,
                               RideOffer.response == OfferResponse.pending)
    distance = func.ST_Distance(Driver.current_location, ride.pickup_point)
    today = start_of_local_day(now)
    not_offered_today = case(
        ((Driver.last_offer_at.is_(None)) | (Driver.last_offer_at < today), 0), else_=1)
    q = (select(Driver.driver_id, distance.label("distance_m"))
         .join(User, User.user_id == Driver.driver_id)
         .join(Vehicle, Vehicle.driver_id == Driver.driver_id)
         .where(Driver.verification_status == VerificationStatus.approved,
                User.status == UserStatus.active,
                Driver.is_online.is_(True),
                Driver.current_location.is_not(None),
                Vehicle.vehicle_type_id == ride.vehicle_type_id,
                func.ST_DWithin(Driver.current_location, ride.pickup_point, s.match_radius_km * 1000),
                ~busy, ~offered_before, ~answering)
         .order_by(not_offered_today, Driver.last_offer_at.asc().nulls_first(), distance))
    return [(r.driver_id, float(r.distance_m)) for r in db.execute(q)]


def offer_next(db: Session, ride: Ride, now: datetime, transition) -> RideOffer | None:
    """Offers the ride to the next eligible driver, or ends the search (FR-50).
    The caller holds a lock on the ride and commits."""
    s = get_settings()
    made = db.scalar(select(func.count()).select_from(RideOffer).where(RideOffer.ride_id == ride.ride_id))
    driver_id = _claim_driver(db, ride, now) if made < s.max_offers else None
    if driver_id is None:
        transition(db, ride, RideStatus.no_driver_found, None, now)
        return None
    offer = RideOffer(ride_id=ride.ride_id, driver_id=driver_id, offer_order=made + 1, sent_at=now,
                      response=OfferResponse.pending)
    db.add(offer)
    db.get(Driver, driver_id).last_offer_at = now
    db.flush()
    emit(db, [driver_id], f"driver:{driver_id}", "offer.new",
         {"offer_id": offer.offer_id, "ride_id": ride.ride_id,
          "expires_at": now + timedelta(seconds=s.offer_timeout_seconds)})
    notify(db, driver_id, "offer_new", ride.ride_id)
    return offer


def _claim_driver(db: Session, ride: Ride, now: datetime) -> int | None:
    """Locks the best driver, then checks again: another ride may have taken them meanwhile."""
    for driver_id, _ in eligible_drivers(db, ride, now):
        db.execute(select(Driver.driver_id).where(Driver.driver_id == driver_id).with_for_update())
        if driver_id in {d for d, _ in eligible_drivers(db, ride, now)}:
            return driver_id
    return None


def announce_offer_closed(db: Session, offer: RideOffer) -> None:
    emit(db, [offer.driver_id], f"driver:{offer.driver_id}", "offer.withdrawn",
         {"offer_id": offer.offer_id, "ride_id": offer.ride_id, "reason": offer.response})


def expire_offer_if_due(db: Session, offer: RideOffer, ride: Ride, now: datetime, transition) -> bool:
    """Closes an unanswered offer after T seconds and moves on (FR-49). Returns True if expired."""
    if offer.response != OfferResponse.pending:
        return False
    if now - offer.sent_at < timedelta(seconds=get_settings().offer_timeout_seconds):
        return False
    offer.response, offer.responded_at = OfferResponse.timeout, now
    announce_offer_closed(db, offer)
    db.flush()
    if ride.status == RideStatus.searching:
        offer_next(db, ride, now, transition)
    return True


def sweep(db: Session, now: datetime | None = None, transition=None) -> int:
    """Expires every overdue offer. Run by the background worker every few seconds."""
    from app.modules.rides.service import transition as default_transition
    transition = transition or default_transition
    now = now or datetime.now(UTC)
    cutoff = now - timedelta(seconds=get_settings().offer_timeout_seconds)
    due = db.scalars(select(RideOffer.offer_id).where(RideOffer.response == OfferResponse.pending,
                                                      RideOffer.sent_at <= cutoff)).all()
    count = 0
    for offer_id in due:
        offer = db.get(RideOffer, offer_id)
        ride = db.scalar(select(Ride).where(Ride.ride_id == offer.ride_id).with_for_update())
        db.refresh(offer)
        if expire_offer_if_due(db, offer, ride, now, transition):
            count += 1
        db.commit()
    return count

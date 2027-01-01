"""Ride service: quotes, requests, the ride state machine (Section 3.3.4), offers, location and
cash payment. Every function that changes a ride locks its row first, so two requests can
never move the same ride at once (FR-55)."""
import re
import struct
from datetime import UTC, datetime, timedelta
from decimal import Decimal

from sqlalchemy import delete, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.errors import AppError
from app.modules.identity import photos
from app.modules.identity.models import (
    Driver,
    PhotoKind,
    Role,
    User,
    Vehicle,
    VehicleType,
    VerificationStatus,
)
from app.modules.notifications.realtime import emit
from app.modules.notifications.service import notify
from app.modules.rides import fares, matching, routing, schemas
from app.modules.rides.models import (
    CLOSED_STATES,
    DRIVER_BUSY_STATES,
    CancelledBy,
    FareSettings,
    OfferResponse,
    Payment,
    PaymentStatus,
    Ride,
    RideLocation,
    RideOffer,
    RideStatus,
    RideStatusChange,
)

S = RideStatus
# Table 3.x: allowed transitions (T1 to T12).
TRANSITIONS: set[tuple[RideStatus | None, RideStatus]] = {
    (None, S.requested),
    (S.requested, S.searching), (S.requested, S.cancelled),
    (S.searching, S.accepted), (S.searching, S.no_driver_found), (S.searching, S.cancelled),
    (S.accepted, S.driver_arrived), (S.accepted, S.searching), (S.accepted, S.cancelled),
    (S.driver_arrived, S.in_progress), (S.driver_arrived, S.cancelled),
    (S.in_progress, S.completed),
}
_TIME_FIELD = {S.accepted: "accepted_at", S.driver_arrived: "arrived_at", S.in_progress: "started_at",
               S.completed: "completed_at", S.cancelled: "cancelled_at"}


def _now() -> datetime:
    return datetime.now(UTC)


def _point_wkt(lat: float, lng: float) -> str:
    return f"SRID=4326;POINT({lng} {lat})"


def _latlng(geo) -> tuple[float, float]:
    """Reads (lat, lng) from a PostGIS point (EWKB) without extra geometry libraries."""
    raw = geo.data if hasattr(geo, "data") else geo
    if isinstance(raw, str):
        m = re.search(r"POINT\s*\(\s*([-\d.eE]+)\s+([-\d.eE]+)", raw)
        if m:                                    # WKT set by this process before a reload
            return (float(m.group(2)), float(m.group(1)))
        raw = bytes.fromhex(raw)
    data = bytes(raw)
    order = "<" if data[0] == 1 else ">"
    gtype = struct.unpack(order + "I", data[1:5])[0]
    off = 9 if gtype & 0x20000000 else 5
    x, y = struct.unpack(order + "dd", data[off:off + 16])
    return (y, x)


def transition(db: Session, ride: Ride, to: RideStatus, actor_id: int | None, now: datetime) -> None:
    """FR-59, FR-61, FR-65: only allowed transitions, each one stored in the history."""
    frm = ride.status if ride.ride_id else None
    if ride.status in CLOSED_STATES and ride.ride_id:
        raise AppError(409, "RIDE_CLOSED", "This ride has already ended.")
    if (frm, to) not in TRANSITIONS:
        raise AppError(409, "INVALID_TRANSITION",
                       f"A ride cannot move from {frm or 'start'} to {to}.")
    ride.status = to
    if to in _TIME_FIELD:
        setattr(ride, _TIME_FIELD[to], now)
    db.flush()
    db.add(RideStatusChange(ride_id=ride.ride_id, from_status=frm, to_status=to, changed_by=actor_id,
                            changed_at=now))
    _announce(db, ride, frm, to, actor_id, now)


def _announce(db: Session, ride: Ride, frm: RideStatus | None, to: RideStatus, actor_id: int | None,
              now: datetime) -> None:
    """FR-62 and FR-81: tell both apps the new state, and notify the right person."""
    emit(db, [ride.passenger_id, ride.driver_id], f"ride:{ride.ride_id}", "ride.status",
         {"ride_id": ride.ride_id, "status": to, "changed_at": now})
    kinds = {S.accepted: "ride_accepted", S.driver_arrived: "driver_arrived", S.in_progress: "trip_started",
             S.no_driver_found: "no_driver_found"}
    if to in kinds:
        notify(db, ride.passenger_id, kinds[to], ride.ride_id)
    elif to == S.completed:
        notify(db, ride.passenger_id, "trip_completed", ride.ride_id)
        notify(db, ride.driver_id, "trip_completed", ride.ride_id)
    elif to == S.searching and frm == S.accepted:
        notify(db, ride.passenger_id, "driver_cancelled", ride.ride_id)
    elif to == S.cancelled:
        other = ride.driver_id if actor_id == ride.passenger_id else ride.passenger_id
        notify(db, other, "ride_cancelled", ride.ride_id)


def _withdraw_open_offer(db: Session, ride: Ride, now: datetime) -> None:
    offer = db.scalar(select(RideOffer).where(RideOffer.ride_id == ride.ride_id,
                                              RideOffer.response == OfferResponse.pending))
    if offer:
        offer.response, offer.responded_at = OfferResponse.withdrawn, now
        matching.announce_offer_closed(db, offer)


def _lock_ride(db: Session, ride_id: int) -> Ride:
    ride = db.scalar(select(Ride).where(Ride.ride_id == ride_id).with_for_update())
    if ride is None:
        raise AppError(404, "RIDE_NOT_FOUND", "Ride not found.")
    return ride


def _commit(db: Session) -> None:
    try:
        db.commit()
    except IntegrityError as e:
        db.rollback()
        raise AppError(409, "CONFLICT",
                       "This change conflicts with another ride. Refresh and try again.") from e


# ---------- fare settings (FR-41, UC-18) ----------

def current_fare_settings(db: Session) -> FareSettings:
    fs = db.scalar(select(FareSettings).order_by(FareSettings.fare_settings_id.desc()).limit(1))
    if fs is None:
        raise AppError(503, "FARES_NOT_SET", "Prices are not set yet. An admin must add fare settings.")
    return fs


def create_fare_settings(db: Session, admin: User, data: schemas.FareSettingsIn) -> FareSettings:
    fs = FareSettings(**data.model_dump(), currency="ILS", created_by=admin.user_id)
    db.add(fs)
    db.commit()
    return fs


# ---------- quote and request (UC-05) ----------

def _active_types(db: Session) -> list[VehicleType]:
    return list(db.scalars(select(VehicleType).where(VehicleType.is_active.is_(True))
                           .order_by(VehicleType.vehicle_type_id)))


def quote(db: Session, router, data: schemas.QuoteRequest) -> schemas.QuoteResponse:
    """FR-32 to FR-35, FR-94: validate points, get road distance, price every active type."""
    routing.validate_points(data.pickup.tuple(), data.dropoff.tuple())
    route = routing.road_route(router, data.pickup.tuple(), data.dropoff.tuple(), geometry=True)
    fs = current_fare_settings(db)
    dist = Decimal(str(round(route.distance_km, 2)))
    quotes = [schemas.VehicleQuote(vehicle_type_id=t.vehicle_type_id, name=t.name, seats=t.seats,
                                   fare=fares.fare(fs.base_fare, fs.price_per_km, dist, t.price_factor,
                                                   fs.rounding_step))
              for t in _active_types(db)]
    return schemas.QuoteResponse(distance_km=dist, duration_min=Decimal(str(round(route.duration_min, 1))),
                                 currency=fs.currency, fare_settings_id=fs.fare_settings_id,
                                 geometry=route.geometry, quotes=quotes)


def _active_ride_of_passenger(db: Session, passenger_id: int) -> Ride | None:
    return db.scalar(select(Ride).where(Ride.passenger_id == passenger_id,
                                        Ride.status.not_in(CLOSED_STATES)))


def request_ride(db: Session, router, passenger: User, data: schemas.RideRequest,
                 now: datetime | None = None) -> Ride:
    """FR-36 to FR-40, UC-05 steps 6 to 8."""
    now = now or _now()
    if _active_ride_of_passenger(db, passenger.user_id):
        raise AppError(409, "ACTIVE_RIDE_EXISTS", "You already have a ride in progress.")
    vtype = db.get(VehicleType, data.vehicle_type_id)
    if vtype is None or not vtype.is_active:
        raise AppError(422, "VEHICLE_TYPE_INVALID", "Choose an available vehicle type.")
    routing.validate_points(data.pickup.tuple(), data.dropoff.tuple())
    route = routing.road_route(router, data.pickup.tuple(), data.dropoff.tuple())
    fs = current_fare_settings(db)
    dist = Decimal(str(round(route.distance_km, 2)))
    locked = fares.fare(fs.base_fare, fs.price_per_km, dist, vtype.price_factor, fs.rounding_step)
    if locked != data.quoted_fare and not data.accept_new_fare:
        # FR-38: no ride is created and no driver is contacted until the passenger confirms.
        raise AppError(409, "FARE_CHANGED", "The fare has changed. Confirm the new fare to continue.",
                       {"new_fare": str(locked), "currency": fs.currency})
    ride = Ride(passenger_id=passenger.user_id, vehicle_type_id=vtype.vehicle_type_id,
                fare_settings_id=fs.fare_settings_id,
                pickup_point=_point_wkt(data.pickup.lat, data.pickup.lng), pickup_address=data.pickup.address,
                dropoff_point=_point_wkt(data.dropoff.lat, data.dropoff.lng),
                dropoff_address=data.dropoff.address, distance_km=dist, quoted_fare=data.quoted_fare,
                locked_fare=locked, status=S.requested, requested_at=now)
    db.add(ride)
    try:
        db.flush()
    except IntegrityError as e:
        db.rollback()
        raise AppError(409, "ACTIVE_RIDE_EXISTS", "You already have a ride in progress.") from e
    db.add(RideStatusChange(ride_id=ride.ride_id, from_status=None, to_status=S.requested,
                            changed_by=passenger.user_id, changed_at=now))
    transition(db, ride, S.searching, None, now)
    matching.offer_next(db, ride, now, transition)
    _commit(db)
    return ride


# ---------- reading rides ----------

def _can_see(db: Session, user: User, ride: Ride) -> bool:
    if user.role == Role.admin or ride.passenger_id == user.user_id or ride.driver_id == user.user_id:
        return True
    open_offer = select(RideOffer.offer_id).where(RideOffer.ride_id == ride.ride_id,
                                                  RideOffer.driver_id == user.user_id,
                                                  RideOffer.response == OfferResponse.pending)
    return db.scalar(open_offer) is not None


def get_ride(db: Session, user: User, ride_id: int) -> Ride:
    ride = db.get(Ride, ride_id)
    if ride is None or not _can_see(db, user, ride):
        raise AppError(404, "RIDE_NOT_FOUND", "Ride not found.")
    return ride


def _pickup_metres(db: Session, ride: Ride, driver_id: int | None = None) -> float | None:
    """Compared inside the database: values sent back as parameters lose the geography type,
    and PostGIS would then answer in degrees instead of metres."""
    return db.scalar(select(func.ST_Distance(Driver.current_location, Ride.pickup_point))
                     .where(Driver.driver_id == (driver_id or ride.driver_id), Ride.ride_id == ride.ride_id))


def ride_out(db: Session, ride: Ride, viewer: User) -> schemas.RideOut:
    fs = db.get(FareSettings, ride.fare_settings_id)
    p = db.get(User, ride.passenger_id)
    driver_card = None
    if ride.driver_id:
        du = db.get(User, ride.driver_id)
        v = db.scalar(select(Vehicle).where(Vehicle.driver_id == ride.driver_id))
        dist = _pickup_metres(db, ride) if ride.status == S.accepted else None
        driver_card = schemas.DriverCard(
            user_id=du.user_id, full_name=du.full_name, photo_url=du.photo_url, avg_rating=du.avg_rating,
            vehicle_type=db.get(VehicleType, v.vehicle_type_id).name, plate_number=v.plate_number,
            make_model=v.make_model, color=v.color,
            distance_km=Decimal(str(round(dist / 1000, 2))) if dist is not None else None,
            phone=du.phone if ride.status in DRIVER_BUSY_STATES else None)
    pu, do = _latlng(ride.pickup_point), _latlng(ride.dropoff_point)
    return schemas.RideOut(
        ride_id=ride.ride_id, status=ride.status,
        passenger=schemas.PersonOut(user_id=p.user_id, full_name=p.full_name, photo_url=p.photo_url,
                                    avg_rating=p.avg_rating),
        driver=driver_card, vehicle_type_id=ride.vehicle_type_id,
        pickup=schemas.Point(lat=pu[0], lng=pu[1], address=ride.pickup_address),
        dropoff=schemas.Point(lat=do[0], lng=do[1], address=ride.dropoff_address),
        distance_km=ride.distance_km, quoted_fare=ride.quoted_fare, locked_fare=ride.locked_fare,
        commission_amount=ride.commission_amount if viewer.role in (Role.admin, Role.driver) else None,
        currency=fs.currency, cancelled_by=ride.cancelled_by, cancel_reason=ride.cancel_reason,
        requested_at=ride.requested_at, accepted_at=ride.accepted_at, arrived_at=ride.arrived_at,
        started_at=ride.started_at, completed_at=ride.completed_at, cancelled_at=ride.cancelled_at,
        payment=schemas.PaymentOut.model_validate(ride.payment) if ride.payment else None,
        history=[schemas.StatusChangeOut.model_validate(h) for h in ride.history])


def my_rides(db: Session, user: User, limit: int = 50) -> list[Ride]:
    """FR-72: newest first."""
    col = Ride.driver_id if user.role == Role.driver else Ride.passenger_id
    return list(db.scalars(select(Ride).where(col == user.user_id)
                           .order_by(Ride.requested_at.desc()).limit(limit)))


# ---------- cancellation (UC-08) ----------

def cancel(db: Session, user: User, ride_id: int, data: schemas.CancelRequest,
           now: datetime | None = None) -> Ride:
    now = now or _now()
    ride = _lock_ride(db, ride_id)
    if ride.passenger_id == user.user_id:
        # FR-63
        if ride.status not in (S.requested, S.searching, S.accepted, S.driver_arrived):
            raise AppError(409, "CANNOT_CANCEL", "This ride can no longer be cancelled.")
        _withdraw_open_offer(db, ride, now)
        transition(db, ride, S.cancelled, user.user_id, now)
        ride.cancelled_by, ride.cancel_reason = CancelledBy.passenger, data.reason
    elif ride.driver_id == user.user_id:
        # FR-64
        if ride.status == S.accepted and not data.no_show:
            transition(db, ride, S.searching, user.user_id, now)
            ride.driver_id, ride.accepted_at = None, None
            ride.cancel_reason = data.reason
            db.flush()
            matching.offer_next(db, ride, now, transition)  # that driver is excluded: already offered
        elif ride.status == S.driver_arrived and data.no_show:
            wait = timedelta(minutes=get_settings().no_show_wait_minutes)
            if ride.arrived_at is None or now - ride.arrived_at < wait:
                minutes = get_settings().no_show_wait_minutes
                raise AppError(409, "NO_SHOW_TOO_EARLY",
                               f"You can mark a no-show {minutes} minutes after arriving.")
            transition(db, ride, S.cancelled, user.user_id, now)
            ride.cancelled_by, ride.cancel_reason = CancelledBy.driver, data.reason or "no-show"
        else:
            raise AppError(409, "CANNOT_CANCEL", "This ride can no longer be cancelled.")
    else:
        raise AppError(404, "RIDE_NOT_FOUND", "Ride not found.")
    _commit(db)
    return ride


# ---------- driver availability, location and offers (UC-07, UC-10, UC-14) ----------

def _driver(db: Session, user: User) -> Driver:
    d = db.get(Driver, user.user_id)
    if d is None:
        raise AppError(403, "FORBIDDEN", "You do not have access to this action.")
    return d


def set_availability(db: Session, user: User, data: schemas.AvailabilityRequest,
                     now: datetime | None = None) -> Driver:
    """FR-53: only approved drivers go online."""
    now = now or _now()
    d = _driver(db, user)
    if data.online and d.verification_status != VerificationStatus.approved:
        raise AppError(403, "DRIVER_NOT_APPROVED", "Your application is still under review.")
    if data.lat is not None and data.lng is not None:
        d.current_location, d.location_updated_at = _point_wkt(data.lat, data.lng), now
    if data.online and d.current_location is None:
        raise AppError(422, "LOCATION_REQUIRED", "Turn on location to go online.")
    d.is_online = data.online
    db.commit()
    return d


def _active_ride_of_driver(db: Session, driver_id: int) -> Ride | None:
    return db.scalar(select(Ride).where(Ride.driver_id == driver_id, Ride.status.in_(DRIVER_BUSY_STATES)))


def update_location(db: Session, user: User, data: schemas.LocationUpdate,
                    now: datetime | None = None) -> None:
    """FR-66, FR-69: store the position; during a ride also keep it on the ride's route."""
    now = now or _now()
    d = _driver(db, user)
    at = min(data.recorded_at or now, now)  # a phone clock that runs ahead must not block later points
    if d.location_updated_at is None or at >= d.location_updated_at:
        d.current_location, d.location_updated_at = _point_wkt(data.lat, data.lng), at
    ride = _active_ride_of_driver(db, d.driver_id)
    if ride:
        db.add(RideLocation(ride_id=ride.ride_id, driver_id=d.driver_id,
                            point=_point_wkt(data.lat, data.lng), recorded_at=at))
        if d.location_updated_at == at:  # buffered old points are stored but not shown as live
            emit(db, [ride.passenger_id], f"ride:{ride.ride_id}", "driver.location",
                 {"ride_id": ride.ride_id, "lat": data.lat, "lng": data.lng, "recorded_at": at})
    db.commit()


def delete_old_locations(db: Session, now: datetime) -> int:
    """NFR-11: the route of a ride is kept for 90 days. The ride itself stays."""
    limit = now - timedelta(days=get_settings().location_history_days)
    gone = db.execute(delete(RideLocation).where(RideLocation.recorded_at < limit)
                      .execution_options(synchronize_session=False)).rowcount
    db.commit()
    return gone


def last_location(db: Session, user: User, ride_id: int) -> schemas.LocationOut:
    """FR-67, FR-70: the passenger sees the driver only while the ride is active."""
    ride = get_ride(db, user, ride_id)
    if ride.status not in DRIVER_BUSY_STATES or ride.driver_id is None:
        raise AppError(410, "TRACKING_ENDED", "Location is shared only during the ride.")
    d = db.get(Driver, ride.driver_id)
    if d.current_location is None:
        raise AppError(404, "LOCATION_UNAVAILABLE", "Location unavailable.")
    lat, lng = _latlng(d.current_location)
    return schemas.LocationOut(lat=lat, lng=lng, recorded_at=d.location_updated_at)


def driver_photo(db: Session, user: User, ride_id: int) -> bytes:
    ride = get_ride(db, user, ride_id)
    if ride.driver_id is None or ride.status not in DRIVER_BUSY_STATES:
        raise AppError(410, "TRACKING_ENDED", "The driver's photo is shown during an active ride only.")
    return photos.image(db, ride.driver_id, PhotoKind.personal)


def ride_route(db: Session, router, user: User, ride_id: int) -> schemas.RouteOut:
    """FR-68: the driver's road route for the current part of the ride, also used for the arrival time."""
    ride = get_ride(db, user, ride_id)
    if ride.status not in DRIVER_BUSY_STATES:
        raise AppError(410, "TRACKING_ENDED", "Location is shared only during the ride.")
    here = _latlng(db.get(Driver, ride.driver_id).current_location)
    leg = "pickup" if ride.status == S.accepted else "dropoff"
    start = _latlng(ride.pickup_point) if ride.status == S.driver_arrived else here
    end = _latlng(ride.pickup_point if leg == "pickup" else ride.dropoff_point)
    route = routing.road_route(router, start, end, geometry=True)
    return schemas.RouteOut(leg=leg, distance_km=Decimal(str(round(route.distance_km, 2))),
                            duration_min=Decimal(str(round(route.duration_min, 1))), geometry=route.geometry)


def current_offer(db: Session, user: User, now: datetime | None = None) -> schemas.OfferOut | None:
    now = now or _now()
    d = _driver(db, user)
    offer = db.scalar(select(RideOffer).where(RideOffer.driver_id == d.driver_id,
                                              RideOffer.response == OfferResponse.pending))
    if offer is None:
        return None
    ride = _lock_ride(db, offer.ride_id)
    if matching.expire_offer_if_due(db, offer, ride, now, transition):
        db.commit()
        return None
    db.commit()
    p = db.get(User, ride.passenger_id)
    fs = db.get(FareSettings, ride.fare_settings_id)
    m = _pickup_metres(db, ride, d.driver_id)
    pick = Decimal(str(round(m / 1000, 2))) if m is not None else None
    pu, do = _latlng(ride.pickup_point), _latlng(ride.dropoff_point)
    return schemas.OfferOut(
        offer_id=offer.offer_id, ride_id=ride.ride_id, response=offer.response,
        expires_at=offer.sent_at + timedelta(seconds=get_settings().offer_timeout_seconds),
        passenger_name=p.full_name, passenger_rating=p.avg_rating,
        pickup=schemas.Point(lat=pu[0], lng=pu[1], address=ride.pickup_address),
        dropoff=schemas.Point(lat=do[0], lng=do[1], address=ride.dropoff_address),
        distance_km=ride.distance_km, pickup_distance_km=pick, locked_fare=ride.locked_fare,
        currency=fs.currency)


def _lock_offer(db: Session, user: User, offer_id: int) -> tuple[RideOffer, Ride]:
    offer = db.get(RideOffer, offer_id)
    if offer is None or offer.driver_id != user.user_id:
        raise AppError(404, "OFFER_NOT_FOUND", "Offer not found.")
    ride = _lock_ride(db, offer.ride_id)
    db.refresh(offer, with_for_update=True)
    return offer, ride


def accept_offer(db: Session, user: User, offer_id: int, now: datetime | None = None) -> Ride:
    """FR-55, UC-07 step 3: checked and assigned in one transaction."""
    now = now or _now()
    offer, ride = _lock_offer(db, user, offer_id)
    if matching.expire_offer_if_due(db, offer, ride, now, transition):
        db.commit()
        raise AppError(410, "OFFER_EXPIRED", "This request is no longer available.")
    if offer.response != OfferResponse.pending or ride.status != S.searching:
        db.rollback()
        raise AppError(410, "OFFER_EXPIRED", "This request is no longer available.")
    if _active_ride_of_driver(db, user.user_id):
        db.rollback()
        raise AppError(409, "DRIVER_BUSY", "Finish your current ride first.")
    offer.response, offer.responded_at = OfferResponse.accepted, now
    ride.driver_id = user.user_id
    transition(db, ride, S.accepted, user.user_id, now)
    _commit(db)
    return ride


def reject_offer(db: Session, user: User, offer_id: int, now: datetime | None = None) -> None:
    """FR-56: closed as Rejected and the next driver gets the offer."""
    now = now or _now()
    offer, ride = _lock_offer(db, user, offer_id)
    if offer.response != OfferResponse.pending:
        db.rollback()
        raise AppError(410, "OFFER_EXPIRED", "This request is no longer available.")
    offer.response, offer.responded_at = OfferResponse.rejected, now
    db.flush()
    if ride.status == S.searching:
        matching.offer_next(db, ride, now, transition)
    _commit(db)


# ---------- trip progress and payment (UC-09, UC-11) ----------

def _assigned(db: Session, user: User, ride_id: int) -> Ride:
    ride = _lock_ride(db, ride_id)
    if ride.driver_id != user.user_id:
        raise AppError(403, "NOT_ASSIGNED_DRIVER", "Only the driver of this ride can do this.")
    return ride


def driver_step(db: Session, user: User, ride_id: int, to: RideStatus, now: datetime | None = None) -> Ride:
    """FR-60: Arrived, Start trip, Complete trip by the assigned driver only."""
    now = now or _now()
    ride = _assigned(db, user, ride_id)
    if to == S.completed and ride.status == S.in_progress:
        # FR-45. Set before the state changes: the database locks money columns after completion.
        fs = db.get(FareSettings, ride.fare_settings_id)
        ride.commission_amount = fares.commission(ride.locked_fare, fs.commission_rate)
    transition(db, ride, to, user.user_id, now)
    if to == S.completed:
        db.add(Payment(ride_id=ride.ride_id, amount=ride.locked_fare, status=PaymentStatus.pending))  # FR-43
    _commit(db)
    db.refresh(ride)
    return ride


def confirm_payment(db: Session, user: User, ride_id: int, received: bool,
                    now: datetime | None = None) -> Ride:
    """FR-44 and UC-11 2a: Cash received, or Not paid (flag for admin review)."""
    now = now or _now()
    ride = _assigned(db, user, ride_id)
    pay = ride.payment
    if ride.status != S.completed or pay is None:
        raise AppError(409, "PAYMENT_NOT_READY", "Complete the trip first.")
    if pay.status == PaymentStatus.paid:
        raise AppError(409, "ALREADY_PAID", "This ride is already paid.")
    if received:
        pay.status, pay.confirmed_at, pay.flagged = PaymentStatus.paid, now, False
    else:
        pay.flagged = True
    emit(db, [ride.passenger_id, ride.driver_id], f"ride:{ride.ride_id}", "payment.status",
         {"ride_id": ride.ride_id, "status": pay.status, "flagged": pay.flagged})
    _commit(db)
    db.refresh(ride)
    return ride


def driver_today(db: Session, user: User, now: datetime | None = None) -> schemas.DriverTodayOut:
    """FR-74: today's completed rides and totals."""
    now = now or _now()
    since = matching.start_of_local_day(now)
    row = db.execute(select(func.count(), func.coalesce(func.sum(Ride.locked_fare), 0),
                            func.coalesce(func.sum(Ride.commission_amount), 0))
                     .where(Ride.driver_id == user.user_id, Ride.status == S.completed,
                            Ride.completed_at >= since)).one()
    return schemas.DriverTodayOut(completed_rides=row[0], total_fares=row[1], total_commission=row[2],
                                  currency="ILS")

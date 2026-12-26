"""Rides endpoints (Appendix 3-A, Build Step 2)."""
from fastapi import APIRouter, Depends, Response, status
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.identity import photos
from app.modules.identity.deps import current_user, require_role
from app.modules.identity.models import Role, User
from app.modules.rides import schemas, service
from app.modules.rides.models import RideStatus
from app.modules.rides.routing import get_router

passenger_only = require_role(Role.passenger)
driver_only = require_role(Role.driver)
admin_only = require_role(Role.admin)

fares_router = APIRouter(prefix="/fares", tags=["fares"])
rides_router = APIRouter(prefix="/rides", tags=["rides"])
driver_router = APIRouter(prefix="/driver", tags=["driver"])
offers_router = APIRouter(prefix="/offers", tags=["driver"])
admin_rides_router = APIRouter(prefix="/admin", tags=["admin"])


@fares_router.post("/quote", response_model=schemas.QuoteResponse)
def fare_quote(body: schemas.QuoteRequest, _: User = Depends(passenger_only),
               db: Session = Depends(get_db), router=Depends(get_router)):
    """UC-05 step 4: road distance and a fixed fare for each vehicle type (FR-35)."""
    return service.quote(db, router, body)


@rides_router.post("", status_code=status.HTTP_201_CREATED, response_model=schemas.RideOut)
def request_ride(body: schemas.RideRequest, user: User = Depends(passenger_only),
                 db: Session = Depends(get_db), router=Depends(get_router)):
    """UC-05 steps 6 to 8. Returns 409 FARE_CHANGED with the new fare if it changed (FR-38)."""
    ride = service.request_ride(db, router, user, body)
    return service.ride_out(db, ride, user)


@rides_router.get("", response_model=list[schemas.RideOut])
def list_my_rides(user: User = Depends(require_role(Role.passenger, Role.driver)),
                  db: Session = Depends(get_db)):
    """FR-72: ride history, newest first."""
    return [service.ride_out(db, r, user) for r in service.my_rides(db, user)]


@rides_router.get("/{ride_id}", response_model=schemas.RideOut)
def get_ride(ride_id: int, user: User = Depends(current_user), db: Session = Depends(get_db)):
    return service.ride_out(db, service.get_ride(db, user, ride_id), user)


@rides_router.get("/{ride_id}/location", response_model=schemas.LocationOut)
def ride_location(ride_id: int, user: User = Depends(current_user), db: Session = Depends(get_db)):
    """FR-67: the driver's latest position while the ride is active."""
    return service.last_location(db, user, ride_id)


@rides_router.get("/{ride_id}/driver/photo", response_class=Response,
                  responses={200: {"content": {"image/jpeg": {}}}})
def ride_driver_photo(ride_id: int, user: User = Depends(passenger_only), db: Session = Depends(get_db)):
    """FR-52: the driver's personal photo, for the passenger, only while the ride is active (FR-20)."""
    return Response(service.driver_photo(db, user, ride_id), media_type="image/jpeg",
                    headers=photos.response_headers())


@rides_router.get("/{ride_id}/route", response_model=schemas.RouteOut)
def ride_route(ride_id: int, user: User = Depends(current_user), db: Session = Depends(get_db),
               router=Depends(get_router)):
    return service.ride_route(db, router, user, ride_id)


@rides_router.post("/{ride_id}/cancel", response_model=schemas.RideOut)
def cancel_ride(ride_id: int, body: schemas.CancelRequest,
                user: User = Depends(require_role(Role.passenger, Role.driver)),
                db: Session = Depends(get_db)):
    """UC-08: passenger cancel, driver cancel (back to Searching) or passenger no-show."""
    return service.ride_out(db, service.cancel(db, user, ride_id, body), user)


def _step(to: RideStatus):
    def handler(ride_id: int, user: User = Depends(driver_only), db: Session = Depends(get_db)):
        return service.ride_out(db, service.driver_step(db, user, ride_id, to), user)
    return handler


rides_router.add_api_route("/{ride_id}/arrived", _step(RideStatus.driver_arrived), methods=["POST"],
                           response_model=schemas.RideOut, summary="Driver arrived at pickup (T7)")
rides_router.add_api_route("/{ride_id}/start", _step(RideStatus.in_progress), methods=["POST"],
                           response_model=schemas.RideOut, summary="Start trip (T10)")
rides_router.add_api_route("/{ride_id}/complete", _step(RideStatus.completed), methods=["POST"],
                           response_model=schemas.RideOut, summary="Complete trip (T12)")


@rides_router.post("/{ride_id}/payment/confirm", response_model=schemas.RideOut)
def confirm_cash(ride_id: int, user: User = Depends(driver_only), db: Session = Depends(get_db)):
    """FR-44: Cash received."""
    return service.ride_out(db, service.confirm_payment(db, user, ride_id, True), user)


@rides_router.post("/{ride_id}/payment/flag", response_model=schemas.RideOut)
def flag_cash(ride_id: int, user: User = Depends(driver_only), db: Session = Depends(get_db)):
    """UC-11 2a: Not paid, flagged for admin review."""
    return service.ride_out(db, service.confirm_payment(db, user, ride_id, False), user)


@driver_router.post("/availability")
def availability(body: schemas.AvailabilityRequest, user: User = Depends(driver_only),
                 db: Session = Depends(get_db)):
    d = service.set_availability(db, user, body)
    return {"online": d.is_online}


@driver_router.post("/location", status_code=status.HTTP_204_NO_CONTENT)
def location(body: schemas.LocationUpdate, user: User = Depends(driver_only), db: Session = Depends(get_db)):
    """FR-66: sent every few seconds by the driver app."""
    service.update_location(db, user, body)
    return Response(status_code=204)


@driver_router.get("/offer", response_model=schemas.OfferOut | None)
def my_offer(user: User = Depends(driver_only), db: Session = Depends(get_db)):
    """FR-54: the open offer for this driver, or null."""
    return service.current_offer(db, user)


@driver_router.get("/today", response_model=schemas.DriverTodayOut)
def today(user: User = Depends(driver_only), db: Session = Depends(get_db)):
    return service.driver_today(db, user)


@offers_router.post("/{offer_id}/accept", response_model=schemas.RideOut)
def accept(offer_id: int, user: User = Depends(driver_only), db: Session = Depends(get_db)):
    return service.ride_out(db, service.accept_offer(db, user, offer_id), user)


@offers_router.post("/{offer_id}/reject", status_code=status.HTTP_204_NO_CONTENT)
def reject(offer_id: int, user: User = Depends(driver_only), db: Session = Depends(get_db)):
    service.reject_offer(db, user, offer_id)
    return Response(status_code=204)


@admin_rides_router.get("/fare-settings", response_model=schemas.FareSettingsOut)
def get_fare_settings(_: User = Depends(admin_only), db: Session = Depends(get_db)):
    return service.current_fare_settings(db)


@admin_rides_router.post("/fare-settings", status_code=status.HTTP_201_CREATED,
                         response_model=schemas.FareSettingsOut)
def new_fare_settings(body: schemas.FareSettingsIn, admin: User = Depends(admin_only),
                      db: Session = Depends(get_db)):
    """FR-41: a new version; applies to new quotes only."""
    return service.create_fare_settings(db, admin, body)

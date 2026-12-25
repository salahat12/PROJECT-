"""Rating endpoints (UC-12, FR-76 to FR-79)."""
from datetime import UTC, datetime, timedelta

from fastapi import APIRouter, Depends, status
from pydantic import BaseModel, ConfigDict, Field, field_validator
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.errors import AppError
from app.db.session import get_db
from app.modules.identity.deps import require_role
from app.modules.identity.models import Role, User
from app.modules.ratings.models import Rating
from app.modules.rides.models import Ride, RideStatus

member = require_role(Role.passenger, Role.driver)
router = APIRouter(tags=["ratings"])


class RatingIn(BaseModel):
    stars: int = Field(ge=1, le=5)
    comment: str | None = Field(default=None, max_length=200)

    @field_validator("comment")
    @classmethod
    def _blank_is_none(cls, v: str | None) -> str | None:
        return (v or "").strip() or None


class RatingOut(BaseModel):
    """FR-79 lists stars, comment and date only, so the rater's name is not returned."""
    model_config = ConfigDict(from_attributes=True)
    ride_id: int
    stars: int
    comment: str | None
    created_at: datetime


def rate_ride(db: Session, user: User, ride_id: int, body: RatingIn, now: datetime | None = None) -> Rating:
    now = now or datetime.now(UTC)
    ride = db.get(Ride, ride_id)
    if ride is None or user.user_id not in (ride.passenger_id, ride.driver_id):
        raise AppError(404, "RIDE_NOT_FOUND", "Ride not found.")
    if ride.status != RideStatus.completed:
        raise AppError(409, "RIDE_NOT_COMPLETED", "You can rate a ride after it is completed.")
    if now - ride.completed_at > timedelta(hours=get_settings().rating_window_hours):
        raise AppError(410, "RATING_CLOSED", "The time to rate this ride has ended.")
    ratee_id = ride.driver_id if user.user_id == ride.passenger_id else ride.passenger_id
    # Lock the rated user, so two ratings at once cannot leave a wrong average (FR-78).
    ratee = db.scalar(select(User).where(User.user_id == ratee_id).with_for_update())
    rating = Rating(ride_id=ride_id, rater_id=user.user_id, ratee_id=ratee_id, stars=body.stars,
                    comment=body.comment, is_hidden=False, created_at=now)
    db.add(rating)
    try:
        db.flush()
    except IntegrityError as e:
        db.rollback()
        raise AppError(409, "ALREADY_RATED", "You have already rated this ride.") from e
    ratee.avg_rating, ratee.rating_count = db.execute(
        select(func.round(func.avg(Rating.stars), 2), func.count()).where(Rating.ratee_id == ratee_id)).one()
    db.commit()
    return rating


@router.post("/rides/{ride_id}/ratings", status_code=status.HTTP_201_CREATED, response_model=RatingOut)
def rate(ride_id: int, body: RatingIn, user: User = Depends(member), db: Session = Depends(get_db)):
    return rate_ride(db, user, ride_id, body)


@router.get("/me/ratings", response_model=list[RatingOut])
def my_ratings(user: User = Depends(member), db: Session = Depends(get_db)):
    rows = db.scalars(select(Rating).where(Rating.ratee_id == user.user_id)
                      .order_by(Rating.rating_id.desc()).limit(100))
    return [RatingOut(ride_id=r.ride_id, stars=r.stars, created_at=r.created_at,
                      comment=None if r.is_hidden else r.comment) for r in rows]

"""Table RATINGS from the ERD (Section 3.4.4)."""
from datetime import datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    SmallInteger,
    String,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Rating(Base):
    __tablename__ = "ratings"

    rating_id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    ride_id: Mapped[int] = mapped_column(ForeignKey("rides.ride_id"))
    rater_id: Mapped[int] = mapped_column(ForeignKey("users.user_id"))
    ratee_id: Mapped[int] = mapped_column(ForeignKey("users.user_id"), index=True)
    stars: Mapped[int] = mapped_column(SmallInteger)
    comment: Mapped[str | None] = mapped_column(String(200))
    is_hidden: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    __table_args__ = (
        UniqueConstraint("ride_id", "rater_id", name="uq_ratings_once_per_party"),
        CheckConstraint("stars BETWEEN 1 AND 5", name="ck_ratings_stars"),
        CheckConstraint("rater_id <> ratee_id", name="ck_ratings_not_self"),
    )

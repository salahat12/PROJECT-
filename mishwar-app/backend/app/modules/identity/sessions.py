"""Log-in sessions (FR-07, NFR-07) and the lock after repeated wrong passwords (UC-03 3a)."""
from datetime import UTC, datetime, timedelta

from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.errors import AppError
from app.core.security import create_access_token
from app.modules.identity.models import LoginAttempt, User, UserSession

# last_used_at is written at most this often, so that ordinary requests do not each write a row.
TOUCH_EVERY = timedelta(minutes=5)


def _idle_limit(now: datetime) -> datetime:
    return now - timedelta(days=get_settings().session_idle_days)


def open_session(db: Session, user: User) -> tuple[str, datetime]:
    """Returns the token, and when it stops working if it is not used again."""
    now = datetime.now(UTC)
    token, jti = create_access_token(user.user_id, user.role.value)
    db.add(UserSession(jti=jti, user_id=user.user_id, created_at=now, last_used_at=now))
    db.commit()
    return token, now + timedelta(days=get_settings().session_idle_days)


def use_session(db: Session, jti: str, user_id: int) -> bool:
    """True if the session is still valid. Using it starts its idle period again."""
    now = datetime.now(UTC)
    session = db.get(UserSession, jti)
    if session is None or session.user_id != user_id or session.last_used_at <= _idle_limit(now):
        return False
    if now - session.last_used_at >= TOUCH_EVERY:
        session.last_used_at = now
        db.commit()
    return True


def close_session(db: Session, jti: str) -> None:
    db.execute(delete(UserSession).where(UserSession.jti == jti))
    db.commit()


def count_attempt(db: Session, phone: str) -> None:
    """Called before the password is checked. The attempt is counted first and forgotten if the
    password is right, so that parallel guesses cannot pass the limit."""
    s, now = get_settings(), datetime.now(UTC)
    db.execute(select(func.pg_advisory_xact_lock(func.hashtext(phone))))
    recent = db.scalars(select(LoginAttempt.attempted_at).where(LoginAttempt.phone == phone)
                        .order_by(LoginAttempt.attempted_at.desc()).limit(s.login_max_failures)).all()
    if len(recent) == s.login_max_failures:
        until = recent[0] + timedelta(minutes=s.login_lock_minutes)
        if recent[0] - recent[-1] <= timedelta(minutes=s.login_window_minutes) and now < until:
            db.rollback()
            raise AppError(429, "LOGIN_LOCKED", "Too many wrong attempts. Try again later.",
                           {"until": until.isoformat()})
    db.add(LoginAttempt(phone=phone, attempted_at=now))
    db.commit()


def forget_attempts(db: Session, phone: str) -> None:
    db.execute(delete(LoginAttempt).where(LoginAttempt.phone == phone))
    db.commit()


def delete_old(db: Session, now: datetime) -> int:
    """Removes ended sessions, and attempts too old to count."""
    s = get_settings()
    attempts = now - timedelta(minutes=s.login_window_minutes + s.login_lock_minutes)
    gone = db.execute(delete(UserSession).where(UserSession.last_used_at <= _idle_limit(now))).rowcount
    gone += db.execute(delete(LoginAttempt).where(LoginAttempt.attempted_at < attempts)).rowcount
    db.commit()
    return gone

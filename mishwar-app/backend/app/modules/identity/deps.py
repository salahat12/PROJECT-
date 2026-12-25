"""Authentication and role checks used by every protected endpoint (FR-14)."""
from collections.abc import Callable
from datetime import UTC, datetime

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.security import decode_access_token
from app.db.session import get_db
from app.modules.identity.models import RevokedToken, Role, User
from app.modules.identity.service import ensure_not_restricted

_bearer = HTTPBearer(auto_error=False)


class AuthContext:
    def __init__(self, user: User, jti: str, expires_at: datetime):
        self.user, self.jti, self.expires_at = user, jti, expires_at


def get_auth(creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
             db: Session = Depends(get_db)) -> AuthContext:
    if creds is None:
        raise AppError(401, "UNAUTHENTICATED", "Log in to continue.")
    try:
        payload = decode_access_token(creds.credentials)
    except jwt.PyJWTError as e:
        raise AppError(401, "UNAUTHENTICATED", "Your session has ended. Log in again.") from e
    jti = payload.get("jti", "")
    if db.get(RevokedToken, jti) is not None:
        raise AppError(401, "UNAUTHENTICATED", "Your session has ended. Log in again.")
    user = db.get(User, int(payload["sub"]))
    if user is None:
        raise AppError(401, "UNAUTHENTICATED", "Log in to continue.")
    ensure_not_restricted(db, user)  # a suspension takes effect on the next request
    return AuthContext(user, jti, datetime.fromtimestamp(payload["exp"], UTC))


def current_user(auth: AuthContext = Depends(get_auth)) -> User:
    return auth.user


def require_role(*roles: Role) -> Callable[..., User]:
    def _check(user: User = Depends(current_user)) -> User:
        if user.role not in roles:
            raise AppError(403, "FORBIDDEN", "You do not have access to this action.")
        return user
    return _check

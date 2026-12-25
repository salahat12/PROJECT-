"""Password hashing (Argon2) and access tokens (JWT)."""
import uuid
from datetime import UTC, datetime, timedelta

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerifyMismatchError

from app.core.config import get_settings

_hasher = PasswordHasher()


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return _hasher.verify(password_hash, password)
    except (VerifyMismatchError, InvalidHashError):
        return False


def create_access_token(user_id: int, role: str) -> tuple[str, str, datetime]:
    """Returns (token, jti, expires_at). The token carries user ID and role (UC-03 step 4)."""
    s = get_settings()
    jti = uuid.uuid4().hex
    expires_at = datetime.now(UTC) + timedelta(minutes=s.access_token_minutes)
    payload = {"sub": str(user_id), "role": role, "jti": jti, "exp": expires_at}
    return jwt.encode(payload, s.jwt_secret, algorithm=s.jwt_algorithm), jti, expires_at


def decode_access_token(token: str) -> dict:
    s = get_settings()
    return jwt.decode(token, s.jwt_secret, algorithms=[s.jwt_algorithm])

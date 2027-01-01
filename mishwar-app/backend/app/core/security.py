"""Password hashing (Argon2) and access tokens (JWT)."""
import uuid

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


def create_access_token(user_id: int, role: str) -> tuple[str, str]:
    """Returns (token, jti). The token carries user ID and role (UC-03 step 4). It has no end date
    of its own: it works only while its row in `sessions` exists and is in use (NFR-07)."""
    s = get_settings()
    jti = uuid.uuid4().hex
    payload = {"sub": str(user_id), "role": role, "jti": jti}
    return jwt.encode(payload, s.jwt_secret, algorithm=s.jwt_algorithm), jti


def decode_access_token(token: str) -> dict:
    s = get_settings()
    return jwt.decode(token, s.jwt_secret, algorithms=[s.jwt_algorithm],
                      options={"require": ["sub", "jti"]})

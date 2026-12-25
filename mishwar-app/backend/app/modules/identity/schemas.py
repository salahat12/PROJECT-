"""Request and response bodies for the identity endpoints."""
import re
from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.modules.identity.models import AccountActionType, Role, UserStatus, VerificationStatus

# ASSUMPTION: Palestinian mobile numbers (Jawwal 059, Ooredoo 056). A local number starting
# with 0 is stored as +970. Numbers given with +972 keep that code.
_PHONE = re.compile(r"^(?:\+970|\+972|00970|00972|0)(5[69]\d{7})$")


def normalize_phone(value: str) -> str:
    raw = re.sub(r"[\s\-()]", "", value)
    m = _PHONE.match(raw)
    if not m:
        raise ValueError("Enter a mobile number such as 0591234567.")
    code = "+972" if raw.startswith(("+972", "00972")) else "+970"
    return code + m.group(1)


def check_password(value: str) -> str:
    # FR-04 rule: at least 8 characters with letters and digits [PLACEHOLDER rule].
    if len(value) < 8 or not re.search(r"[A-Za-z]", value) or not re.search(r"\d", value):
        raise ValueError("Password needs at least 8 characters, with letters and digits.")
    return value


class _NewAccount(BaseModel):
    full_name: str = Field(min_length=2, max_length=100)
    phone: str
    password: str
    password_confirm: str

    _phone = field_validator("phone")(normalize_phone)
    _password = field_validator("password")(check_password)

    @field_validator("full_name")
    @classmethod
    def _strip_name(cls, v: str) -> str:
        v = " ".join(v.split())
        if len(v) < 2:
            raise ValueError("Enter your full name.")
        return v

    @model_validator(mode="after")
    def _confirm(self):
        if self.password != self.password_confirm:
            raise ValueError("Password and confirmation do not match.")
        return self


class PassengerRegister(_NewAccount):
    pass


class DriverRegister(_NewAccount):
    national_id: str = Field(pattern=r"^\d{9}$", description="Palestinian ID, 9 digits [ASSUMPTION]")
    license_number: str = Field(min_length=3, max_length=30)
    license_expiry: date
    vehicle_type_id: int
    plate_number: str = Field(min_length=3, max_length=20)
    make_model: str = Field(min_length=2, max_length=80)
    color: str | None = Field(default=None, max_length=30)
    # Photo upload (personal, licence) is not built yet: storage is not decided.
    photo_url: str | None = None
    license_photo_url: str | None = None

    @field_validator("license_expiry")
    @classmethod
    def _not_expired(cls, v: date) -> date:
        if v <= date.today():
            raise ValueError("The driving licence has expired.")
        return v


class LoginRequest(BaseModel):
    phone: str
    password: str

    @field_validator("phone")
    @classmethod
    def _norm(cls, v: str) -> str:
        try:
            return normalize_phone(v)
        except ValueError:
            return v  # unknown format: let login fail with the generic message


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_at: datetime
    role: Role
    user_id: int


class VehicleOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    vehicle_type_id: int
    plate_number: str
    make_model: str
    color: str | None


class DriverOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    verification_status: VerificationStatus
    license_expiry: date
    rejection_reason: str | None
    vehicle: VehicleOut | None


class MeOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    user_id: int
    full_name: str
    phone: str
    photo_url: str | None
    role: Role
    status: UserStatus
    avg_rating: float | None
    rating_count: int
    driver: DriverOut | None = None


class MeUpdate(BaseModel):
    """FR-17: only name and photo can be edited. Other fields are rejected (FR-19)."""
    model_config = ConfigDict(extra="forbid")
    full_name: str | None = Field(default=None, min_length=2, max_length=100)
    photo_url: str | None = None


class PasswordChange(BaseModel):
    current_password: str
    new_password: str
    new_password_confirm: str

    _password = field_validator("new_password")(check_password)

    @model_validator(mode="after")
    def _confirm(self):
        if self.new_password != self.new_password_confirm:
            raise ValueError("Password and confirmation do not match.")
        return self


class PendingDriverOut(BaseModel):
    user_id: int
    full_name: str
    phone: str
    national_id: str
    license_number: str
    license_expiry: date
    photo_url: str | None
    license_photo_url: str | None
    vehicle: VehicleOut | None
    created_at: datetime


class RejectRequest(BaseModel):
    reason: str = Field(min_length=3, max_length=1000)


class AccountActionRequest(BaseModel):
    action: AccountActionType
    reason: str = Field(min_length=3, max_length=1000)
    end_at: datetime | None = None

    @model_validator(mode="after")
    def _end_for_suspension(self):
        if self.action == AccountActionType.suspension and self.end_at is None:
            raise ValueError("A temporary suspension needs an end date.")
        return self


class AccountActionOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    action_id: int
    target_user_id: int
    admin_id: int
    action: AccountActionType
    reason: str
    start_at: datetime | None
    end_at: datetime | None
    created_at: datetime

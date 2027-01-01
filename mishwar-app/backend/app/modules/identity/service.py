"""Business rules for accounts. Routers stay thin; rules live here so they can be tested."""
from datetime import UTC, datetime

from sqlalchemy import or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.core.errors import AppError
from app.core.security import hash_password, verify_password
from app.modules.identity import schemas, sessions
from app.modules.identity.models import (
    AccountAction,
    AccountActionType,
    Driver,
    Role,
    User,
    UserStatus,
    Vehicle,
    VehicleType,
    VerificationStatus,
)
from app.modules.notifications.service import notify

_NO_ACCOUNT_HASH = hash_password("no account has this password")


def _phone_taken(db: Session, phone: str) -> bool:
    return db.scalar(select(User.user_id).where(User.phone == phone)) is not None


def _conflict_phone() -> AppError:
    # FR-03
    return AppError(409, "PHONE_TAKEN", "This phone number is already registered.")


def register_passenger(db: Session, data: schemas.PassengerRegister) -> User:
    if _phone_taken(db, data.phone):
        raise _conflict_phone()
    user = User(full_name=data.full_name, phone=data.phone,
                password_hash=hash_password(data.password), role=Role.passenger,
                status=UserStatus.active, rating_count=0)
    db.add(user)
    try:
        db.commit()
    except IntegrityError as e:
        db.rollback()
        raise _conflict_phone() from e
    return user


def register_driver(db: Session, data: schemas.DriverRegister) -> User:
    """FR-02: the application is saved with status Pending until an admin decides (UC-15)."""
    if _phone_taken(db, data.phone):
        raise _conflict_phone()
    vtype = db.get(VehicleType, data.vehicle_type_id)
    if vtype is None or not vtype.is_active:
        raise AppError(422, "VEHICLE_TYPE_INVALID", "Choose an available vehicle type.")
    if db.scalar(select(Driver.driver_id).where(Driver.national_id == data.national_id)):
        raise AppError(409, "NATIONAL_ID_TAKEN", "An application with this ID number already exists.")
    if db.scalar(select(Vehicle.vehicle_id).where(Vehicle.plate_number == data.plate_number)):
        raise AppError(409, "PLATE_TAKEN", "This plate number is already registered.")

    user = User(full_name=data.full_name, phone=data.phone,
                password_hash=hash_password(data.password), role=Role.driver,
                status=UserStatus.active, rating_count=0)
    db.add(user)
    db.flush()
    db.add(Driver(driver_id=user.user_id, national_id=data.national_id,
                  license_number=data.license_number, license_expiry=data.license_expiry,
                  verification_status=VerificationStatus.pending, is_online=False))
    db.add(Vehicle(driver_id=user.user_id, vehicle_type_id=vtype.vehicle_type_id,
                   plate_number=data.plate_number, make_model=data.make_model, color=data.color))
    try:
        db.commit()
    except IntegrityError as e:
        db.rollback()
        raise AppError(409, "ALREADY_REGISTERED",
                       "Phone, ID or plate number is already registered.") from e
    return user


def _current_restriction(db: Session, user: User) -> AccountAction | None:
    """Latest suspension or block that still applies. Expired suspensions are lifted here."""
    if user.status == UserStatus.active:
        return None
    action = db.scalar(
        select(AccountAction)
        .where(AccountAction.target_user_id == user.user_id,
               AccountAction.action.in_([AccountActionType.suspension, AccountActionType.block]))
        .order_by(AccountAction.created_at.desc(), AccountAction.action_id.desc())
        .limit(1))
    if (user.status == UserStatus.suspended and action is not None and action.end_at is not None
            and action.end_at <= datetime.now(UTC)):
        user.status = UserStatus.active
        db.commit()
        return None
    return action


def ensure_not_restricted(db: Session, user: User) -> None:
    """FR-06: suspended or blocked accounts cannot log in; show reason and end date."""
    action = _current_restriction(db, user)
    if user.status == UserStatus.active:
        return
    details = {"status": user.status.value}
    if action is not None:
        details["reason"] = action.reason
        if action.end_at is not None:
            details["until"] = action.end_at.isoformat()
    raise AppError(403, "ACCOUNT_RESTRICTED",
                   "Your account is suspended." if user.status == UserStatus.suspended
                   else "Your account is blocked.", details)


def login(db: Session, data: schemas.LoginRequest) -> schemas.TokenResponse:
    sessions.count_attempt(db, data.phone)  # UC-03 3a: refused while the number is locked
    user = db.scalar(select(User).where(User.phone == data.phone))
    # FR-05: the message never says which field was wrong, and an unknown number takes as long.
    right = verify_password(data.password, user.password_hash if user else _NO_ACCOUNT_HASH)
    if user is None or not right:
        raise AppError(401, "INVALID_CREDENTIALS", "Phone number or password is incorrect.")
    sessions.forget_attempts(db, data.phone)
    ensure_not_restricted(db, user)
    token, expires_at = sessions.open_session(db, user)
    return schemas.TokenResponse(access_token=token, expires_at=expires_at, role=user.role,
                                 user_id=user.user_id)


def update_me(db: Session, user: User, data: schemas.MeUpdate) -> User:
    if data.full_name is not None:
        user.full_name = " ".join(data.full_name.split())
    if data.photo_url is not None:
        user.photo_url = data.photo_url
    db.commit()
    return user


def change_password(db: Session, user: User, data: schemas.PasswordChange) -> None:
    # FR-18
    if not verify_password(data.current_password, user.password_hash):
        raise AppError(400, "WRONG_PASSWORD", "The current password is incorrect.")
    user.password_hash = hash_password(data.new_password)
    db.commit()


# ---------------------------------------------------------------- admin --

def driver_applications(db: Session, status: VerificationStatus) -> list[schemas.PendingDriverOut]:
    rows = db.execute(
        select(User, Driver).join(Driver, Driver.driver_id == User.user_id)
        .where(Driver.verification_status == status)
        .options(selectinload(Driver.photos))
        .order_by(User.created_at)).all()
    return [schemas.PendingDriverOut(
        user_id=u.user_id, full_name=u.full_name, phone=u.phone, national_id=d.national_id,
        license_number=d.license_number, license_expiry=d.license_expiry,
        photos=d.photos, missing_photos=d.missing_photos,
        vehicle=schemas.VehicleOut.model_validate(d.vehicle) if d.vehicle else None,
        created_at=u.created_at) for u, d in rows]


def _pending_driver(db: Session, driver_id: int) -> Driver:
    # Locked, so two admins deciding at once cannot both succeed (UC-15 3b).
    driver = db.get(Driver, driver_id, with_for_update=True)
    if driver is None:
        raise AppError(404, "NOT_FOUND", "Driver application not found.")
    if driver.verification_status != VerificationStatus.pending:
        raise AppError(409, "ALREADY_DECIDED", "This application was already decided.")
    return driver


def approve_driver(db: Session, admin: User, driver_id: int) -> Driver:
    driver = _pending_driver(db, driver_id)
    if driver.missing_photos:
        raise AppError(409, "PHOTOS_MISSING", "The driver has not sent all the required photos.",
                       {"missing": driver.missing_photos})
    driver.verification_status = VerificationStatus.approved
    driver.verified_by, driver.verified_at = admin.user_id, datetime.now(UTC)
    notify(db, driver_id, "application_approved")
    db.commit()
    return driver


def reject_driver(db: Session, admin: User, driver_id: int, reason: str) -> Driver:
    driver = _pending_driver(db, driver_id)
    driver.verification_status = VerificationStatus.rejected
    driver.verified_by, driver.verified_at = admin.user_id, datetime.now(UTC)
    driver.rejection_reason = reason
    notify(db, driver_id, "application_rejected", reason=reason)
    db.commit()
    return driver


def _on_a_ride(db: Session, user_id: int) -> bool:
    from app.modules.rides.models import CLOSED_STATES, Ride  # the rides module depends on this one
    return db.scalar(select(Ride.ride_id).where(
        or_(Ride.passenger_id == user_id, Ride.driver_id == user_id),
        Ride.status.not_in(CLOSED_STATES)).limit(1)) is not None


def apply_account_action(db: Session, admin: User, target_id: int,
                         data: schemas.AccountActionRequest) -> AccountAction:
    """FR-89, FR-90: every action is stored with admin, time, target and reason."""
    target = db.get(User, target_id)
    if target is None:
        raise AppError(404, "NOT_FOUND", "User not found.")
    if target.role == Role.admin:
        raise AppError(403, "FORBIDDEN", "Actions on administrator accounts are not allowed here.")
    now = datetime.now(UTC)
    if data.action in (AccountActionType.suspension, AccountActionType.block) and _on_a_ride(db, target_id):
        # UC-17 1a: nobody is cut off in the middle of a trip.
        raise AppError(409, "USER_ON_RIDE", "This user is on a ride. Try again when it ends.")
    if data.action == AccountActionType.suspension:
        if data.end_at <= now:
            raise AppError(422, "VALIDATION_ERROR", "The end date must be in the future.")
        target.status = UserStatus.suspended
    elif data.action == AccountActionType.block:
        target.status = UserStatus.blocked
    elif data.action == AccountActionType.lift:
        if target.status == UserStatus.active:
            raise AppError(409, "NOT_RESTRICTED", "This account is not suspended or blocked.")
        target.status = UserStatus.active
    action = AccountAction(target_user_id=target.user_id, admin_id=admin.user_id, action=data.action,
                           reason=data.reason, start_at=now,
                           end_at=data.end_at if data.action == AccountActionType.suspension else None)
    db.add(action)
    kinds = {AccountActionType.warning: "account_warning", AccountActionType.lift: "account_lifted",
             AccountActionType.suspension: "account_suspended", AccountActionType.block: "account_blocked"}
    notify(db, target.user_id, kinds[data.action], reason=data.reason)   # FR-83, UC-17 step 3
    db.commit()
    return action


def create_admin(db: Session, full_name: str, phone: str, password: str) -> User:
    """FR-15: admins are never created through public sign-up. Used by scripts/create_admin.py."""
    phone = schemas.normalize_phone(phone)
    schemas.check_password(password)
    if _phone_taken(db, phone):
        raise _conflict_phone()
    user = User(full_name=full_name, phone=phone, password_hash=hash_password(password),
                role=Role.admin, status=UserStatus.active, rating_count=0)
    db.add(user)
    db.commit()
    return user

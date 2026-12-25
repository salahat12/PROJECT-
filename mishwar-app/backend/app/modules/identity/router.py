from fastapi import APIRouter, Depends, Request, Response
from fastapi import status as http
from sqlalchemy.orm import Session
from starlette.concurrency import run_in_threadpool

from app.db.session import get_db
from app.modules.identity import photos, schemas, service
from app.modules.identity.deps import AuthContext, current_user, get_auth, require_role
from app.modules.identity.models import PhotoKind, Role, User, VerificationStatus

auth_router = APIRouter(prefix="/auth", tags=["auth"])
me_router = APIRouter(prefix="/me", tags=["profile"])
admin_router = APIRouter(prefix="/admin", tags=["admin"])

admin_only = require_role(Role.admin)


def _me(user: User) -> schemas.MeOut:
    out = schemas.MeOut.model_validate(user)
    if user.role != Role.driver:
        out.driver = None
    return out


@auth_router.post("/register/passenger", status_code=http.HTTP_201_CREATED,
                  response_model=schemas.TokenResponse)
def register_passenger(body: schemas.PassengerRegister, db: Session = Depends(get_db)):
    """UC-01. The passenger is logged in straight after registration (FR-01)."""
    service.register_passenger(db, body)
    return service.login(db, schemas.LoginRequest(phone=body.phone, password=body.password))


@auth_router.post("/register/driver", status_code=http.HTTP_201_CREATED,
                  response_model=schemas.TokenResponse)
def register_driver(body: schemas.DriverRegister, db: Session = Depends(get_db)):
    """UC-02. The driver can log in, but cannot go online until approved (UC-03 alt. 5a)."""
    service.register_driver(db, body)
    return service.login(db, schemas.LoginRequest(phone=body.phone, password=body.password))


@auth_router.post("/login", response_model=schemas.TokenResponse)
def login(body: schemas.LoginRequest, db: Session = Depends(get_db)):
    return service.login(db, body)


@auth_router.post("/logout", status_code=http.HTTP_204_NO_CONTENT)
def logout(auth: AuthContext = Depends(get_auth), db: Session = Depends(get_db)):
    service.logout(db, auth.user, auth.jti, auth.expires_at)


@me_router.get("", response_model=schemas.MeOut)
def get_me(user: User = Depends(require_role(Role.passenger, Role.driver, Role.admin))):
    return _me(user)


@me_router.patch("", response_model=schemas.MeOut)
def patch_me(body: schemas.MeUpdate,
             user: User = Depends(require_role(Role.passenger, Role.driver)),
             db: Session = Depends(get_db)):
    return _me(service.update_me(db, user, body))


@me_router.post("/password", status_code=http.HTTP_204_NO_CONTENT)
def change_password(body: schemas.PasswordChange, user: User = Depends(current_user),
                    db: Session = Depends(get_db)):
    service.change_password(db, user, body)


@me_router.put("/driver/photos/{kind}", response_model=schemas.MeOut)
async def upload_photo(kind: PhotoKind, request: Request, user: User = Depends(require_role(Role.driver)),
                       db: Session = Depends(get_db)):
    """FR-02: the body is the image itself. Sending it again replaces it, until an admin decides."""
    data = await photos.read_upload(request)
    await run_in_threadpool(photos.save, db, user.user_id, kind, data)
    return await run_in_threadpool(_me, user)


@admin_router.get("/drivers", response_model=list[schemas.PendingDriverOut])
def list_drivers(status: VerificationStatus = VerificationStatus.pending, _: User = Depends(admin_only),
                 db: Session = Depends(get_db)):
    """FR-86, UC-15: applications with this status, oldest first."""
    return service.driver_applications(db, status)


@admin_router.get("/drivers/{driver_id}/photos/{kind}", response_class=Response,
                  responses={200: {"content": {"image/jpeg": {}}}})
def driver_photo(driver_id: int, kind: PhotoKind, _: User = Depends(admin_only),
                 db: Session = Depends(get_db)):
    """UC-15 step 2. Administrators only, and never kept in a browser or proxy cache."""
    return Response(photos.image(db, driver_id, kind), media_type="image/jpeg",
                    headers={"Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff"})


@admin_router.post("/drivers/{driver_id}/approve", status_code=http.HTTP_204_NO_CONTENT)
def approve_driver(driver_id: int, admin: User = Depends(admin_only),
                   db: Session = Depends(get_db)):
    service.approve_driver(db, admin, driver_id)


@admin_router.post("/drivers/{driver_id}/reject", status_code=http.HTTP_204_NO_CONTENT)
def reject_driver(driver_id: int, body: schemas.RejectRequest, admin: User = Depends(admin_only),
                  db: Session = Depends(get_db)):
    service.reject_driver(db, admin, driver_id, body.reason)


@admin_router.post("/users/{user_id}/actions", status_code=http.HTTP_201_CREATED,
                   response_model=schemas.AccountActionOut)
def account_action(user_id: int, body: schemas.AccountActionRequest,
                   admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    return service.apply_account_action(db, admin, user_id, body)

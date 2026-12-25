"""Photos of a driver application (FR-02, UC-02, UC-15).

They are personal documents, so they are never public files: the images are stored in the database, no
endpoint returns a link, and only an administrator can open one. Each upload is decoded and saved again as a
new JPEG. That refuses anything that is not a real photo and drops hidden data such as the GPS position."""
from io import BytesIO

from fastapi import Request
from PIL import Image, ImageOps, UnidentifiedImageError
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.modules.identity.models import Driver, DriverPhoto, PhotoKind, VerificationStatus

MAX_BYTES = 8 * 1024 * 1024
MAX_PIXELS = 50_000_000
MIN_SIDE = 300
MAX_SIDE = 1800


async def read_upload(request: Request) -> bytes:
    """Stops reading as soon as the limit is passed, whatever length the client declared."""
    data = bytearray()
    async for chunk in request.stream():
        data += chunk
        if len(data) > MAX_BYTES:
            raise AppError(413, "PHOTO_TOO_LARGE", "The photo is larger than 8 MB.")
    return bytes(data)


def clean(data: bytes) -> bytes:
    bad = AppError(422, "PHOTO_INVALID", "Send a JPEG, PNG or WebP photo.")
    try:
        image = Image.open(BytesIO(data), formats=["JPEG", "PNG", "WEBP"])
        if image.width * image.height > MAX_PIXELS:  # known from the header, before decoding
            raise AppError(413, "PHOTO_TOO_LARGE", "The photo has too many pixels.")
        image = ImageOps.exif_transpose(image).convert("RGB")
    except (UnidentifiedImageError, OSError, ValueError, SyntaxError, Image.DecompressionBombError) as e:
        raise bad from e
    if min(image.size) < MIN_SIDE:
        raise AppError(422, "PHOTO_TOO_SMALL", "The photo is too small to read.")
    image.thumbnail((MAX_SIDE, MAX_SIDE))
    out = BytesIO()
    # A new image holds pixels only: no EXIF, comments or colour profile are copied.
    fresh = Image.new("RGB", image.size)
    fresh.paste(image)
    fresh.save(out, "JPEG", quality=85)
    return out.getvalue()


def save(db: Session, driver_id: int, kind: PhotoKind, data: bytes) -> Driver:
    image = clean(data)
    # Locked, so a photo cannot be swapped while an admin is approving the application.
    driver = db.get(Driver, driver_id, with_for_update=True, populate_existing=True)
    if driver.verification_status != VerificationStatus.pending:
        raise AppError(409, "ALREADY_DECIDED", "This application was already decided.")
    values = {"image": image, "uploaded_at": func.now()}
    db.execute(insert(DriverPhoto).values(driver_id=driver_id, kind=kind, **values)
               .on_conflict_do_update(index_elements=["driver_id", "kind"], set_=values))
    db.commit()
    db.expire_all()
    return driver


def image(db: Session, driver_id: int, kind: PhotoKind) -> bytes:
    found = db.scalar(select(DriverPhoto.image).where(DriverPhoto.driver_id == driver_id,
                                                      DriverPhoto.kind == kind))
    if found is None:
        raise AppError(404, "NOT_FOUND", "This photo was not uploaded.")
    return found

"""In-app notifications (FR-81 to FR-83). Texts are Arabic, the language of the app."""
from datetime import UTC, datetime

from sqlalchemy import select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.modules.notifications.models import DeviceToken, Notification, Platform
from app.modules.notifications.realtime import emit

TEXTS = {
    "offer_new": ("طلب رحلة جديد", "وصلك طلب رحلة. افتح التطبيق للرد قبل انتهاء الوقت."),
    "ride_accepted": ("تم قبول رحلتك", "السائق في الطريق إليك."),
    "driver_arrived": ("وصل السائق", "السائق بانتظارك في نقطة الانطلاق."),
    "trip_started": ("بدأت الرحلة", "نتمنى لك رحلة آمنة."),
    "trip_completed": ("انتهت الرحلة", "شاركنا تقييمك للرحلة."),
    "ride_cancelled": ("أُلغيت الرحلة", "تم إلغاء الرحلة."),
    "driver_cancelled": ("نبحث عن سائق آخر", "اعتذر السائق عن الرحلة، ونبحث لك عن سائق آخر بنفس الأجرة."),
    "no_driver_found": ("لم نجد سائقاً", "لا يوجد سائق متاح الآن. حاول مرة أخرى بعد قليل."),
    "application_approved": ("تم قبول طلبك", "يمكنك الآن الاتصال واستقبال الرحلات."),
    "application_rejected": ("لم يُقبل طلبك", "سبب الرفض: {reason}"),
    "account_warning": ("تنبيه من إدارة مشوار", "{reason}"),
    "account_lifted": ("عاد حسابك للعمل", "يمكنك استخدام مشوار من جديد."),
    "account_suspended": ("تم إيقاف حسابك مؤقتاً", "السبب: {reason}"),
    "account_blocked": ("تم حظر حسابك", "السبب: {reason}"),
}


def notify(db: Session, user_id: int | None, kind: str, ride_id: int | None = None, reason: str = "") -> None:
    """Adds the notification to the caller's transaction and queues its real-time event."""
    if user_id is None:
        return
    title, body = TEXTS[kind]
    body = body.format(reason=reason)[:500]
    db.add(Notification(user_id=user_id, type=kind, title=title, body=body, ride_id=ride_id, is_read=False))
    emit(db, [user_id], f"user:{user_id}", "notification.new",
         {"type": kind, "title": title, "body": body, "ride_id": ride_id})


def list_mine(db: Session, user_id: int, before_id: int | None, limit: int) -> list[Notification]:
    q = select(Notification).where(Notification.user_id == user_id)
    if before_id:
        q = q.where(Notification.notification_id < before_id)
    return list(db.scalars(q.order_by(Notification.notification_id.desc()).limit(limit)))


def set_read(db: Session, user_id: int, notification_id: int, is_read: bool) -> Notification:
    n = db.get(Notification, notification_id)
    if n is None or n.user_id != user_id:
        raise AppError(404, "NOT_FOUND", "Notification not found.")
    n.is_read = is_read
    db.commit()
    return n


def read_all(db: Session, user_id: int) -> None:
    db.execute(update(Notification).where(Notification.user_id == user_id, Notification.is_read.is_(False))
               .values(is_read=True))
    db.commit()


def save_device_token(db: Session, user_id: int, token: str, platform: Platform) -> None:
    """A phone belongs to whoever logged in last, so an existing token moves to this user."""
    now = datetime.now(UTC)
    values = {"user_id": user_id, "platform": platform, "updated_at": now}
    db.execute(insert(DeviceToken).values(fcm_token=token, **values)
               .on_conflict_do_update(index_elements=["fcm_token"], set_=values))
    db.commit()


def delete_device_token(db: Session, user_id: int, token: str) -> None:
    row = db.scalar(select(DeviceToken).where(DeviceToken.fcm_token == token, DeviceToken.user_id == user_id))
    if row:
        db.delete(row)
        db.commit()

# مشوار Build Step 3: عقد API للإشعارات الفورية (WebSocket + FCM) والتقييمات

| | |
|---|---|
| المنفّذ | عمر — المدير التقني CTO |
| الحالة | مكتملة (جودة 7/10) |
| التاريخ | 2026-12-25 |
| الملف الأصلي | Mishwar Build Step 3 Real-time Notifications WebSocket FCM a.md |

## المطلوب

اكتب مواصفة تقنية جاهزة للتنفيذ لـ Build Step 3 فوق الـbackend الحالي:
1) قنوات WebSocket وأحداثها كما في Appendix 3-A (driver:{id}: offer.new, offer.withdrawn؛ ride:{id}: ride.status, driver.location, payment.status) مع شكل كل رسالة JSON، والمصادقة بالتوكن، وإعادة الاتصال.
2) إشعارات FCM: متى تُرسل لكل انتقال حالة (FR-81) وجدول device_tokens.
3) التقييمات FR-76 إلى FR-79: الـendpoints، القيود (مرة لكل طرف، خلال 24 ساعة)، وتحديث المتوسط.
4) قائمة اختبارات قبول لكل بند.
الصيغة: Markdown بالإنجليزية بجداول، مع رقم FR لكل بند.

المرجع: ملف المكتبة «كود مشوار — Backend Build Step 2 (الرحلات).md» والفصل 3 (Appendix 3-A و3-B والـ state machine). الـbackend مبني ومختبر؛ لا تعيدوا تصميم ما هو مبني، بل ابنوا عليه.

## الملخص

سلّمتُ مواصفة Build Step 3 بالإنجليزية: قنوات WebSocket وأحداثها وشكل رسائل JSON والمصادقة وإعادة الاتصال، ومصفوفة إشعارات FCM لكل انتقال حالة مع جدول device_tokens، وendpoints التقييمات FR-76 إلى FR-79 بقيودها وتحديث المتوسط، ثم اختبارات القبول لكل بند. ما لا يوجد له مصدر في المعرفة وُسم [Assumption] أو [Source required]، وأُدرج ما بقي في قسم «يُستكمل لاحقاً».

## المحتوى

# Mishwar Build Step 3: Real-time Notifications (WebSocket + FCM) and Ratings API Contract

**ملخص بالعربية:** مواصفة تنفيذية لـ Build Step 3 في مشوار (Mishwar): قنوات WebSocket، إشعارات FCM، التقييمات المتبادلة (FR-76 إلى FR-79)، واختبارات القبول. تُبنى فوق الـbackend الحالي (FastAPI + PostgreSQL/PostGIS) دون إعادة تصميم ما هو مبني. القيم الرقمية (مثل الفواصل الزمنية) هي قيم مؤقتة وليست قرارات.

# Mishwar Build Step 3: Real-time Notifications (WebSocket + FCM) and Ratings

**Owner:** Omar (CTO) | **Implementer:** Yasser | **Deadline:** 2026-12-30 | **Context:** Closed trial with volunteer drivers, no real money (decision OQ-09, 18 Dec 2026).

## 0. Scope, sources and conventions

**Scope.** This document specifies three things on top of the existing backend (Build Steps 1 and 2): (1) the WebSocket channels and events, (2) FCM push notifications and the `device_tokens` table, (3) the ratings endpoints (FR-76 to FR-79). Section 4 lists acceptance tests for each.

**Sources.**
- *Chapter 3 (parts 1 and 2), Appendix 3-A*: channel names, event names, error format, endpoint list.
- *Chapter 3 figures file (أشكال الفصل 3 ومراجعتها)*: Figures 3.7 to 3.11, rating rules, status transitions T1 to T12.
- *Backend Build Step 2 (الرحلات)*: what is already built (rides, offers, state machine, cash payment, `/rides/{id}/location`).
- Where a fact is not in these files it is marked **[Assumption]** or **[Source required]**.

**Conventions.**
- Base path: `/api/v1`. JSON over HTTPS / WSS. Error format: `{"error": {"code": "...", "message": "..."}}` (Appendix 3-A).
- Allowed HTTP codes: 400, 401, 403, 404, 409, 410, 422, 500 (Appendix 3-A).
- All timestamps are ISO 8601 UTC.
- All numeric parameters (heartbeat, buffer sizes, retry delays) are **[Assumption]** placeholders until confirmed, consistent with the report's use of placeholders for R, T, N, W.
- Fares are in ILS (₪) (owner decision, 18 Dec 2026); the actual fare values are still examples.

## 1. WebSocket contract (FR-66, FR-67, FR-81; NFR-03, NFR-06)

### 1.1 Channels and events

As defined in Appendix 3-A:

| Channel | Who may subscribe | Server to client events | Client to server events | FRs |
|---|---|---|---|---|
| `driver:{driverId}` | Only that driver (role Driver, `driverId` = token subject) | `offer.new`, `offer.withdrawn` | none | FR-47 to FR-57 |
| `ride:{rideId}` | The passenger or the assigned driver of that ride; Admin read-only | `ride.status`, `driver.location`, `payment.status` | `driver.location` (assigned driver only) | FR-52, FR-58 to FR-62, FR-66, FR-67, FR-44 |

Notes:
- `driver.location` appears in both directions as in Appendix 3-A: the driver sends `{lat, lng, recordedAt}`; the server stores it (TrackingService) and forwards it on `ride:{rideId}` to the passenger.
- Location is shared only while the ride is active (Accepted, Driver Arrived, In Progress), matching `GET /rides/{id}/location` (FR-67, FR-70, Build Step 2).

### 1.2 Connection and authentication

| Item | Specification | Source / status |
|---|---|---|
| Endpoint | `wss://{host}/api/v1/ws` | Path **[Assumption]** (Appendix 3-A defines channels, not the URL) |
| Auth | Bearer token (the same token as REST) sent at connection: `Authorization: Bearer <token>` header, or `?token=` query parameter for clients that cannot set headers | Token requirement from Appendix 3-A; transport detail **[Assumption]** |
| Server checks | Valid token, role, and ownership before each subscription (FR-14) | Chapter 3 |
| Unauthorized | Close with code 4401 (invalid or expired token) or 4403 (not allowed on this channel) | Close codes **[Assumption]** |
| Subscribe | Client sends `{"type":"subscribe","channel":"ride:123"}`; server replies `{"type":"subscribed","channel":"ride:123"}` or `{"type":"error","error":{"code":"FORBIDDEN","message":"..."}}` | Message envelope **[Assumption]** |
| Auto subscription | The driver socket is auto-subscribed to `driver:{driverId}` after login | **[Assumption]** |
| Ride closed | After a ride reaches a final state, the server sends the last `ride.status` and then removes subscriptions to that ride | Consistent with FR-70 |
| Logout | `POST /auth/logout` invalidates the token; the server closes the sockets of that token (FR-07) | FR-07 |

### 1.3 Message envelope

Every server message:

```json
{
  "channel": "ride:123",
  "event": "ride.status",
  "seq": 42,
  "sentAt": "2026-12-30T10:15:00Z",
  "data": { }
}
```

`seq` is a per-channel increasing integer used by the client to detect missed messages **[Assumption]**.

### 1.4 Event payloads

**`offer.new`** (channel `driver:{id}`; FR-47 to FR-52)

```json
{
  "offerId": "o_901",
  "rideId": "r_123",
  "pickup": {"lat": 31.9038, "lng": 35.2034, "label": "..."},
  "destination": {"lat": 31.9000, "lng": 35.2100, "label": "..."},
  "vehicleType": "standard",
  "fare": {"amount": 12.50, "currency": "ILS"},
  "distanceKm": 4.2,
  "expiresAt": "2026-12-30T10:15:30Z"
}
```
- `expiresAt` = offer creation time + T seconds (T is a placeholder, FR-49).
- Values above are examples only. Field names are **[Assumption]** except where tied to the existing offer and ride tables in Build Step 2 (check against the code before use).

**`offer.withdrawn`** (FR-49, FR-55)

```json
{"offerId": "o_901", "rideId": "r_123", "reason": "EXPIRED"}
```
`reason` is one of `EXPIRED`, `RIDE_CANCELLED`, `TAKEN` (another driver accepted). The reason values are **[Assumption]**, derived from the cases in Figure 3.7 (offer expired, ride cancelled).

**`ride.status`** (FR-58 to FR-62, FR-65)

```json
{
  "rideId": "r_123",
  "status": "ACCEPTED",
  "previousStatus": "SEARCHING",
  "changedAt": "2026-12-30T10:15:12Z",
  "driver": {"name": "...", "vehicle": "...", "plate": "...", "ratingAvg": 4.7, "ratingCount": 31}
}
```
- `driver` is included when status = `ACCEPTED` (driver card, FR-52; Figure 3.7).
- Status values follow the existing state machine (Section 3.3.4, transitions T1 to T12). Use the exact enum names already in the code; the names above are illustrative. **[Source required]**: confirm the enum from the Build Step 2 code.

**`driver.location`** (server to passenger; FR-66, FR-67)

```json
{"rideId": "r_123", "lat": 31.9040, "lng": 35.2040, "recordedAt": "2026-12-30T10:15:05Z", "etaSeconds": 240}
```
`etaSeconds` is optional and **[Assumption]**; Figure 3.8 says the passenger app updates the arrival estimate.

**`driver.location`** (client to server; driver only)

```json
{"type": "driver.location", "rideId": "r_123", "lat": 31.9040, "lng": 35.2040, "recordedAt": "2026-12-30T10:15:05Z"}
```
- Cadence: every 5 s while the ride is active (placeholder per Figure 3.8).
- Server rejects it if the sender is not the assigned driver or the ride is not active.
- Delivery to the passenger target: within 3 s (NFR-03).
- Offline buffering: the driver app buffers points and sends them on reconnection, each with its own `recordedAt` (FR-69). The server stores all points but forwards only the newest to the passenger.

**`payment.status`** (FR-43, FR-44, FR-105)

```json
{"rideId": "r_123", "paymentId": "p_55", "status": "PAID", "method": "CASH", "amount": 12.50, "currency": "ILS", "confirmedAt": "2026-12-30T10:40:00Z"}
```
Status values: `PENDING`, `PAID`, `FLAGGED` (driver flags non-payment for admin review, Figure 3.10). Cash is the only method in Build Step 1 (D-07), and the closed trial uses no real money (OQ-09).

### 1.5 Reconnection

The report fixes the behavior (buffer on drop, send on reconnect, FR-69) but not the protocol. The following is therefore **[Assumption]** and should be confirmed:

| Step | Behavior |
|---|---|
| 1 | Client detects close or missing heartbeat (ping every 25 s, timeout 10 s; placeholders). |
| 2 | Reconnect with exponential backoff: 1, 2, 4, 8 s, capped at 30 s, with jitter. |
| 3 | If close code is 4401, do not retry: refresh login, then connect again. |
| 4 | After reconnect, re-subscribe to the active channels. |
| 5 | Passenger and driver apps call `GET /rides/{id}` (and `GET /driver/offer` for drivers) to recover current state, since REST is the source of truth. This avoids a replay buffer on the server. |
| 6 | Driver app flushes buffered location points in order of `recordedAt` (FR-69). |

Design rule: **WebSocket carries notifications, REST carries truth.** A lost event must never leave the app in a wrong state after resync.

## 2. FCM push notifications (FR-81)

### 2.1 `device_tokens` table

Endpoint already listed in Appendix 3-A: `POST /me/device-tokens` (Passenger, Driver; FR-81).

| Column | Type | Constraints | Note |
|---|---|---|---|
| `id` | UUID / bigint | PK | |
| `user_id` | FK to users | NOT NULL, indexed | Ownership: a user manages only their tokens (FR-14) |
| `fcm_token` | text | NOT NULL, UNIQUE | One token belongs to one user at a time; if the same token is registered by another user (shared phone), it is reassigned **[Assumption]** |
| `platform` | enum(`android`,`ios`) | NOT NULL | **[Assumption]** |
| `created_at` | timestamptz | NOT NULL | |
| `last_seen_at` | timestamptz | NOT NULL | Updated at each registration call |
| `is_active` | boolean | default true | Set false when FCM reports the token as unregistered |

The exact column set in the report's ERD should be checked; column names above are **[Assumption]** pending the Chapter 3 data model.

**Endpoints**

| Method and path | Role | Behavior | FR |
|---|---|---|---|
| `POST /me/device-tokens` | Passenger, Driver | Body `{"fcmToken":"...","platform":"android"}`. Upsert. 200 on success, 422 on invalid body. | FR-81 |
| `DELETE /me/device-tokens/{fcmToken}` | Passenger, Driver | Remove on logout. Not in Appendix 3-A, so **[Assumption]** (proposed addition). | FR-81, FR-07 |

**Sending rules**
- The Notifications module creates the in-app notification record, then sends push to all active tokens of the target user (Chapter 3 subsystem table: "Create in-app notifications, send push via FCM, manage device tokens").
- On FCM error `UNREGISTERED` or `INVALID_ARGUMENT`, mark the token `is_active = false`.
- Push is sent after the database transaction commits (as in Figure 3.7: commit, then WebSocket and push), so a rolled-back change never notifies.
- Push payload carries only `rideId`, `status` and a short text; no phone numbers or exact addresses **[Assumption, privacy]**.
- Push never replaces WebSocket: if the app is in the foreground it uses the socket; push is for background and closed apps.

### 2.2 Notification matrix per status transition

The transitions T1 to T12 are defined in Section 3.3.4 of Chapter 3, which is not fully reproduced in the knowledge available to me. The matrix below is based on the flows visible in Figures 3.7 to 3.10 and the Build Step 2 endpoint list. **[Source required]**: align each row with the T-number in the final state table before implementation.

| # | Event / transition | Trigger | Push to | Push text (example) | WebSocket | FR |
|---|---|---|---|---|---|---|
| N1 | Offer created | Matching offers a ride to the next driver | Driver | "New ride request nearby" | `driver:{id}` `offer.new` | FR-47, FR-48, FR-81 |
| N2 | Offer withdrawn (expired or ride cancelled) | Worker expiry, or cancel | none (socket only) | none | `offer.withdrawn` | FR-49 |
| N3 | Searching to Accepted | Driver accepts (`POST /offers/{id}/accept`) | Passenger | "Your driver is on the way" (per Figure 3.7) | `ride.status` | FR-52, FR-55, FR-81 |
| N4 | Searching to No Driver Found | After N offers | Passenger | "No driver is available right now" | `ride.status` | FR-50, FR-81 |
| N5 | Accepted to Driver Arrived | Driver taps Arrived | Passenger | "Your driver has arrived" | `ride.status` | FR-58, FR-81 |
| N6 | Driver Arrived to In Progress | Driver taps Start | Passenger | none required; socket only **[Assumption]** | `ride.status` | FR-59 |
| N7 | In Progress to Completed | Driver taps Complete | Passenger | "Trip completed. Please rate your driver" (rating prompt, Figure 3.9) | `ride.status` | FR-61, FR-76, FR-81 |
| N8 | Cancelled by passenger | `POST /rides/{id}/cancel` | Assigned driver (if any) | "The passenger cancelled the ride" | `ride.status` | FR-63, FR-81 |
| N9 | Cancelled by driver (back to Searching) | Driver cancel | Passenger | "Your driver cancelled. We are finding another driver" | `ride.status` | FR-64, FR-81 |
| N10 | No-show after W minutes | Driver reports no-show | Passenger | "The ride was closed because you were not at the pickup point" | `ride.status` | FR-64, FR-81 |
| N11 | Cash confirmed | Driver taps Cash received | Passenger | "Payment received" | `payment.status` | FR-44, FR-81 |
| N12 | Payment flagged | Driver flags non-payment | Admin (in-app) **[Assumption]** | none by push in Step 3 | `payment.status` | FR-45 related, Figure 3.10 |
| N13 | Driver approved or rejected | Admin decision | Driver | "Your application was approved / rejected" | none (not logged in) | FR-87, FR-81 |

Notes:
- Exact push wording is a UI text matter; Arabic copy will be agreed with the design team. Examples above are not final.
- Push text for N3 is quoted from Figure 3.7 ("Your driver is on the way").
- Emergency alert and child ride notifications (FR-23 to FR-29) are Build Step 2 features of the report whose flow is not designed yet (Figures file), so they are excluded here and listed in Section 5.

## 3. Ratings (FR-76 to FR-79)

### 3.1 Rules (from Figure 3.11, UC-12)

- Both parties rate each other: passenger rates driver, driver rates passenger.
- Accepted only if: the ride is **Completed**; the caller **took part** in the ride; the caller has **not rated this ride before** (once per party); the **24-hour window** (placeholder) has not passed (FR-76, FR-77).
- Stars 1 to 5, optional comment.
- On success the rated person's average and count are updated (FR-78).
- Skip: the user may skip and rate later from history within 24 hours (UC-12 alternative flow).
- Error: already rated or time expired is refused with a message (UC-12 exception 4a).

### 3.2 Data model

Table `ratings` (**[Assumption]** column names; entity exists in the report's ERD, to be checked):

| Column | Type | Constraint |
|---|---|---|
| `id` | PK | |
| `ride_id` | FK rides | NOT NULL |
| `rater_id` | FK users | NOT NULL |
| `rated_id` | FK users | NOT NULL, and `rated_id != rater_id` |
| `stars` | smallint | CHECK 1..5 |
| `comment` | text | NULL, max length 500 **[Assumption]** |
| `created_at` | timestamptz | NOT NULL |

- **UNIQUE (`ride_id`, `rater_id`)** enforces "once per party per ride" in the database, the same approach Build Step 2 used for one active ride and one open offer (partial unique indexes), so two simultaneous requests cannot create two ratings.
- Average fields on the rated profile: `rating_avg` and `rating_count` (FR-78).

### 3.3 Endpoints

Appendix 3-A (the part available to me) does not show the ratings rows. The paths below are **[Assumption]**; adjust to the full Appendix 3-A.

| Method and path | Role | Purpose | FR |
|---|---|---|---|
| `POST /rides/{id}/rating` | Passenger, Driver (participant) | Submit rating | FR-76, FR-77, FR-78 |
| `GET /rides/{id}/rating` | Participant | See whether the caller has rated, and their own rating | FR-76 |
| `GET /me/ratings` | Passenger, Driver | Own average and count, and recent received ratings | FR-79 |

**Request** `POST /rides/{id}/rating`
```json
{"stars": 5, "comment": "optional"}
```
The rated party is derived by the server (the other participant); the client never sends `rated_id`.

**Responses**

| Case | Status | Error code (**[Assumption]** names) |
|---|---|---|
| Success | 201 `{ratingId, stars, ratedAvg, ratedCount}` | none |
| Not authenticated | 401 | `UNAUTHORIZED` |
| Caller not a participant | 403 | `FORBIDDEN` |
| Ride not found | 404 | `NOT_FOUND` |
| Ride not Completed | 409 | `RIDE_NOT_COMPLETED` |
| Already rated | 409 | `ALREADY_RATED` |
| 24 h window passed | 409 | `RATING_WINDOW_CLOSED` |
| Invalid stars or comment | 422 | `VALIDATION_ERROR` |

Figure 3.11 states that a 403 or 409 explains the reason; 422 for validation follows Appendix 3-A's list of codes.

### 3.4 Average update (FR-78)

Within the same database transaction as the insert:

```
new_count = old_count + 1
new_avg   = (old_avg * old_count + stars) / new_count
```
Store the average rounded to 2 decimals **[Assumption]**. Ratings are not edited or deleted by users after submission, so incremental update is exact. To avoid races, lock the rated user's row (`SELECT ... FOR UPDATE`) or use an atomic `UPDATE`. A nightly recomputation from `ratings` can be added as a consistency check **[Assumption]**.

### 3.5 Window

The window starts at the ride's completion time (`completed_at`) and lasts 24 hours (placeholder in Figure 3.11, so keep it as a settings value, not a hard-coded constant). The 24 h value is not an approved decision.

### 3.6 Display (FR-79)

The driver card on acceptance shows `ratingAvg` and `ratingCount` (FR-52). Ratings of children's rides being used in matching is a Step 2 item (Chapter 3 subsystem table) and is out of scope here.

## 4. Acceptance tests

Format: ID, precondition, action, expected result. Each test names its FR.

### 4.1 WebSocket

| ID | Test | Expected | FR |
|---|---|---|---|
| WS-01 | Connect with a valid token | Connection accepted | FR-05, FR-14 |
| WS-02 | Connect with no or expired token | Closed with 4401 | FR-14 |
| WS-03 | Driver A subscribes to `driver:B` | Refused (4403 or error FORBIDDEN) | FR-14 |
| WS-04 | Passenger subscribes to a ride of another passenger | Refused | FR-14 |
| WS-05 | Matching creates an offer | Driver receives `offer.new` with `expiresAt`; payload matches schema | FR-47, FR-48 |
| WS-06 | Offer expires after T | Driver receives `offer.withdrawn` reason EXPIRED; next driver receives `offer.new` | FR-49 |
| WS-07 | Driver A and B: one accepts first | Winner gets 200; the other gets 410 and `offer.withdrawn`; ride has one driver only | FR-55, NFR-13 |
| WS-08 | Each status action (arrived, start, complete) | Passenger receives `ride.status` for each, in order | FR-58 to FR-62 |
| WS-09 | Driver sends `driver.location` during active ride | Passenger receives it within 3 s | FR-66, NFR-03 |
| WS-10 | A non-assigned driver, or a driver after ride completion, sends location | Rejected, not forwarded | FR-60, FR-70 |
| WS-11 | Cash confirmed | Passenger receives `payment.status` PAID | FR-44 |
| WS-12 | Kill connection for 20 s then reconnect | Client reconnects with backoff, re-subscribes, resyncs by REST; buffered location points arrive in order | FR-69 |
| WS-13 | Logout | Socket of that token closed | FR-07 |
| WS-14 | Ride rolled back (accept after cancel) | No event is sent | NFR-12 |

### 4.2 FCM

| ID | Test | Expected | FR |
|---|---|---|---|
| PN-01 | Register token twice | One row, `last_seen_at` updated | FR-81 |
| PN-02 | Register same token from another user | Token belongs to the latest user only | FR-81 **[Assumption]** |
| PN-03 | Each row N1 to N13 in Section 2.2 | The target user receives exactly one push (test with FCM stub), none for rows marked no push | FR-81 |
| PN-04 | FCM returns UNREGISTERED | Token marked `is_active = false`, not used again | FR-81 |
| PN-05 | User with two devices | Both receive the push | FR-81 |
| PN-06 | Transaction rollback | No push | NFR-12 |
| PN-07 | App in background with no socket | Push received; opening app shows correct status by REST | FR-81 |
| PN-08 | Push payload inspection | No phone number or full address | privacy **[Assumption]** |

### 4.3 Ratings

| ID | Test | Expected | FR |
|---|---|---|---|
| RT-01 | Passenger rates driver 5 stars after Completed | 201; driver count +1; average updated | FR-76, FR-78 |
| RT-02 | Driver rates passenger | 201; passenger average updated | FR-76 |
| RT-03 | Rate a ride that is In Progress or Cancelled | 409 `RIDE_NOT_COMPLETED` | FR-76 |
| RT-04 | Third person rates | 403 | FR-14, FR-76 |
| RT-05 | Rate the same ride twice by the same person | Second is 409 `ALREADY_RATED`; averages unchanged | FR-77 |
| RT-06 | Two identical requests sent at the same moment | Exactly one row exists (unique constraint) | FR-77, NFR-13-style concurrency |
| RT-07 | Rate at 23 h 59 min | 201 | FR-77 |
| RT-08 | Rate at 24 h 01 min | 409 `RATING_WINDOW_CLOSED` | FR-77 |
| RT-09 | Stars 0, 6, or text | 422 | FR-76 |
| RT-10 | Average check: ratings 5, 4, 3 | avg 4.00, count 3 | FR-78 |
| RT-11 | Skip, then rate from history within 24 h | 201 | UC-12 |
| RT-12 | Passenger rates, driver has not: each side is independent | Both can rate separately | FR-76 |
| RT-13 | `GET /me/ratings` | Returns own average and count only | FR-79 |
| RT-14 | Completion pushes prompt to rate (N7) | Passenger receives it | FR-76, FR-81 |

## 5. To be completed later (يُستكمل لاحقاً)

| Item | Reason |
|---|---|
| Align Section 2.2 with the final T1 to T12 table and exact status enum names | The full Section 3.3.4 text is not in the knowledge available to this document; **[Source required]** |
| Confirm the ratings paths and `device_tokens`/`ratings` columns against the full Appendix 3-A and ERD | Only part of Appendix 3-A is available; paths marked **[Assumption]** |
| Actual values of heartbeat, backoff, location cadence, window, T, N, W, R | Placeholders; the decision sheet for temporary values is in progress (task by Fahd, due 2026-12-30) |
| Notification wording (Arabic) | UI copy, to be agreed with design |
| Child rides and emergency notifications (FR-23 to FR-29) | Not yet designed (figures file); belongs to a later step |
| Electronic payment events | Depend on pending decisions (D-06, D-07) |
| Load test of WebSocket at trial scale | Needs real device and network testing [Source required] |

## 6. Security notes for the closed trial

- Closed trial with volunteer drivers and no real money (OQ-09, 18 Dec 2026). Legal opinion is still required before any public operation.
- Enforce role and ownership on every socket subscription, not only at connection (FR-14).
- Use WSS only; keep FCM server credentials in environment secrets, not in the repository (Docker Compose and CI as per the approved stack).
- Rate-limit `POST /rides/{id}/rating` and `POST /me/device-tokens` **[Assumption]**.
- Comments in ratings are user text: escape on display and store as plain text.

## 7. Self-review against the quality criteria

1. **Coverage:** WebSocket (1), FCM and device tokens (2), ratings FR-76 to FR-79 (3), acceptance tests per item (4), each with FR numbers.
2. **Accuracy:** facts are taken from the named files; everything else is flagged.
3. **Completeness:** gaps are listed in Section 5 with reasons.
4. **Consistency:** Mishwar, ILS, closed trial with volunteers, Flutter + FastAPI + PostgreSQL/PostGIS.
5. **Language:** English specification with an Arabic summary line at the top.
6. **Usability:** tables and IDs ready for implementation by Yasser and for review by Khaled.

## ملاحظات الجودة

تقييم خالد (مدير الجودة): المخرج صالح للتنفيذ ويتجاوز حد الاعتماد (6/10). ملاحظة مسبقة: راجعتُ فقط بداية الملف ونهايته وهيكل العناوين الذي وصلني (الملف 22942 حرفاً)، ولم أرَ الجزء الأوسط من القسم 2.2 (مصفوفة N1…) ولا القسم 3 (endpoints التقييمات والمتوسط والنافذة) ولا 4.1 و4.2، لذلك لا أعتمد ما فيها إلا بعد مراجعتها. نقاط القوة: 1) التزام جيد بقاعدة عدم اختراع المصادر؛ كل ما لا أصل له وُسم [Assumption] أو [Source required]، والقيم الرقمية (heartbeat، backoff، cadence، T، N، W، R) موسومة كقيم مؤقتة. 2) البنية مطابقة للطلب: قنوات driver:{id} و ride:{id} مع الأحداث المطلوبة، شكل JSON لكل حدث، المصادقة، إعادة الاتصال، device_tokens، التقييمات FR-76 إلى FR-79، واختبارات قبول مرقّمة لكل بند مع أرقام FR. 3) قاعدة التصميم 'WebSocket للإشعار وREST للحقيقة' سليمة، وتتجنب إعادة تصميم المبني. 4) الاتساق مع القرارات: الشيكل ILS، التجربة المغلقة بسائقين متطوعين (OQ-09)، وتنبيه الرأي القانوني قبل التشغيل العام. 5) اختبارات التقييمات (RT-01…RT-14) جيدة وتغطي الحدود (23:59 مقابل 24:01) والتزامن (RT-06). ملاحظات يجب إصلاحها (دقيقة وقابلة للتنفيذ): 1) تكرار العنوان الرئيسي: يوجد عنوانان H1 متقاربان («...API Contract» ثم «...and Ratings»). احذف الثاني أو حوّله إلى سطر ترويسة، فالمستند يجب أن يحمل عنواناً واحداً. 2) تناقض في المواعيد والمسؤوليات: الترويسة تذكر 'Implementer: Yasser' و'Deadline: 2026-12-30'. الموعد 30 ديسمبر هو موعد GP1 التوثيقي، وGP2 دون تواريخ حتى يُعلن الجدول الرسمي. إن لم يكن هناك مصدر لهذا الموعد لـ Build Step 3 فوسمه [Assumption] أو احذفه. 3) إسناد مهمة 'decision sheet' إلى فهد بموعد 2026-12-30 في القسم 5: تأكد من وجود مصدر لها في المكتبة، وإلا فوسمها [Source required]. 4) 'NFR-13-style concurrency' في RT-06 صياغة غير دقيقة وتوحي بمرجع غير مؤكد؛ اذكر رقم NFR الفعلي بعد التحقق أو احذف الإشارة. وكذلك تحقق من NFR-03 وNFR-06 وFR-105 وD-06/D-07 في الترويسات مقابل ملف المتطلبات. 5) في 1.4: تعارض خفيف بين قيم payment.status (PENDING/PAID/FLAGGED) وما هو مبني في Build Step 2 للدفع النقدي؛ طابقها مع الكود الفعلي ووسمها بوضوح كما فعلت مع enum الحالات. 6) سلوك السيرفر في drive

---

أُنشئ في شركة «سما» (AI Company OS).

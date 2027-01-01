# خطة بناء MVP التجريبي لمشوار: الميزات والـ endpoints والترتيب

| | |
|---|---|
| المنفّذ | عمر — المدير التقني CTO |
| الحالة | مكتملة (جودة 8/10) |
| التاريخ | 2027-01-01 |
| الملف الأصلي | خطة بناء MVP التجريبي لمشوار Mishwar الميزات والـ endpoints .md |

## المطلوب
حوّل الميزات الحرجة للتجربة المغلقة (المطابقة، قبول الرحلة، حالات الرحلة، التتبع المباشر، الأجرة الثابتة، التسجيل والأدوار، التقييم) إلى متطلبات ثم API endpoints ثم منطق خلفي ثم اختبارات. التقنية المعتمدة: Flutter وFastAPI وPostgreSQL/PostGIS وDocker Compose. اعتمد على كود مشوار الحالي وتقرير الميزات وفصول GP1. حدد ما هو منجز وما هو ناقص وما هو افتراض. لا تضع تواريخ حتى يُعلن جدول GP2.

## الملخص
خطة بناء MVP التجريبي لمشوار (Mishwar) للتجربة المغلقة مع سائقين متطوعين: تحويل الميزات الحرجة السبع إلى متطلبات ثم endpoints ثم منطق خلفي ثم اختبارات، مع جدول المنجز والناقص والافتراضات وترتيب البناء بالسبرنتات دون تواريخ.

## المحتوى
# خطة بناء MVP التجريبي لمشوار (Mishwar): الميزات والـ endpoints والترتيب

# Mishwar Pilot MVP Build Plan: Features, Endpoints and Order

**ملخص عربي:** هذه الخطة تحوّل الميزات السبع الحرجة للتجربة المغلقة (المطابقة، قبول الرحلة، حالات الرحلة، التتبع المباشر، الأجرة الثابتة، التسجيل والأدوار، التقييم) إلى متطلبات ثم endpoints ثم منطق خلفي ثم اختبارات. التقنية: Flutter وFastAPI وPostgreSQL/PostGIS وDocker Compose. لا تواريخ حتى يُعلن جدول GP2 الرسمي. كل ما ليس له مصدر موسوم [افتراض] أو [مصدر مطلوب].

**Prepared by:** Omar (CTO), Sama Company, for the project owner.
**Supervisor:** Dr. Mohammad Hussein (title and full name on the cover remain an open item, per owner decisions of 18 Dec 2026).

---

## 1. Scope and Constraints

| Item | Statement | Source |
|---|---|---|
| Pilot type | Closed pilot with volunteer drivers, no real money. Legal opinion still required before any public operation. | Owner decision 18 Dec 2026 (OQ-09 / RD-08) |
| Currency | Israeli shekel (ILS, ₪) | Owner decision 18 Dec 2026 |
| Pilot fare parameters | Base 5.00 ₪, 2.50 ₪ per km, rounding 0.10 ₪, no commission. These are pilot values only. | Task brief (decision of 25 Dec) |
| Stack | Flutter, FastAPI, PostgreSQL/PostGIS, Docker Compose, CI; admin dashboard in Flutter Web | القرارات المعتمدة.md (ED-42, ED-46) |
| Architecture | Layered modular monolith, REST + WebSocket | القرارات المعتمدة.md (ED-43, ED-45) |
| Maps and routing | Proposed: OSM via flutter_map, self-hosted OSRM on Docker with Geofabrik data, Nominatim/Photon plus a local points table in PostGIS. Adopted only after a 10-ride test in Ramallah and Al-Bireh compared with Google. If not done before 30 Dec, it is the first GP2 task. | Owner decisions; القرارات المعتمدة.md (ED-49: test pending) |
| Dates | None. The official GP2 schedule is not announced. | الأسئلة المفتوحة.md (OQ-02) |
| Values in reports | Matching values R, T, N, fare values and rating thresholds are placeholders until agreed and tested. | التقرير — الفصل 4 |

**Note on dates:** the code status file is dated 25 Dec 2026. Today is 1 Jan 2027, so the GP1 target of 30 Dec 2026 has passed. Whether GP1 was submitted is not stated in the knowledge files [مصدر مطلوب]. This plan therefore does not assume it.

---

## 2. Status: Done, Missing, Assumed

### 2.1 Done (per كود مشوار — الحالة الحالية.md, Build Step 1, sprints S0 and S1)

| Area | Endpoint | Use case / FRs |
|---|---|---|
| System | `GET /api/v1/health` | System check |
| Registration | `POST /api/v1/auth/register/passenger` | UC-01; FR-01, FR-03, FR-04 |
| Registration | `POST /api/v1/auth/register/driver` (saved as pending) | UC-02; FR-02 |
| Login | `POST /api/v1/auth/login`, `POST /api/v1/auth/logout` | UC-03; FR-05 to FR-07 |
| Profile | `GET/PATCH /api/v1/me`, `POST /api/v1/me/password` | UC-04; FR-16 to FR-19 |
| Admin | `GET /api/v1/admin/drivers`, `POST .../{id}/approve`, `POST .../{id}/reject` | UC-15; FR-86, FR-87 |
| Admin | `POST /api/v1/admin/users/{id}/actions` | UC-17; FR-89, FR-90 |

Role and ownership are checked on the server for every request (FR-14). The same file notes an error format; its details are truncated in the supplied excerpt [مصدر مطلوب: full error format].

Other items listed in the code status file title (Flutter app and admin dashboard state) are not detailed in the supplied excerpt. Their exact completion must be verified against the repository before S2 starts [مصدر مطلوب].

### 2.2 Missing (not built; planned in the roadmap)

| Feature | Roadmap sprint | Source |
|---|---|---|
| Routing integration, point validation, quotes per vehicle type, fare lock, idempotent ride request, passenger map screens | S2 (M2) | خارطة الطريق GP1 و GP2.md |
| Availability switch, driver location while online, eligibility query, rotation offers, timeouts, accept/reject, single-accept guarantee | S3 (M3) | same |
| Ride states, live tracking, history, rating | Later sprints S4 onward [افتراض: exact split, since the excerpt of the roadmap stops at S3] | same |

The audit file states the audit's own baseline was "nothing implemented". This is now superseded by the code status file for S0 and S1 only.

### 2.3 Assumptions and open questions

| ID | Item | Tag |
|---|---|---|
| A-1 | Matching values R (radius), T (timeout), N (max offers) are placeholders | [افتراض] per التقرير — الفصل 4 |
| A-2 | Routing provider (OSRM) is not final until the 10-ride test | [افتراض] |
| A-3 | OSRM does not know live checkpoints and closures; pilot fare uses distance only | Owner decision; accepted risk |
| A-4 | Payment is cash only in the pilot (prototype screen 6 shows cash payment) | [افتراض] for the pilot, consistent with no real money |
| A-5 | Three WebSocket channels exist in the API design (Ch. 3 App. 3-A); their names are not in the supplied excerpts | [مصدر مطلوب] |
| A-6 | Supervisor title and full name for the cover | Open (owner decision) |
| A-7 | Legal opinion before public operation | Required, open |

---

## 3. Requirements for the Seven Critical Features

The specific FR numbers beyond those in the code status file are not in the supplied excerpts. The full list (115 FRs, 22 NFRs) is in Chapter 3. Where I cite a known FR range I name the source; otherwise I tag [مصدر مطلوب: FR ids from Ch. 3]. Known ranges: fare quote and fare lock FR-35 to FR-41 (التقرير — الفصل 4, objective O4); live tracking within 3 seconds, UC-10, NFR-03 (same); rotation matching UC-06 (same).

| # | Feature | Pilot requirement (plain statement) | Trace |
|---|---|---|---|
| R1 | Registration and roles | Passenger self-registers. Driver applies and stays pending until admin approval. Roles: passenger, driver, admin. Server checks role and ownership. | UC-01..03, UC-15; FR-01..07, FR-14, FR-86, FR-87 (done) |
| R2 | Fixed fare | Fare computed from route distance, shown before confirmation and locked on request. Per vehicle type. Formula for the pilot: `fare = round_to_0.10(5.00 + 2.50 × km)` ₪. | FR-35..41; O4; pilot values [افتراض: pilot only] |
| R3 | Ride request | Passenger picks pickup and destination, sees the fare, confirms. Request is idempotent (no duplicate on retry). Cancel allowed while searching. | Roadmap S2; prototype screens 2-4 |
| R4 | Matching | Eligible drivers are selected by availability, distance and vehicle type; offers go in rotation for fairness; timeout moves to the next driver. | UC-06; O5; roadmap S3; values R, T, N [افتراض] |
| R5 | Ride acceptance | Driver sees the request with a countdown and accepts or rejects. Only one driver can win a request (single-accept guarantee). | Roadmap S3; prototype screen 8 |
| R6 | Ride states | Defined lifecycle with allowed transitions only, and every change stored with a time. | State machine diagram in Ch. 3 [مصدر مطلوب: state names]; proposal in 4.3 below [افتراض] |
| R7 | Live tracking | Driver location is sent while online or on a ride; passenger sees it within 3 seconds. | UC-10; NFR-03 |
| R8 | Rating | After completion the passenger rates the driver 1 to 5 stars. One rating per completed ride. | Prototype screen 7; Feature SF for ratings (owner: Aya) |

---

## 4. API Endpoints

All under `/api/v1`, JWT bearer auth, server-side role checks, errors in the existing error format. The new endpoint names below are a **proposal** [افتراض] to be reconciled with API contract v1 (task PR-3 in خارطة الطريق) and Ch. 3 App. 3-A (about 25 REST endpoints and 3 WebSocket channels, per تقرير تدقيق المشروع.md). If the Appendix names differ, the Appendix wins.

### 4.1 Existing (done)
See section 2.1.

### 4.2 New REST endpoints

| Sprint | Method and path | Role | Purpose |
|---|---|---|---|
| S2 | `POST /places/validate` | passenger | Check a point is inside the service area (PostGIS) |
| S2 | `POST /fares/quote` | passenger | Distance via OSRM, returns fare per vehicle type and a quote id with expiry |
| S2 | `POST /rides` | passenger | Create a request from a quote id; requires `Idempotency-Key` header; locks the fare |
| S2 | `GET /rides/{id}` | passenger / assigned driver | Ride details and state |
| S2 | `POST /rides/{id}/cancel` | passenger | Cancel while allowed by state |
| S3 | `PUT /driver/availability` | driver (approved) | Online or offline |
| S3 | `POST /driver/location` | driver | Location update (REST fallback) |
| S3 | `GET /driver/offers/current` | driver | Current offer, if any (recovery after reconnect) |
| S3 | `POST /offers/{id}/accept` | driver | Accept; single-accept guarantee |
| S3 | `POST /offers/{id}/reject` | driver | Reject; moves to the next driver |
| S4 | `POST /rides/{id}/arrived` | driver | State: driver arrived |
| S4 | `POST /rides/{id}/start` | driver | State: in progress |
| S4 | `POST /rides/{id}/complete` | driver | State: completed; cash recorded |
| S4 | `GET /me/rides` | passenger, driver | History |
| S5 | `POST /rides/{id}/rating` | passenger | Rating 1 to 5 |

Sprint numbers for S4 and S5 are [افتراض]: the supplied roadmap excerpt shows S0 to S3 only.

### 4.3 Ride state machine (proposal) [افتراض]

`requested → searching → accepted → driver_arrived → in_progress → completed`, with `cancelled` (from requested, searching, accepted, driver_arrived per rules) and `no_driver_found` (from searching after all offers expire). Invalid transitions return a 409 error. The official names must be aligned with the state machine diagram in Chapter 3.

### 4.4 WebSocket channels (proposal) [افتراض]

| Channel | Direction | Content |
|---|---|---|
| `/ws/driver` | server to driver | New offer, offer expiry, ride cancelled |
| `/ws/passenger/rides/{id}` | server to passenger | State changes, driver location |
| driver location uplink | driver to server | Lat/lng, heading, timestamp, every few seconds [افتراض: interval to be tuned against the 3-second NFR-03] |

Auth on connect by JWT; the server checks the user is the owner of that ride.

---

## 5. Backend Logic

### 5.1 Fare quote and lock
1. Validate both points inside the service area (PostGIS polygon) [service areas table is in the ERD review, PR-4].
2. Request distance from OSRM. Until the routing test is done, any provider result is provisional.
3. Compute the fare per vehicle type with pilot parameters (5.00 + 2.50 per km, round 0.10 ₪, no commission). Vehicle-type multipliers are not defined in the sources [مصدر مطلوب]; for the pilot use one rate for all types [افتراض].
4. Store a `fare_quote` row with expiry. `POST /rides` copies the quote amount into the ride and never recomputes it.

### 5.2 Idempotent request
Unique constraint on (passenger, idempotency key). A repeat returns the original ride. A passenger may have only one active ride [افتراض].

### 5.3 Eligibility and rotation
- Eligible: approved, online, not on a ride, matching vehicle type, location fresh (age below a limit) and within radius R by PostGIS `ST_DWithin`.
- Order: rotation by the time since the driver's last offer or ride, ties broken by distance. This implements the fairness idea in UC-06; exact rule per Ch. 3.
- Offer timeout T; maximum N offers before `no_driver_found`. R, T, N are placeholders [افتراض].

### 5.4 Single-accept guarantee
Acceptance runs in one transaction with a conditional update: `UPDATE rides SET driver_id=:d, state='accepted' WHERE id=:r AND state='searching'`. If zero rows changed, return 409. The offer must also be still pending and owned by that driver. A background task expires offers and sends the next one; it must be safe to run twice.

### 5.5 Tracking
Store the latest driver location in a table with a PostGIS point (one row per driver), and optionally a ride trail table for history [افتراض]. Broadcast to the ride's passenger channel. Redis is only "proposed" (ED-48) and is not needed for a pilot of a few volunteers [افتراض].

### 5.6 Completion and rating
On completion store the final distance (for information only) and mark payment as cash. Rating allowed once, only by the ride's passenger, only when completed. Update the driver's average.

### 5.7 Audit
Every ride state change is written with actor and time. Admin actions are already covered by UC-17; the audit logs table is in the ERD review (PR-4).

---

## 6. Data Model Additions [افتراض: to be reconciled with the 14-table ERD]

| Table | Key columns |
|---|---|
| service_areas | id, name, polygon (PostGIS) |
| fare_quotes | id, passenger_id, pickup, dropoff, distance_m, vehicle_type, amount_ils, expires_at |
| rides | id, passenger_id, driver_id, quote_id, fare_ils, state, idempotency_key, timestamps |
| ride_offers | id, ride_id, driver_id, state, expires_at |
| driver_locations | driver_id, point, updated_at |
| ride_events | id, ride_id, from_state, to_state, actor, at |
| ratings | id, ride_id (unique), stars 1 to 5, comment |

All via Alembic migrations with PostGIS enabled from the first migration (تقرير تدقيق المشروع.md, M1-2).

---

## 7. Tests

| Area | Test | Type |
|---|---|---|
| Fare | 5.00 + 2.50 × km rounded to 0.10: e.g. 4.0 km gives 15.00 ₪ | Unit |
| Fare | Locked fare unchanged if parameters change after request | Integration |
| Request | Same Idempotency-Key twice creates one ride | Integration |
| Request | Point outside the service area rejected | Integration |
| Matching | Offline, pending, wrong vehicle type and busy drivers never get offers | Integration |
| Matching | Rotation: driver who waited longest is offered first among equals | Unit |
| Matching | Timeout moves to the next driver; after N the ride becomes no_driver_found | Integration |
| Acceptance | Two drivers accept at once: exactly one 200, one 409 | Concurrency |
| States | Every invalid transition returns 409 | Unit |
| Authorization | Driver cannot read another ride; passenger cannot accept offers (FR-14) | Integration |
| Tracking | Location reaches passenger within 3 seconds (NFR-03) | Measured test on local network |
| Rating | One rating per ride; not before completion; range 1 to 5 | Integration |
| End to end | Register, admin approves driver, passenger quotes and requests, driver accepts, arrives, starts, completes, passenger rates | E2E |
| Routing | 10 rides in Ramallah and Al-Bireh: OSRM vs Google distance | Field test (see section 9) |

CI (GitHub Actions) runs lint and tests on every PR (S0 exit criterion in خارطة الطريق).

---

## 8. Build Order (no dates)

| Order | Step | Depends on | Exit criterion |
|---|---|---|---|
| 0 | Verify repo state against section 2.1 and confirm the Flutter shell status | — | Checklist signed |
| 1 | Routing test, 10 rides, if not done (PR-2) | — | Decision recorded; if not done it is the first GP2 task |
| 2 | API contract v1 reconciled with this plan (PR-3) | — | Endpoint names fixed |
| 3 | S2: places validation, quotes, fare lock, idempotent request, passenger map screens | S1, step 1 | Passenger requests a ride with a locked fare (roadmap S2 criterion) |
| 4 | S3: availability, location, eligibility, offers, accept/reject | S2 | One driver wins each request |
| 5 | S4: states, tracking, history | S3 | Full ride from request to completion |
| 6 | S5: rating, pilot hardening, volunteer onboarding | S4 | E2E test passes |

Roles follow the roadmap: Sama (matching, routing, tracking), Toleen (booking, fare), Aya (offers, rating, admin). The supplied excerpt lists leads for S2 and the start of S3 only; assignments beyond that are [افتراض] from the feature ownership in the project description.

---

## 9. Risks and Pilot Conditions

| Risk | Handling |
|---|---|
| Routing accuracy on local roads (R-06) | Tested only in GP2; 10-ride test |
| No live checkpoint or closure data in any provider | Fare is distance-based; disclose to volunteers |
| Concurrent acceptance | Conditional update and concurrency test |
| Legal status | Closed pilot, volunteers, no real money; legal opinion required before public operation |
| Volunteer driver data | Collect only what registration needs; consent wording to be agreed [مصدر مطلوب] |

---

## 10. Yet to Complete (يُستكمل لاحقاً)

- Exact FR ids per feature: need Chapter 3 text (only partial excerpts were supplied).
- Official state names and WebSocket channel names from Ch. 3 App. 3-A.
- Vehicle-type fare differences (not defined in the sources).
- Values R, T, N: need agreement and simulation (O5).
- Sprint split from S4 onward: the roadmap excerpt stops at S3.
- Field data (10-ride routing test, volunteer list): only obtainable on the ground, not from the system.

## 11. Self-Check Against Quality Criteria

1. **Coverage:** all seven features are taken through requirements, endpoints, logic and tests; done, missing and assumed are separated.
2. **Accuracy:** facts carry file names; the rest is tagged.
3. **Completeness:** gaps are listed in section 10 with reasons.
4. **Consistency:** Mishwar, ₪, closed pilot, Flutter + FastAPI + PostGIS, OSM + OSRM pending test, no dates.
5. **Language:** Arabic summary at top, English technical text.
6. **Usability:** headings and tables, ready to copy into the implementation backlog.

## ملاحظات الجودة
القرار: يُعتمد المخرج (8/10، والحد 6/10). الخطة صالحة للاستخدام في backlog GP2. الملاحظات التالية للتحسين ولا تمنع الاعتماد.

نقاط القوة:
1. تغطّي الميزات السبع كلها بالتسلسل المطلوب: متطلبات ثم endpoints ثم منطق خلفي ثم اختبارات.
2. تفصل بوضوح بين المنجز (S0 وS1) والناقص والافتراضات، ويظهر ذلك في الجدول 2.1 و2.2 و2.3.
3. تلتزم بقرارات المالك: الشيكل، تجربة مغلقة بلا أموال حقيقية، الرأي القانوني مطلوب، ومزود الخرائط معلّق حتى اختبار 10 رحلات، وإن لم يُنفَّذ فهو أول مهمة في GP2.
4. تخلو من التواريخ، وتنبّه إلى أن موعد 30 ديسمبر مضى دون أن تفترض حالة تسليم GP1.
5. تستخدم الوسوم [افتراض] و[مصدر مطلوب] باتساق، وتجعل ملحق API في الفصل 3 هو المرجع عند اختلاف الأسماء.

ملاحظات التحسين:
1. عنوان القسم 3 يقول «الميزات السبع»، لكن الجدول فيه ثماني صفوف (R1 إلى R8) لأن R6 (حالات الرحلة) وR7 (التتبع) منفصلان. وهذا يفتح احتمال تعارض مع الملخص الذي يذكر المطابقة وقبول الرحلة وحالات الرحلة والتتبع والأجرة والتسجيل والتقييم. الإصلاح: اذكر صراحةً أن المطابقة وقبول الرحلة معاً يشكّلان R4 وR5، أو وحّد العدّ والعناوين.
2. في الجدول 3 جاء بند التقييم بصيغة «Feature SF for ratings (owner: Aya)» دون رقم SF. الإصلاح: اكتب رقم الميزة الفعلي من تقرير الميزات (SF-xx) أو وسمه [مصدر مطلوب].
3. جدول القسم 1 ينسب معاملات الأجرة (5.00 و2.50 والتقريب 0.10) إلى «Task brief (decision of 25 Dec)». هذا ليس ملفاً مرجعياً في المكتبة، وقرارات المالك المذكورة مؤرخة 18 ديسمبر وتقول إن قيم الأجرة أمثلة. الإصلاح: اربط المصدر بملف محدد، أو اكتب [افتراض: قيم تجريبية بانتظار الاعتماد]، ولا تعرض 5 و2.5 على أنها قرار.
4. أرقام ED-42 وED-43 وED-45 وED-46 وED-49 وR-06 وPR-2 وPR-3 وPR-4 وO4 وO5 وNFR-03 وFR-35 إلى 41 يجب التحقق منها على الملفات الأصلية قبل الإدراج في الـ backlog. الإصلاح: أضف عمود تحقق، أو اطلب من غيداء وجنى مطابقتها مع الفصول والقرارات.
5. في 2.1 ذُكرت جداول الأرقام FR وUC للمنجز، لكن تفاصيل رسالة الخطأ مقطوعة. الإصلاح: أكمل من ملف «كود مشوار — الحالة الحالية» أو أبقِ الوسم [مصدر مطلوب] ظاهراً في الـ backlog.
6. تقسيم S4 وS5 (الحالات والتتبع والتقييم) افتراض موسوم. جيد، لكن اجعل التحقق منه مهمة صريحة

---
أُنشئ في شركة «سما» (AI Company OS).

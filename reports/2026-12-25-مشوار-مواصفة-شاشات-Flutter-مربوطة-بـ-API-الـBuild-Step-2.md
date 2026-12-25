# مشوار: مواصفة شاشات Flutter مربوطة بـ API الـBuild Step 2

| | |
|---|---|
| المنفّذ | ياسر — مبرمج ومطور برمجيات |
| الحالة | مكتملة (جودة 7/10) |
| التاريخ | 2026-12-25 |
| الملف الأصلي | Mishwar Flutter Screen Specification Mapped to Build Step 2 .md |

## المطلوب

حضّر مواصفة لتطبيق Flutter (راكب وسائق) تعتمد على الـendpoints المبنية فعلاً. لكل شاشة من النموذج الأولي (screen-01 إلى screen-08): الـendpoint المستدعى، الحقول المرسلة والمستلمة، حالات التحميل والخطأ (رموز الأخطاء مثل FARE_CHANGED وNO_ROUTE وOUTSIDE_SERVICE_AREA وOFFER_EXPIRED)، ومتى تعمل polling (كل 3 ثوانٍ حتى يُبنى WebSocket). أضف هيكل مجلدات مقترح للتطبيق (state management بسيط) وترتيب البناء. Markdown بالإنجليزية.

المرجع: ملف المكتبة «كود مشوار — Backend Build Step 2 (الرحلات).md» والفصل 3 (Appendix 3-A و3-B والـ state machine). الـbackend مبني ومختبر؛ لا تعيدوا تصميم ما هو مبني، بل ابنوا عليه.

## الملخص

سلّمتُ مواصفة Flutter (راكب وسائق) بالإنجليزية مرتبطة بالـ endpoints المبنية فعلاً في Build Step 2: لكل شاشة من screen-01 إلى screen-08 الـ endpoint والحقول وحالات التحميل والخطأ وقواعد الـ polling كل 3 ثوانٍ، مع هيكل مجلدات وترتيب بناء. ما لا يظهر في المصادر وُسم [افتراض] أو [مصدر مطلوب]، ولم أخترع أسماء حقول أو رموز أخطاء غير مذكورة.

## المحتوى

# Mishwar: Flutter Screen Specification Mapped to Build Step 2 API

# Mishwar: Flutter Screen Specification Mapped to Build Step 2 API

**ملخص عربي:** مواصفة تطبيق Flutter (راكب وسائق) لمشروع Mishwar (مشوار) تعتمد على الـ endpoints المبنية فعلاً في Build Step 2 (الرحلات)، مع الـ polling كل 3 ثوانٍ إلى أن يُبنى WebSocket. الأجرة بالشيكل (ILS ₪) والقيم أمثلة فقط. التجربة مغلقة مع سائقين متطوعين دون أموال حقيقية. المشرف: د. محمد حسين (اللقب والاسم الكامل على الغلاف ما زالا مفتوحين).

**Tags used:** [VERIFIED-SRC] = taken from a library file (named). [افتراض] = assumption, to be confirmed. [مصدر مطلوب] = no source available in the current knowledge.

---

## 1. Scope and rules

1. The backend is built and tested. This document **builds on it and does not redesign it** (task brief).
2. Only endpoints listed as built in *كود مشوار — Backend Build Step 2 (الرحلات).md* are called. Endpoints in Appendix 3-A of *التقرير — الفصل 3 التحليل والتصميم (جزء 2).md* that are not listed as built in Step 2 (for example registration and login) are marked **[Step 1 / Appendix 3-A, not re-verified here]**.
3. API base path: `/api/v1` (source: Backend Build Step 2 file). Interactive docs: `http://localhost:8000/docs` when run with Docker Compose.
4. Error body format (source: Backend Build Step 2 file, Appendix 3-A): `{"error": {"code": "...", "message": "..."}}`. The app must parse `error.code` for logic and show a localised message, not the raw `message`.
5. Role and ownership are checked on the server for every request (FR-14). The app hides what a role cannot do but never relies on that for security.
6. Currency is ILS (₪). Fare values in the prototype are examples only. Sample fare settings (Appendix 3-B): base 1.00, 0.30 per km, step 0.10, commission 10 % (Backend Build Step 2 file). These are placeholders.
7. Identity: olive green `#1E4D3A` primary, taxi yellow `#F5C518` for the primary action only, stone grey `#EDEFE9` background. Fonts: IBM Plex Sans Arabic (UI), Reem Kufi (logo). Arabic RTL first.
8. The map in the prototype is a drawing. The chosen direction is OpenStreetMap via `flutter_map`, with OSRM on the server. It is approved only after the 10-trip test in Ramallah and Al-Bireh compared with Google (owner decision, 18 Dec 2026). If the test is not run before 30 Dec it becomes the first GP2 task.
9. No live checkpoint or closure data: no provider knows it in real time. The app must not claim it.

---

## 2. Built endpoints used by the app

| Endpoint | Role | Use case / FRs | Source |
|---|---|---|---|
| `POST /api/v1/fares/quote` | Passenger | UC-05 step 4; FR-32 to FR-35, FR-94 (OSRM road distance, fare per vehicle type, ILS) | Build Step 2 file |
| `POST /api/v1/rides` | Passenger | UC-05 steps 6 to 8; FR-36 to FR-40 (fare locked; 409 `FARE_CHANGED` until confirmed) | Build Step 2 file |
| `GET /api/v1/rides`, `GET /api/v1/rides/{id}` | Passenger / Driver | FR-72, FR-73 (history newest first; details with driver card FR-52) | Build Step 2 file |
| `POST /api/v1/rides/{id}/cancel` | Passenger / Driver | UC-08; FR-63, FR-64 (passenger cancel; driver cancel returns ride to Searching; no-show after W min) | Build Step 2 file |
| `POST /api/v1/driver/availability` | Driver | UC-14; FR-53 | Build Step 2 file |
| `POST /api/v1/driver/location` | Driver | UC-10; FR-66, FR-69 | Build Step 2 file |
| `GET /api/v1/driver/offer` | Driver | UC-06, UC-07; FR-47 to FR-57 | Build Step 2 file |
| `POST /api/v1/offers/{id}/accept`, `/reject` | Driver | UC-06, UC-07; FR-47 to FR-57 | Build Step 2 file |
| `POST /api/v1/rides/{id}/arrived`, `/start`, `/complete` | Driver | UC-09; FR-58 and following | Build Step 2 file (row is truncated in the knowledge; FR range end is [مصدر مطلوب]) |
| `POST /api/v1/admin/fare-settings` | Admin | Creates a new fare-settings version | Build Step 2 file (admin dashboard, not part of this mobile spec) |
| `POST /api/v1/admin/users/{id}/actions` | Admin | UC-17; FR-89, FR-90 | Build Step 2 file (admin dashboard) |
| `POST /auth/login`, `POST /auth/register/passenger`, `POST /auth/register/driver`, `POST /auth/logout`, `GET/PATCH /me` | Public / Any | FR-01 to FR-07, FR-16 to FR-19 | Appendix 3-A in Chapter 3 part 2. **Paths there have no `/api/v1` prefix; the final built path must be checked in `/docs` [مصدر مطلوب].** |

**Not built yet (do not call, do not mock as real):** WebSocket events and push notifications (FR-62, FR-81; apps poll for now), ratings, trip sharing, photo upload, Dijkstra/A* experiment (FR-96 to FR-98). (Source: Build Step 2 file.)

---

## 3. Ride state machine (client view)

Source: Chapter 3 state machine (T1 to T12) as summarised in *أشكال الفصل 3 ومراجعتها.md* and ride flow in *الفصل 3 (جزء 2)*. Status names seen in sources: REQUESTED, SEARCHING, In Progress, completion, cancellation. The full list of exact status strings returned by the API is **[مصدر مطلوب]: read from `/docs` before coding enums.**

Client rules:
- After a successful `POST /rides` the ride is `SEARCHING` with a locked fare and vehicle type.
- A driver cancel after acceptance returns the ride to Searching (FR-64). The passenger screen must go back to the searching view without error.
- There is no way out of In Progress except completion (Ch. 3 state-machine note). Hide the Cancel button during In Progress. Emergency is a Step 2 feature of the report, not built.
- Unknown status from the server: show a generic "updating" state and keep polling, do not crash. [افتراض]

---

## 4. Error code catalogue

Codes confirmed by the task brief or sources are marked. Others must be taken from `/docs`.

| Code | Where | Meaning | App behaviour | Source |
|---|---|---|---|---|
| `FARE_CHANGED` | `POST /rides` (HTTP 409) | Fare settings changed since the quote; the response carries the new fare | Show the new fare, ask the passenger to confirm, resend with the new `quotedFare` | Build Step 2 file; sequence in Ch. 3 part 2 (Figure 3.4/3.5) |
| `NO_ROUTE` | `fares/quote` | No road route ("This destination cannot be reached", FR-33) | Message; stay on destination screen | Task brief; UC-05 exception 4b |
| `OUTSIDE_SERVICE_AREA` | `fares/quote` | Point outside the service area (Ramallah and Al-Bireh box) | Message; return to step 2 (choose points) | Task brief; UC-05 exception 4a |
| `OFFER_EXPIRED` | `accept` / `reject` | The offer timed out (T = 20 s placeholder) or was taken by another driver | Remove offer card, show short message, resume offer polling | Task brief |
| `INVALID_POINTS` | quote | Identical or invalid points | Message; stay | Ch. 3 part 2 sequence (FareService) [exact HTTP code: مصدر مطلوب] |
| Map service unavailable | quote | OSRM down | "Prices are temporarily unavailable, please try again"; no ride created | UC-05 exception 4c; code name [مصدر مطلوب] |
| Active ride exists | `POST /rides` | Passenger already has an active ride | Open the active ride screen instead | UC-05 exception 7b; code name [مصدر مطلوب] |

Generic handling for all screens:

| Condition | Behaviour |
|---|---|
| Network failure / timeout | Inline error with Retry; keep the last good data on screen |
| 401 | Clear token, go to Log in (screen-01) |
| 403 | Message "not allowed"; go to role home |
| 5xx | Generic error with Retry |
| Unknown `error.code` | Show `message` fallback; log the code |

---

## 5. Polling rules (until WebSocket is built)

Source: Build Step 2 file ("the apps poll for now"). Interval of **3 seconds** is from the task brief.

| Screen | What is polled | Interval | Starts when | Stops when |
|---|---|---|---|---|
| Passenger waiting / driver found / on trip (screen-04 to 06) | `GET /rides/{id}` | 3 s | Ride created | Status is completed or cancelled, or screen is closed |
| Driver available (screen-07) | `GET /driver/offer` | 3 s | Driver set Available | Driver goes Offline, accepts an offer, or screen closed |
| Driver active trip | `GET /rides/{id}` | 3 s | Offer accepted | Trip completed or cancelled |
| Driver location upload | `POST /driver/location` | [افتراض] every 3 s while available or on trip | Available or active trip | Offline / trip ends |

Rules: one timer per screen; cancel it in `dispose`; pause when the app goes to background and resume with an immediate fetch; never overlap requests (skip a tick if the previous call is still running); on 3 consecutive failures show a "connection lost" banner and continue trying. The 3 s location-to-passenger target is NFR-03 (Ch. 3 part 1 comparison file); polling every 3 s may add up to 3 s of delay, so the NFR is met only after WebSocket. [افتراض: this limitation is accepted for the closed pilot.]

---

## 6. Screen specifications

The prototype has eight Arabic screens (*شاشات مشوار العربية (النموذج الأولي).jpg*). The description in the knowledge lists only the first two exactly: 1 Log in with entry to passenger registration and driver application; 2 Set pickup and destination. Chapter 4 gives figures 4.1 to 4.3 as: Log in (UC-03), Set pickup and destination (UC-05), Fare quote and vehicle choice (UC-05). **The titles of screen-04 to screen-08 are not fully available in the current knowledge [مصدر مطلوب]; the mapping below follows the ride lifecycle and the built endpoints and must be matched against the image files `prototype/ar/screen-0X-*.png` before development.** [افتراض]

| # | Screen | Role | Status of title |
|---|---|---|---|
| 01 | Log in | Both | Confirmed (Ch. 4 Fig. 4.1) |
| 02 | Set pickup and destination | Passenger | Confirmed (Fig. 4.2) |
| 03 | Fare quote and vehicle choice | Passenger | Confirmed (Fig. 4.3) |
| 04 | Searching for a driver | Passenger | [افتراض] |
| 05 | Driver found / live trip view | Passenger | [افتراض] |
| 06 | Trip history and details | Passenger | [افتراض] |
| 07 | Driver home: availability and incoming offer | Driver | [افتراض] |
| 08 | Driver active trip | Driver | [افتراض] |

### screen-01 Log in (UC-03)

- **Endpoint:** `POST /auth/login` [Appendix 3-A, path prefix to verify in `/docs`].
- **Sends:** phone number, password. (Phone + password accounts: audit report, section 5.)
- **Receives:** bearer token with role (Appendix 3-A: "returns token with role"). Exact JSON key names: [مصدر مطلوب], read from `/docs`.
- **Behaviour:** validate form locally first (empty fields, phone format [افتراض]); on success store the token in secure storage and route by role: passenger home (screen-02) or driver home (screen-07) (D-01).
- **Loading:** primary button shows a spinner and is disabled.
- **Errors:** wrong credentials (generic message, code [مصدر مطلوب]); suspended or pending driver account (message; code [مصدر مطلوب]); network error with Retry.
- **Links:** register as passenger (UC-01), apply as driver (UC-02). Both are Step 1 flows; password reset is Build Step 2 of the report and not built. Photo upload for the driver application is not built (Build Step 2 file), so the driver application form is **out of scope for the first build** [افتراض].
- **Polling:** none.

### screen-02 Set pickup and destination (UC-05)

- **Endpoint:** none on its own. It collects two points and calls the quote on Continue.
- **Fields kept in state:** pickup (lat, lng, label), destination (lat, lng, label).
- **Behaviour:** pickup starts at the current location and can be moved on the map (Fig. 4.2). The prototype shows distance and time before prices; in the real app these come from the quote response (road distance from OSRM). Exact response field names: [مصدر مطلوب].
- **Map:** `flutter_map` with OSM tiles, subject to the approval test above. Place search uses Nominatim/Photon plus local points table (decision); no search endpoint is listed as built, so for the first build use map pin selection only. [افتراض]
- **Loading:** location permission request, then "locating" placeholder.
- **Errors:** location permission denied (let the user pick on the map); `OUTSIDE_SERVICE_AREA` and `NO_ROUTE` arrive from the quote call (see screen-03).
- **Polling:** none.

### screen-03 Fare quote and vehicle choice (UC-05)

- **Endpoint:** `POST /api/v1/fares/quote`.
- **Sends:** pickup and destination coordinates. Exact field names [مصدر مطلوب] (check `/docs`).
- **Receives:** a quote per active vehicle type (Car 4 and Comfort Car 4 in the prototype, Fig. 4.3), road distance, fare in ILS. The quoted fare is later sent back on ride creation as `quotedFare` (Ch. 3 part 2 sequence).
- **Then:** on Confirm call `POST /api/v1/rides` with pickup, destination, vehicle type, `quotedFare`. Field names [مصدر مطلوب].
- **Receives from rides:** HTTP 201 with `rideId` and `status: SEARCHING` (sequence in Ch. 3 part 2). Navigate to screen-04.
- **Loading:** skeleton cards while quoting; button spinner while creating. Disable the Confirm button after the first tap to avoid duplicates.
- **Errors:**
  - `OUTSIDE_SERVICE_AREA`: "Pickup or destination is outside the service area"; back to screen-02.
  - `NO_ROUTE`: "This destination cannot be reached"; back to screen-02.
  - `INVALID_POINTS`: identical points message; back to screen-02.
  - Map service unavailable: "Prices are temporarily unavailable, please try again"; Retry button.
  - `FARE_CHANGED` (409 on rides): dialog with the new fare; Confirm resends with the new `quotedFare`, Cancel returns to quote.
  - Active ride exists: go to the active ride screen.
- **Polling:** none.

### screen-04 Searching for a driver (passenger)

- **Endpoint:** `GET /api/v1/rides/{id}` every 3 s.
- **Shows:** locked fare, "Searching", Cancel button (waiting screen with Cancel, Ch. 3 part 2).
- **Cancel:** `POST /api/v1/rides/{id}/cancel` with a confirmation dialog. After success go to home.
- **Transitions:** when status shows an accepted driver, go to screen-05. When the search ends without a driver, the ride is cancelled without charge (UC-05 / UC-06; rotation uses R = 3 km, T = 20 s, N = 5 as placeholders, Build Step 2 file). Show "No driver available, try again" and a retry button. Exact end-of-search status name [مصدر مطلوب].
- **Errors:** polling failure banner; cancel failure with Retry; 404/403 on a ride that is not the user's: back to home.

### screen-05 Driver found and live trip view (passenger)

- **Endpoint:** `GET /api/v1/rides/{id}` every 3 s.
- **Shows:** driver card (FR-52; details with driver card come from the ride details endpoint), status text (driver on the way, driver arrived, trip in progress), fare, and driver position on the map when the response includes it. Whether the ride response contains the driver location is [مصدر مطلوب]; no passenger-side location endpoint is listed as built.
- **Cancel:** available until the trip starts. After a driver cancel the status returns to Searching (FR-64); the screen switches back to screen-04 and shows a short notice.
- **No-show:** the driver may cancel after W = 5 min (placeholder) if the passenger does not show (FR-63/64).
- **Completed:** stop polling, show a summary with the final fare and a Done button. Rating is not built; do not show a rating form as functional. Payment: Ch. 3 mentions Payments triggered on completion; payment is not in the built list, so no payment UI in this build. [افتراض]
- **Errors:** connection banner; unknown status handled as in section 3.

### screen-06 Trip history and details (passenger)

- **Endpoints:** `GET /api/v1/rides` (newest first, FR-72) and `GET /api/v1/rides/{id}` (FR-73).
- **Receives:** list of rides with status and fare; details with driver card.
- **Loading:** list skeleton; pull-to-refresh. Pagination support is [مصدر مطلوب].
- **Empty state:** "No trips yet".
- **Errors:** retry on failure; 404 on details returns to the list.
- **Polling:** none.

### screen-07 Driver home: availability and offer

- **Endpoints:** `POST /api/v1/driver/availability`, `POST /api/v1/driver/location`, `GET /api/v1/driver/offer`, `POST /api/v1/offers/{id}/accept`, `POST /api/v1/offers/{id}/reject`.
- **Toggle Available/Offline:** call availability with the new state (field name [مصدر مطلوب]). The toggle shows a spinner and reverts if the call fails.
- **While Available:** send location (see section 5) and poll `GET /driver/offer` every 3 s.
- **Offer card:** pickup, destination, fare as returned. Show a countdown from the offer expiry; the timer is T = 20 s as a placeholder, so use the expiry value from the response if present [مصدر مطلوب], never hardcode 20.
- **Accept:** on success open screen-08. **Reject:** remove the card and keep polling.
- **Errors:** `OFFER_EXPIRED` on accept or reject: remove the card, message "The offer is no longer available". Two drivers accepting at once: exactly one wins (NFR-13), so the loser also receives an error; the exact code for this is [مصدر مطلوب], treat any 409 on accept like `OFFER_EXPIRED`. [افتراض]
- **Location permission denied:** the driver cannot go Available; show an explanation.

### screen-08 Driver active trip

- **Endpoints:** `GET /api/v1/rides/{id}` every 3 s, `POST /rides/{id}/arrived`, `/start`, `/complete`, `POST /rides/{id}/cancel`, `POST /driver/location`.
- **Flow (one primary yellow button at a time):** On the way, then **Arrived**, then **Start trip**, then **Complete**.
- **Cancel:** allowed before the trip starts; the ride returns to Searching (FR-64). Not shown during In Progress.
- **Errors:** invalid transition (the server enforces the state machine; code [مصدر مطلوب]): refresh the ride and show the current state. Passenger cancelled while polling: show a notice and return to screen-07.
- **On complete:** show the trip summary (fare in ₪) and return to screen-07.
- **Closed pilot note:** no real money is handled by volunteers' trips in the closed trial (owner decision OQ-09/RD-08). Legal opinion remains required before any public operation.

---

## 7. Proposed folder structure (simple state management)

State management: the master prompt proposes Riverpod and GoRouter, but no other document confirms it (audit report, section 5). So this is a **proposal [افتراض]**, to be confirmed by the team. Riverpod is used in its simplest form (`StateNotifier`/`AsyncNotifier`, no code generation).

```
mishwar_app/
  lib/
    main.dart
    app.dart                    # MaterialApp.router, RTL, theme
    core/
      config.dart               # API base URL (env), poll interval = 3 s
      theme.dart                # #1E4D3A, #F5C518, #EDEFE9, IBM Plex Sans Arabic
      router.dart               # GoRouter + role redirect
      api_client.dart           # Dio, bearer token, error mapping
      api_error.dart            # parses {"error":{"code","message"}}
      poller.dart               # reusable 3 s non-overlapping timer
      secure_store.dart         # token storage
    features/
      auth/        (data/ state/ ui/)   # screen-01
      booking/     (data/ state/ ui/)   # screens 02, 03
      ride/        (data/ state/ ui/)   # screens 04, 05, 06
      driver/      (data/ state/ ui/)   # screens 07, 08
    shared/
      widgets/                  # primary button, error banner, skeletons
      models/                   # Ride, Quote, Offer, User
      l10n/                     # Arabic strings, error-code messages
  test/
  pubspec.yaml
```

Minimal `poller.dart` (skips a tick while a call is running):

```dart
import 'dart:async';

class Poller {
  Poller(this.interval, this.task);
  final Duration interval;
  final Future<void> Function() task;
  Timer? _timer;
  bool _busy = false;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) async {
      if (_busy) return;
      _busy = true;
      try { await task(); } finally { _busy = false; }
    });
  }

  void stop() { _timer?.cancel(); _timer = null; }
}
```

Error mapping sketch:

```dart
class ApiError implements Exception {
  ApiError(this.code, this.message, this.status);
  final String code, message;
  final int status;

  factory ApiError.fromJson(Map<String, dynamic> j, int status) {
    final e = (j['error'] ?? {}) as Map<String, dynamic>;
    return ApiError(e['code'] ?? 'UNKNOWN', e['message'] ?? '', status);
  }
}
```

These snippets were not executed in this task; run `flutter analyze` after adding them.

---

## 8. Build order

Aligned with the audit report phases (P2 identity, P3 booking, P4 matching and lifecycle, P5 real time) from *تقرير تدقيق المشروع.md*. GP2 sprint dates are not yet announced, so no dates are given.

| Step | Work | Needs | Done when |
|---|---|---|---|
| 1 | Project setup: theme, RTL, fonts, GoRouter, Dio client, error mapper, secure store | `/docs` OpenAPI | App opens, calls the API, shows a mapped error |
| 2 | screen-01 Log in and role routing | Login endpoint | Passenger and driver reach their own home |
| 3 | screen-02 and screen-03: points, quote, vehicle choice, create ride, `FARE_CHANGED` flow | Quote and rides endpoints | A ride is created with a locked fare |
| 4 | screen-04 with polling and cancel | Poller | Waiting screen reacts to status changes |
| 5 | screen-07 driver availability, location, offer polling, accept/reject, `OFFER_EXPIRED` | Driver endpoints | A driver receives and accepts an offer |
| 6 | screen-08 and screen-05: arrived, start, complete, driver cancel returning to Searching | Lifecycle endpoints | Full ride completes end to end between two devices |
| 7 | screen-06 history and details | List and detail endpoints | Past rides display |
| 8 | Hardening: offline banners, lifecycle pause/resume of timers, widget tests for the error cases | All | Test checklist below passes |
| 9 | Replace polling with WebSocket | Future backend work | Out of scope now |

Test checklist (manual, two devices or emulators): outside area point; no-route point; fare settings changed between quote and confirm (`FARE_CHANGED`); offer expiry; two drivers accepting; driver cancel returns ride to Searching; passenger cancel while searching; app background and resume during polling.

---

## 9. Open items and assumptions

| # | Item | Status |
|---|---|---|
| 1 | Exact JSON field names for quote, ride, offer, availability, location | [مصدر مطلوب]: copy from `/docs` (OpenAPI) before coding models |
| 2 | Exact status strings and the end-of-search status | [مصدر مطلوب] |
| 3 | Titles of screen-04 to screen-08 in the prototype image | [افتراض]: verify against the image files |
| 4 | Final login path prefix (`/auth/login` vs `/api/v1/...`) | [مصدر مطلوب] |
| 5 | Riverpod and GoRouter as the state and routing choice | [افتراض]: proposed in the master prompt only |
| 6 | Map provider (OSM via `flutter_map`) | Proposed; approved only after the 10-trip test in Ramallah and Al-Bireh |
| 7 | Values R = 3 km, T = 20 s, N = 5, W = 5 min, fare values | Placeholders; must be agreed before the pilot |
| 8 | Supervisor's title and full name on the cover | Open (owner). Name known: د. محمد حسين |
| 9 | Legal opinion before any public operation | Required; the pilot is closed with volunteer drivers and no real money |

## 10. يُستكمل لاحقاً (Remaining work)

- Replace polling with WebSocket screens and push notifications after the backend adds them (FR-62, FR-81).
- Ratings, trip sharing, photo upload (driver application), password reset, and payment screens once their endpoints exist.
- Admin dashboard (Flutter Web) specification, which is a separate task.
- Fill the field-level tables of section 9 item 1 from the live OpenAPI file; the system does not hold the response schemas in the library, so they cannot be listed here without inventing them.

## ملاحظات الجودة

تقييم خالد (مدير الجودة): المخرج صالح للاستخدام ومعتمد (الحد 6/10)، وفيه ملاحظات يجب إصلاحها قبل التسليم النهائي. لم أرَ الجزء الأوسط من الملف (screen-02 إلى screen-08 والقسم 7)، فالتقييم مبني على الأجزاء الظاهرة.

نقاط القوة:
1. الالتزام بقاعدة عدم اختراع المعلومات: وُسمت أسماء الحقول وسلاسل الحالات ومسار login بـ [مصدر مطلوب]، وعناوين screen-04 إلى 08 بـ [افتراض].
2. جدول الـ endpoints مع المصدر لكل صف، وفصل الـ endpoints غير المبنية (WebSocket، التقييمات، رفع الصور) بوضوح.
3. قواعد الـ polling جيدة: مؤقت واحد لكل شاشة، إلغاؤه في dispose، منع تداخل الطلبات، الإيقاف في الخلفية، وملاحظة أن NFR-03 لا يتحقق قبل WebSocket.
4. الاتساق مع قرارات المالك: الشيكل، التجربة المغلقة، مزود الخرائط المشروط باختبار 10 رحلات، وقيم الأجرة كأمثلة، وعدم ادعاء بيانات حواجز لحظية.
5. ترتيب بناء واضح مع معيار إنجاز لكل خطوة وقائمة اختبار يدوي.

ملاحظات يجب إصلاحها:
1. العنوان الرئيسي مكرر في أول الملف (# Mishwar: Flutter Screen Specification... مرتين). احذف أحدهما.
2. تناقض في الإحالة الداخلية: القسم 10 يقول «Fill the field-level tables of section 9 item 1»، والقسم 9 بند 1 جدول بنود مفتوحة وليس جداول حقول. صحّح الإحالة إلى «القسم 9 بند 1 (أسماء الحقول)» أو إلى جداول الحقول داخل كل شاشة.
3. التناقض بين الوصف والمحتوى: الجزء الظاهر من القسم 3 يذكر REQUESTED وSEARCHING وIn Progress بصيغ مختلطة، والقسم 5 يستخدم «completed or cancelled». وحّد التسمية بصيغة enum واحدة موسومة [مصدر مطلوب]، ولا تمزج صيغاً مثل «In Progress» مع SEARCHING.
4. رموز الأخطاء: ذُكرت INVALID_POINTS مع [مصدر مطلوب] لرمز HTTP فقط، بينما اسم الرمز نفسه يجب أن يكون محل تحقق أيضاً. إن لم يرد في ملف Build Step 2 فاوسمه [مصدر مطلوب] كاملاً، وتأكد أنه غير مخترع. وكذلك OFFER_EXPIRED: مصدره «Task brief» فقط، فاذكر أنه يُتحقق منه في /docs.
5. الافتراضات غير المنسوبة: «إرسال الموقع كل 3 ثوانٍ» و«3 إخفاقات متتالية قبل إظهار البانر» أرقام تصميمية، وُسم الأول بـ [افتراض] والثاني لم يُوسم. وسم الثاني.
6. تعارض في الاعتماد على Riverpod وGoRouter: البند 5 في القسم 9 يقول إنه مقترح من «master prompt only» وهو مصدر غير موجود في المكتبة. أ

---

أُنشئ في شركة «سما» (AI Company OS).

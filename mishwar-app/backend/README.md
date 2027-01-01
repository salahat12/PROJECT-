# Mishwar backend

Python + FastAPI backend for Mishwar (decision D-04), one process with modules (Chapter 3, Section 3.4.1).
Database: PostgreSQL with PostGIS. Migrations: Alembic.

## What is built (Build Step 1, sprints S0 and S1)

| Endpoint | Use case / FRs |
|---|---|
| `GET /api/v1/health` | System check |
| `POST /api/v1/auth/register/passenger` | UC-01; FR-01, FR-03, FR-04 |
| `POST /api/v1/auth/register/driver` | UC-02; FR-02 (application saved as pending) |
| `POST /api/v1/auth/login`, `POST /api/v1/auth/logout` | UC-03; FR-05, FR-06, FR-07 |
| `GET /api/v1/me`, `PATCH /api/v1/me`, `POST /api/v1/me/password` | UC-04; FR-16 to FR-19 |
| `GET /api/v1/admin/drivers` (pending), `POST .../{id}/approve`, `POST .../{id}/reject` | UC-15; FR-86, FR-87 |
| `POST /api/v1/admin/users/{id}/actions` | UC-17; FR-89, FR-90 |

Role and ownership are checked on the server for every request (FR-14). Errors use the format
`{"error": {"code": "...", "message": "..."}}` (Appendix 3-A).

## What is built (Build Step 2: rides core)

| Endpoint | Use case / FRs |
|---|---|
| `POST /api/v1/fares/quote` | UC-05 step 4; FR-32 to FR-35, FR-94 (OSRM road distance, fare per vehicle type, ILS) |
| `POST /api/v1/rides` | UC-05 steps 6 to 8; FR-36 to FR-40 (fare locked; 409 `FARE_CHANGED` until confirmed) |
| `GET /api/v1/rides`, `GET /api/v1/rides/{id}` | FR-72, FR-73 (history newest first; details with driver card FR-52) |
| `POST /api/v1/rides/{id}/cancel` | UC-08; FR-63, FR-64 (passenger cancel, driver cancel back to Searching, no-show after W min) |
| `POST /api/v1/driver/availability`, `POST /api/v1/driver/location` | UC-14, UC-10; FR-53, FR-66, FR-69 |
| `GET /api/v1/driver/offer`, `POST /api/v1/offers/{id}/accept`, `/reject` | UC-06, UC-07; FR-47 to FR-57 |
| `POST /api/v1/rides/{id}/arrived`, `/start`, `/complete` | UC-09; FR-58 to FR-62, FR-65 (state machine, Section 3.3.4) |
| `GET /api/v1/rides/{id}/location` | FR-67, FR-70 (shared only while the ride is active) |
| `GET /api/v1/rides/{id}/route` | FR-68 (road route to the pickup, then to the destination, with the time) |
| `POST /api/v1/rides/{id}/payment/confirm`, `/payment/flag` | UC-11; FR-43 to FR-45 (cash, commission stored) |
| `GET /api/v1/driver/today` | FR-74 |
| `GET /api/v1/admin/rides`, `GET/POST /api/v1/admin/fare-settings` | FR-88, FR-41 (versioned settings) |

**Matching (FR-47 to FR-51).** Drivers who are approved, active, online, free, with the right vehicle
type and within R km are ordered by last offer time (not offered today first), then by distance.
One offer at a time; a background worker expires offers after T seconds and offers the next driver;
after N offers the ride ends as No Driver Found. Every offer is stored for the fairness evaluation.

**Database rules.** One active ride per passenger and per driver, and one open offer per ride, are
enforced by partial unique indexes, so even two requests at the same moment cannot break them.

**Pilot prices (migration 0004).** Base ₪5.00, ₪2.50 per km, rounding ₪0.10, commission 0, approved by the team
leader on 25 Dec 2026 for the closed pilot only. They are estimates without a market source: collect real taxi
fares in Ramallah before any public use. 3 km costs ₪12.50, and ₪14.80 for Comfort Car 4.

**Placeholder values (must be agreed before the pilot).** R = 3 km, T = 20 s, N = 5, W = 5 min, the 24 h rating
window and the service-area box. They are environment settings in `app/core/config.py`.

**Routing.** `OSRM_URL` points to an OSRM server (decision: OSM + OSRM). The public demo server is
for development only. The team's own OSRM and address search start with one command: see `../maps/README.md`.

Automated tests use recorded OSRM answers; one live quote against the public demo server was also checked (25 Dec 2026).

## What is built (Build Step 3: real-time events, notifications, ratings)

| Endpoint | Use case / FRs |
|---|---|
| `WS /api/v1/ws` | FR-62; events of Appendix 3-A |
| `GET /api/v1/notifications`, `PATCH .../{id}`, `POST .../read-all` | FR-81 to FR-83 (Arabic texts) |
| `POST /api/v1/me/device-tokens`, `POST .../remove` | FR-81 (stores the phone's FCM token) |
| `POST /api/v1/rides/{id}/ratings`, `GET /api/v1/me/ratings` | UC-12; FR-76 to FR-79 |

**WebSocket.** The first message is `{"type": "auth", "token": "..."}`; the server answers `ready`, then sends
`{"channel", "event", "data"}`: `offer.new`, `offer.withdrawn`, `ride.status`, `driver.location`,
`payment.status`, `notification.new`. A driver may send `{"type": "driver.location", "lat", "lng", "recordedAt"}`.
Difference from Appendix 3-A: apps do not subscribe to channels. The server chooses the recipients of each
event, so a driver who left a ride cannot keep following it (FR-70). The token is checked again every 30 s.
After a reconnect the app must read the ride again, because missed events are not repeated.

**Run one API process only.** Events are kept in memory; several processes need a broker such as Redis.

**Other rules.** A driver has at most one open offer at a time. Fare, commission and payment amount are
locked by database triggers after completion (FR-39, FR-105).

**Not built yet:** sending push notifications to a closed app (needs the team's Firebase project and key),
vehicle factors inside the versioned fare settings (part of FR-41), hiding comments (FR-80), trip sharing,
and the Dijkstra/A* experiment (FR-96 to FR-98).

## Admin dashboard endpoints

`GET /api/v1/admin/overview`, `/rides` (active, status, day, user, unpaid), `/rides/{id}/offers`, `/drivers?status=`,
`/users?q=`, `/users/{id}`, `/fare-settings/history` and `/audit` (FR-86, FR-88 to FR-91). The dashboard itself is
in `../app` (`lib/main_admin.dart`). An account on an active ride cannot be suspended or blocked until the ride ends;
the "apply after the ride" option of UC-17 1a is not built.

## Driver photos (FR-02, UC-02, UC-15)

`PUT /api/v1/me/driver/photos/{personal|license}` takes the image itself as the body (JPEG, PNG or
WebP, up to 8 MB). A driver may replace a photo until an admin decides. An application cannot be approved while a
required photo is missing (`PHOTOS_MISSING`).

- **Who can see them:** administrators, through `GET /api/v1/admin/drivers/{id}/photos/{kind}`. The passenger sees
  the personal photo only, during the active ride (FR-52, FR-20): `GET /api/v1/rides/{id}/driver/photo`. There are
  no public links, and responses are not cached.
- **Phone number:** the driver's number is in the ride's `driver.phone` from acceptance until the ride ends
  (FR-116), so the passenger can call through the phone's dialler.
- **Storage:** table `driver_photos` in the database, so database backups contain them too: protect the backups.
  Each image is decoded and saved again, which removes GPS and other hidden data. They are not encrypted separately.
- **Differences from the report:** Appendix 3-A sends the photos inside the registration request; here they follow
  it one by one, so a failed upload does not lose the application. The ID card is not photographed; only its
  number is kept, as in FR-02 (`DRIVER_PHOTOS` lists the photos asked for). The table is not in the ERD, and `drivers.license_photo_url` was removed.
- **How long they are kept:** photos of a rejected application are deleted 30 days after the decision
  (`REJECTED_PHOTO_DAYS`; the driver's screen states 30 days, so change both). Photos of approved drivers stay.

## Run locally with Docker

```
docker compose up --build          # from the repository root
```

API documentation opens at http://localhost:8000/docs.

## Run without Docker for the API

```
docker compose up -d db            # database only
cd backend
python -m venv .venv && source .venv/bin/activate
pip install -e ".[dev]"
cp .env.example .env
alembic upgrade head
uvicorn app.main:app --reload
```

Create the first administrator (admins cannot sign up publicly, FR-15):

```
python -m scripts.create_admin "Full Name" 0591234567
```

## Tests

Tests use a real PostgreSQL + PostGIS database named `mishwar_test` (created automatically):

```
docker compose up -d db
cd backend && pytest -q
ruff check .
```

## Decisions and assumptions in this code

- **Phone numbers:** Palestinian mobiles (059, 056). A local number starting with 0 is stored as +970 [ASSUMPTION].
- **National ID:** 9 digits [ASSUMPTION].
- **Password rule:** at least 8 characters with letters and digits (FR-04, PLACEHOLDER).
- **Sessions:** each log-in has a row in `sessions` (an addition to the ERD). Logout deletes it (FR-07), and it ends after
  30 days without use (NFR-07, `SESSION_IDLE_DAYS`). Migration 0006 ends the sessions that were open before it.
- **Log-in lock (UC-03 3a):** 5 wrong passwords within 15 minutes lock log-in for that phone number for 15 minutes, with
  error 429 `LOGIN_LOCKED`. Unregistered numbers lock in the same way, so the lock does not show who has an account.
  Sessions that are already open go on working. Anyone who knows a number can lock it: for the pilot, also limit requests
  per address at the HTTPS proxy.
- **Ride positions (NFR-11):** deleted after 90 days (`LOCATION_HISTORY_DAYS`) by an hourly job. The ride, its fare and its
  history stay. There is no way yet to keep the route of a ride that is still being investigated after 90 days.
- **Suspensions:** an expired suspension is lifted automatically at the next login.
- **Vehicle types:** Car 4 (factor 1.0) and Comfort Car 4 (factor 1.3) are seeded by the first migration (FR-99).

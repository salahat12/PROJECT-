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
| `POST /api/v1/rides/{id}/payment/confirm`, `/payment/flag` | UC-11; FR-43 to FR-45 (cash, commission stored) |
| `GET /api/v1/driver/today` | FR-74 |
| `GET /api/v1/admin/rides`, `GET/POST /api/v1/admin/fare-settings` | FR-88, FR-41 (versioned settings) |

**Matching (FR-47 to FR-51).** Drivers who are approved, active, online, free, with the right vehicle
type and within R km are ordered by last offer time (not offered today first), then by distance.
One offer at a time; a background worker expires offers after T seconds and offers the next driver;
after N offers the ride ends as No Driver Found. Every offer is stored for the fairness evaluation.

**Database rules.** One active ride per passenger and per driver, and one open offer per ride, are
enforced by partial unique indexes, so even two requests at the same moment cannot break them.

**Placeholder values (must be agreed before the pilot).** R = 3 km, T = 20 s, N = 5, W = 5 min,
the service-area box for Ramallah and Al-Bireh, and the first fare-settings version (the sample values of
Appendix 3-B: base 1.00, 0.30 per km, step 0.10, commission 10 %). An admin replaces the prices with
`POST /api/v1/admin/fare-settings`. All other values are environment settings in `app/core/config.py`.

**Routing.** `OSRM_URL` points to an OSRM server (decision: OSM + OSRM). The public demo server is
for development only; the pilot needs the team's own OSRM with the Palestine extract.

**Not built yet:** WebSocket events and push notifications (FR-62, FR-81; the apps poll for now),
ratings, trip sharing, photo upload, and the Dijkstra/A* experiment (FR-96 to FR-98).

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
- **Token lifetime:** 7 days (PLACEHOLDER until the team decides).
- **Logout:** a `revoked_tokens` table was added to the ERD so that a token stops working after logout (FR-07).
- **Suspensions:** an expired suspension is lifted automatically at the next login.
- **Vehicle types:** Car 4 (factor 1.0) and Comfort Car 4 (factor 1.3) are seeded by the first migration (FR-99).

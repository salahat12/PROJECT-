# Mishwar app (Flutter)

One app for passengers and drivers; the role on the account decides what opens (D-01). Arabic, right to
left, with the colours and fonts of the approved prototype (`docs/report/prototype`).

| Prototype screen | File |
|---|---|
| 1 Log in, plus passenger and driver registration | `lib/screens/account.dart` |
| 2 Pickup and destination, 3 Fare quote | `lib/screens/passenger_home.dart` |
| 4 Searching, 5 Driver on the way, 6 Trip completed | `lib/screens/passenger_ride.dart` |
| 7 Rating, ride history, notifications, reviews | `lib/screens/account.dart` |
| 8 Ride request, and the driver's trip and cash screens | `lib/screens/driver_home.dart` |

`lib/api.dart` talks to the backend and holds the Arabic text for each error code. `lib/session.dart` keeps the
login and the live connection; when the connection drops, the app asks the server every 3 seconds.

## Run

1. Start the backend from the repository folder `mishwar-app`: `docker compose up --build`
2. Create an admin: `docker compose exec api python -m scripts.create_admin "Name" 0599999999`
3. In this folder:

```
flutter pub get
flutter run                                                            # Android emulator
flutter run --dart-define=API_URL=http://COMPUTER-IP:8000/api/v1       # a real phone on the same Wi-Fi
flutter run -d chrome --web-port 5000 --dart-define=API_URL=http://localhost:8000/api/v1
```

Driver applications are approved from http://localhost:8000/docs (`POST /admin/drivers/{id}/approve`) until the
admin dashboard is built.

## Tests

`flutter test` (10 tests). On 25 Dec 2026 a full ride was also run in two browser windows (passenger and
driver) against the real backend and OSRM: registration, live approval, address search, quote, request, offer, tracking,
cash, ratings, history, no driver found, and cancellation during an offer. **The app has not been run on an
Android or iOS phone yet.**

## Before the pilot

- `TILE_URL`, `NOMINATIM_URL` and the backend's `OSRM_URL` point to public servers that allow light development use
  only. The pilot needs the team's own servers or an agreement with a provider.
- The driver must keep the app open: location in the background and push notifications (Firebase) are not built.
- Release builds need HTTPS and a signing key.
- "Call driver" (Figure 4.5) is left out: the backend does not share phone numbers, and the report marks it
  [TO BE CONFIRMED]. Photo upload is also not built.

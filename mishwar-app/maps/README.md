# Maps on our own server

Two services replace the public test servers, which allow light development use only:

- **OSRM** gives the road distance, time and route. Fares depend on it (FR-94).
- **Nominatim** finds places by name, and names the place under the pin (FR-31).

The map background is separate: the app loads it from OpenFreeMap (see the app's README).

## Start

From the folder that holds `docker-compose.yml`:

```
docker compose -f docker-compose.yml -f docker-compose.maps.yml up --build
```

The first start downloads the map of the whole country (about 155 MB), cuts out Ramallah, Al-Bireh and their
surroundings (13 MB), and prepares both services. Later starts take seconds. The backend uses OSRM by itself. Tell the
app where the search server is when you build it:

```
flutter run --dart-define=API_URL=http://192.168.1.10:8000/api/v1 --dart-define=NOMINATIM_URL=http://192.168.1.10:8080
```

Check that both answer:

```
curl "http://localhost:5001/route/v1/driving/35.2034,31.9038;35.2163,31.9100?overview=false"
curl "http://localhost:8080/search?q=ramallah&format=jsonv2"
```

## What it needs

Measured on 1 Jan 2027 on a computer with 2 cores and 8 GB of memory:

| | |
|---|---|
| Preparing OSRM | about 15 seconds |
| Preparing Nominatim | about 3 minutes |
| Memory after the start, without load | OSRM 26 MB, Nominatim 200 MB |
| Disk | about 0.9 GB of data, and 2 GB of Docker images |

The map download is not in these times. A smaller computer was not tried.

## Update the map

OpenStreetMap changes every day; the copy here does not. To take a new one (search and prices stop for some minutes):

```
docker compose -f docker-compose.yml -f docker-compose.maps.yml rm -sf map-data osrm-prepare osrm nominatim
docker volume ls                 # find the two names that end in map-data and nominatim-data
docker volume rm <map-data> <nominatim-data>
```

Then start again. **Do not delete the volume that ends in `db-data`: it holds the accounts and rides.** Do the same if the
first preparation was interrupted.

## Settings

| Setting | Meaning |
|---|---|
| `MAP_URL` | The extract to download. A Geofabrik address works too |
| `MAP_AREA` | west,south,east,north. Keep it wider than the service area in `backend/app/core/config.py` |
| `NOMINATIM_PASSWORD` | Password of the search database, which is reachable only inside Docker. Set your own on a server |

## Before the pilot

- Put Nominatim behind HTTPS, as with the API (NFR-06). A released app should not call it over plain HTTP.
- Limit the number of requests per phone there: the search server itself has no limit.
- Drive some of the suggested routes. Closed roads and checkpoints change faster than the map.

Map data © OpenStreetMap contributors, ODbL.

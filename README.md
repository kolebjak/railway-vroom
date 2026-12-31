# VROOM + Valhalla on Railway

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/vroom-valhalla)

Self-hosted vehicle route optimisation: [VROOM](https://github.com/VROOM-Project/vroom)
solves the problem, [Valhalla](https://github.com/kolebjak/railway-valhalla) supplies
real road travel times over any OpenStreetMap region. Post vehicles and stops, get
back who goes where, in what order and when. No per-request fees or API key.

## Why self-host it

- **The meter stops running.** Planning 100 stops takes a matrix of 10,000 travel times. Do that 100 times a month and Mapbox's Matrix API lists at about $1,600 ([December 2026 prices](https://www.mapbox.com/pricing)). Here you pay only for the CPU, memory and storage your services use, however many routes you plan.
- **Your data stays yours.** Stop locations, schedules and fleet details are processed inside your own Railway project, over a private network. No third-party routing API ever sees them.
- **Your rules, not a vendor's.** Pick any region, plan for trucks, cars, bikes or walkers, and set your own limits. You get 500 jobs per request out of the box, while Mapbox's Matrix API stops at [25 points](https://docs.mapbox.com/api/navigation/matrix/).
- **No lock-in.** Both engines are open source, so you can move them wherever you like.

## When to use it

- **Delivery and field-service routing** with capacities, time windows, skills,
  breaks, priorities, and pickup-and-delivery pairs.
- **Ordering the stops of a single trip** (travelling salesman).
- **An existing time matrix**: send it in `matrices` and VROOM solves without
  calling Valhalla.

Not included: geocoding, live traffic, a map UI and authentication.

## At a glance

| | |
| --- | --- |
| Deploy | [railway.com/deploy/vroom-valhalla](https://railway.com/deploy/vroom-valhalla) |
| Image | `ghcr.io/kolebjak/railway-vroom:latest` (`linux/amd64`, `linux/arm64`) |
| Engine | VROOM 1.15.0, upstream [HTTP API](https://github.com/VROOM-Project/vroom/blob/v1.15.0/docs/API.md) unchanged |
| Endpoints | `POST /` to solve, `GET /health` |
| Services | `vroom` (stateless) and `valhalla` (volume at `/custom_files`) |
| Default region | Monaco. Set `tile_urls` on the `valhalla` service |
| License | MIT |

## Using it

```bash
curl "$VROOM_URL/" -H 'Content-Type: application/json' -d '{
  "vehicles": [
    {"id": 1, "profile": "auto", "start": [7.4189, 43.7325], "end": [7.4189, 43.7325]}
  ],
  "jobs": [
    {"id": 1, "location": [7.4246, 43.7384], "service": 300},
    {"id": 2, "location": [7.4210, 43.7360], "service": 300}
  ],
  "options": {"g": true}
}'
```

Two things catch people out:

- **Set `"profile": "auto"` on every vehicle.** VROOM defaults to `car`, which is an
  OSRM name that Valhalla does not have. Available: `auto`, `truck`, `bus`, `taxi`,
  `hov`, `motorcycle`, `motor_scooter`, `bicycle`, `pedestrian`.
- **Coordinates are `[longitude, latitude]`**, the reverse of most map UIs.

From another service in the project: `http://${{vroom.RAILWAY_PRIVATE_DOMAIN}}:3000`.

VROOM has no authentication, and one request can keep several CPU cores busy. Prefer
the private network, and put your own API in front of it if the internet needs access.

## First boot

Valhalla builds tiles before it answers: about a minute for Monaco, tens of minutes
for a country. Until then VROOM is up and healthy, but solves fail with
`Failed to connect to valhalla.railway.internal:8002`. Watch the `valhalla` deploy log.

## Configuration

| Variable | Default | What it does |
| --- | --- | --- |
| `VALHALLA_HOST` | `valhalla.railway.internal` | Valhalla's hostname, without `http://`. |
| `VALHALLA_PORT` | `8002` | Valhalla's port. |
| `PORT` | `3000` | Listens here *and* on 3000. |
| `VROOM_MAX_LOCATIONS` | `500` | Max jobs per request; a shipment counts as 2. |
| `VROOM_MAX_VEHICLES` | `200` | Max vehicles per request. |
| `VROOM_THREADS` | `4` | Solver threads per request. |
| `VROOM_EXPLORE` | `5` | Search effort, 0 (fast) to 5 (thorough). |
| `VROOM_GEOMETRY` | `false` | Return route geometry by default. |
| `VROOM_BODY_LIMIT` | `10mb` | Max request size. Upstream's 1mb is tight for custom matrices. |
| `VROOM_TIMEOUT_MS` | `300000` | HTTP timeout. |

A request can override threads, exploration, geometry and a solve time limit through
`options` (`t`, `x`, `g`, `l`).

### Going past 500 stops

Valhalla has its own cap, and it counts vehicle start and end points as well as jobs.
Raise both services together: for 1,000 jobs from one depot, set
`VROOM_MAX_LOCATIONS=1000` here, and `VALHALLA_MAX_LOCATIONS=1001` with
`VALHALLA_MAX_MATRIX_PAIRS=1002001` on `valhalla`. Watch its memory.

### Large regions

Valhalla also limits how far apart two points in one matrix may be, in a straight
line: 400 km for `auto` and `truck`. The Valhalla template does not change that yet,
so split wider problems by area.

## Local development

```bash
docker compose up --build --detach
./test.sh http://localhost:3000
```

Runs this image against the published Valhalla image over Monaco. Use
`VROOM_HOST_PORT` if 3000 is taken.

## License

MIT. VROOM and vroom-express are BSD-2-Clause.

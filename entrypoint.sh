#!/usr/bin/env bash
# Railway entrypoint for the VROOM image.
#
# vroom-express reads its settings from config.yml and only takes the router and
# log directory from the environment. Upstream expects you to mount an edited
# file, which Railway cannot do without a volume, so the file is generated here
# from variables on every boot.
set -o errexit -o pipefail -o nounset

require_uint() {
  if ! [[ "${2}" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: ${1} must be a positive integer, got '${2}'." >&2
    exit 1
  fi
}

require_match() {
  if ! [[ "${2}" =~ ${3} ]]; then
    echo "ERROR: ${1} must be ${4}, got '${2}'." >&2
    exit 1
  fi
}

EXPOSED_PORT=3000
LISTEN_PORT="${PORT:-${EXPOSED_PORT}}"

# `:-` rather than `-` throughout: a Railway reference to a service that does not
# exist resolves to an empty string, not to an unset variable.
VALHALLA_HOST="${VALHALLA_HOST:-valhalla.railway.internal}"
VALHALLA_PORT="${VALHALLA_PORT:-8002}"
MAX_LOCATIONS="${VROOM_MAX_LOCATIONS:-500}"
MAX_VEHICLES="${VROOM_MAX_VEHICLES:-200}"
THREADS="${VROOM_THREADS:-4}"
EXPLORE="${VROOM_EXPLORE:-5}"
GEOMETRY="${VROOM_GEOMETRY:-false}"
BODY_LIMIT="${VROOM_BODY_LIMIT:-10mb}"
TIMEOUT_MS="${VROOM_TIMEOUT_MS:-300000}"

require_uint PORT "${LISTEN_PORT}"
require_uint VALHALLA_PORT "${VALHALLA_PORT}"
require_uint VROOM_MAX_LOCATIONS "${MAX_LOCATIONS}"
require_uint VROOM_MAX_VEHICLES "${MAX_VEHICLES}"
require_uint VROOM_THREADS "${THREADS}"
require_uint VROOM_TIMEOUT_MS "${TIMEOUT_MS}"
require_match VROOM_EXPLORE "${EXPLORE}" '^[0-5]$' "0 to 5"
require_match VROOM_GEOMETRY "${GEOMETRY}" '^(true|false)$' "true or false"
require_match VROOM_BODY_LIMIT "${BODY_LIMIT}" '^[0-9]+(kb|mb)$' "a size such as 10mb"
# vroom-express passes the host to a shell, so this check is load-bearing.
require_match VALHALLA_HOST "${VALHALLA_HOST}" '^[A-Za-z0-9._-]+$' \
  "a bare hostname (no http://, port or path)"

# Requests are spooled to this directory as well as logged there, so keep it on
# the container's disk. Nothing in it is worth a volume.
export VROOM_LOG=/tmp/vroom
export VROOM_ROUTER=valhalla
mkdir -p "${VROOM_LOG}"
touch "${VROOM_LOG}/access.log"

{
  cat <<YAML
cliArgs:
  geometry: ${GEOMETRY}
  planmode: false
  threads: ${THREADS}
  explore: ${EXPLORE}
  limit: '${BODY_LIMIT}'
  logdir: '..'
  logsize: '10M'
  maxlocations: ${MAX_LOCATIONS}
  maxvehicles: ${MAX_VEHICLES}
  override: ['c', 'g', 'l', 't', 'x']
  path: ''
  port: ${EXPOSED_PORT}
  router: 'valhalla'
  timeout: ${TIMEOUT_MS}
  baseurl: '/'
routingServers:
  valhalla:
YAML
  # A vehicle's "profile" is sent to Valhalla as the costing name.
  for profile in auto bicycle pedestrian motorcycle motor_scooter taxi hov truck bus; do
    printf "    %s:\n      host: '%s'\n      port: '%s'\n" \
      "${profile}" "${VALHALLA_HOST}" "${VALHALLA_PORT}"
  done
} > /vroom-express/config.yml

echo "INFO: routing through Valhalla at ${VALHALLA_HOST}:${VALHALLA_PORT}."
echo "INFO: max_locations=${MAX_LOCATIONS}, max_vehicles=${MAX_VEHICLES}, threads=${THREADS}, explore=${EXPLORE}."

# Informational only. Valhalla's first boot builds tiles for minutes to hours, and
# VROOM is healthy meanwhile (it still solves requests that carry a matrix).
(
  if curl -fsS --max-time 10 "http://${VALHALLA_HOST}:${VALHALLA_PORT}/status" >/dev/null 2>&1; then
    echo "INFO: Valhalla answered."
  else
    echo "WARNING: Valhalla is not answering yet. If it is still building tiles, wait for it;"
    echo "         otherwise check VALHALLA_HOST and VALHALLA_PORT."
  fi
) &

# Surface requests in the deploy log instead of a file nobody will open.
tail -n 0 -F "${VROOM_LOG}/access.log" 2>/dev/null &
tail_pid=$!

cd /vroom-express
node src/index.js &
pids=("$!")

# Railway injects PORT (8080 today) but may point a public domain at the port the
# Dockerfile exposes. When the two disagree the edge returns 502 against a healthy
# container, so answer on both.
if [[ "${LISTEN_PORT}" != "${EXPOSED_PORT}" ]]; then
  node /railway_forward.js "${LISTEN_PORT}" "${EXPOSED_PORT}" &
  pids+=("$!")
fi

shutdown() {
  trap - TERM INT
  kill "${pids[@]}" "${tail_pid}" 2>/dev/null || true
}
trap shutdown TERM INT

# Either process dying is fatal; let Railway restart the container.
status=0
wait -n "${pids[@]}" || status=$?
shutdown
exit "${status}"

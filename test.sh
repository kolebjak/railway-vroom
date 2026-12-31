#!/usr/bin/env bash
# Verifies a running VROOM + Valhalla pair over the default Monaco tiles.
set -o errexit -o pipefail -o nounset

HOST="${1:-http://localhost:3000}"
fail() { echo "FAIL: $*" >&2; exit 1; }

# problem <jobs> <geometry>: one depot, N jobs on a line through Monaco.
problem() {
  python3 - "$1" "$2" <<'PY'
import json, sys
n, geometry = int(sys.argv[1]), sys.argv[2] == "true"
depot = [7.4189, 43.7325]
step = 0.019 / n
print(json.dumps({
    "vehicles": [{"id": i, "profile": "auto", "start": depot, "end": depot,
                  "capacity": [n]} for i in (1, 2)],
    "jobs": [{"id": i + 1, "location": [round(7.4150 + i * step, 6), round(43.7300 + i * step, 6)],
              "delivery": [1]} for i in range(n)],
    "options": {"g": geometry},
}))
PY
}

solve() { curl -sS "${HOST}/" -H 'Content-Type: application/json' -d @-; }

check() {
  python3 -c '
import json, sys
jobs, geometry = int(sys.argv[1]), sys.argv[2] == "true"
r = json.load(sys.stdin)
assert r["code"] == 0, r
assert not r["unassigned"], r["unassigned"]
served = sum(s["type"] == "job" for route in r["routes"] for s in route["steps"])
assert served == jobs, f"{served} of {jobs} jobs served"
assert r["summary"]["duration"] > 0, "zero travel time: not a road matrix"
if geometry:
    assert all(route["geometry"] for route in r["routes"]), "no geometry"
' "$1" "$2"
}

echo "1/4 health"
for _ in $(seq 1 30); do
  curl -fsS "${HOST}/health" >/dev/null 2>&1 && break
  sleep 1
done
curl -fsS "${HOST}/health" || fail "/health"

echo "2/4 solve through Valhalla (waits up to 15 minutes for tiles)"
reply=""
for _ in $(seq 1 180); do
  reply="$(problem 5 false | solve)" || true
  grep -q 'Failed to connect' <<<"${reply}" || break
  sleep 5
done
check 5 false <<<"${reply}" || fail "small solve: ${reply:0:400}"

echo "3/4 solve with route geometry"
reply="$(problem 5 true | solve)"
check 5 true <<<"${reply}" || fail "geometry: ${reply:0:400}"

echo "4/4 100 jobs (stock Valhalla stops at 50 locations)"
reply="$(problem 100 false | solve)"
check 100 false <<<"${reply}" || fail "large solve: ${reply:0:400}"

echo "PASS"

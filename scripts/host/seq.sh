#!/bin/sh
# Run a whole action sequence on the phone in ONE request: seq.sh '<json steps>'
# Example: seq.sh '[{"type":"tap","x":100,"y":200},{"type":"wait","ms":800},{"type":"text","msg":"hello"}]'
# Prefer this over repeated agent.sh input calls: steps execute locally on
# the phone, so a multi-step task costs one network round-trip, not N.
#
# Overlay capsule wiring (docs/OVERLAY.md): every /seq run is bracketed by
# /task/start and /task/finish so the capsule lights up for the whole task
# and closes when it ends. Lifecycle calls are best-effort: if the agent
# state endpoints are unreachable the sequence still runs. Optional env:
#   TASK_TITLE   human-readable task name shown on the capsule
#   TARGET_APP   target app display name     TARGET_PKG  target package
#   TASK_STEPS   total step count shown as n/N (defaults to the steps length)
set -eu
cd "$(dirname "$0")/../.." && [ -f .env ] && . ./.env
P="${AGENT_PORT:-18080}"
"$(dirname "$0")/adb.sh" forward "tcp:$P" "tcp:$P" >/dev/null
[ $# -ge 1 ] || { echo "usage: seq.sh '<json steps array>'"; exit 2; }
AUTH="Authorization: Bearer ${AGENT_TOKEN:-}"
BASE="http://127.0.0.1:$P"
post() { curl -fs -m 5 -H "$AUTH" -H 'Content-Type: application/json' -d "$2" "$BASE$1" >/dev/null 2>&1 || true; }
N=$(printf '%s' "$1" | grep -o '"type"' | wc -l | tr -d ' ')
post /task/start "{\"task_title\":\"${TASK_TITLE:-手机任务}\",\"target_app\":\"${TARGET_APP:-}\",\"target_pkg\":\"${TARGET_PKG:-}\",\"total_steps\":${TASK_STEPS:-$N}}"
# Keep the heartbeat fresh while the sequence runs (agent flips to ERROR
# after 15s without one: out of contact = stop hands).
( while :; do sleep 5; post /task/heartbeat '{}'; done ) &
HB=$!
trap 'kill $HB 2>/dev/null || true' EXIT INT TERM
RC=0
curl -fs -H "$AUTH" -H 'Content-Type: application/json' \
  -d "{\"steps\":$1}" "$BASE/seq" || RC=$?
post /task/finish '{}'
exit $RC

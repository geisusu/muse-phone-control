#!/bin/sh
# Health check: tunnel, adb device, agent /ping. Read-only.
set -eu
cd "$(dirname "$0")/.." && [ -f .env ] && . ./.env
: "${ADB_ADDR:=127.0.0.1:2222}" "${AGENT_PORT:=18080}"
adb devices | grep -w "$ADB_ADDR" >/dev/null || adb connect "$ADB_ADDR"
adb -s "$ADB_ADDR" get-state
adb -s "$ADB_ADDR" forward "tcp:$AGENT_PORT" "tcp:$AGENT_PORT" >/dev/null
curl -fs -H "Authorization: Bearer ${AGENT_TOKEN:-}" "http://127.0.0.1:$AGENT_PORT/ping" && echo " agent ok"

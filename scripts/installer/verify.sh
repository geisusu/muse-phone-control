#!/bin/sh
# Phase 5: self-check after install. This is the "can we start?" gate.
set -u
. "$(dirname "$0")/../lib/common.sh"
load_env
cd "$(dirname "$0")/../.."
fail=0
log_step "Verify"
adb connect "$ADB_ADDR" >/dev/null 2>&1 || true
if adb -s "$ADB_ADDR" get-state >/dev/null 2>&1; then log_ok "tunnel up, device visible at $ADB_ADDR"; else log_miss "device not visible - tunnel down"; fail=1; fi
if [ "$fail" = 0 ]; then
  adb -s "$ADB_ADDR" forward "tcp:$AGENT_PORT" "tcp:$AGENT_PORT" >/dev/null 2>&1 || true
  if curl -fs -H "Authorization: Bearer ${AGENT_TOKEN:-}" "http://127.0.0.1:$AGENT_PORT/ping" >/dev/null 2>&1; then log_ok "agent /ping ok"; else log_miss "agent not answering (token? runner?)"; fail=1; fi
fi
if [ "$fail" = 0 ]; then echo; echo "RESULT: READY - Muse can operate this phone now."; else echo; echo "RESULT: NOT READY - see docs/troubleshooting.md"; exit 1; fi

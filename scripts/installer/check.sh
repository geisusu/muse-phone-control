#!/bin/sh
# Phase 1: environment check. Read-only, never fails hard; prints a report
# and exits 1 only when a HARD prerequisite is missing.
set -u
cd "$(dirname "$0")/../.."
. scripts/lib/common.sh
load_env
hard_missing=0
log_step "Host tools"
for c in ssh scp curl python3 adb; do
  if command -v "$c" >/dev/null 2>&1; then log_ok "$c"; else log_miss "$c"; [ "$c" = adb ] && hard_missing=1; log_hint "install $c first (adb: Android platform-tools)"; fi
done
log_step "Config"
if [ -f .env ]; then log_ok ".env exists"; else log_miss ".env"; log_hint "run: scripts/install.sh config"; hard_missing=1; fi
if [ -n "${SERVER_HOST:-}" ] && [ "$SERVER_HOST" != "YOUR_SERVER_IP_OR_DOMAIN" ]; then log_ok "SERVER_HOST set"; else log_miss "SERVER_HOST not set in .env"; hard_missing=1; fi
log_step "Tunnel key"
if [ -f "$MPC_HOME/tunnel_key" ]; then log_ok "$MPC_HOME/tunnel_key"; else log_miss "tunnel key"; log_hint "created automatically by: scripts/install.sh config"; fi
log_step "Server reachability"
if [ -n "${SERVER_HOST:-}" ] && [ "$SERVER_HOST" != "YOUR_SERVER_IP_OR_DOMAIN" ]; then
  if ssh -o BatchMode=yes -o ConnectTimeout=8 "${SERVER_USER:-root}@$SERVER_HOST" true 2>/dev/null; then log_ok "ssh to server"; else log_miss "ssh to server (key auth)"; log_hint "check SERVER_USER and your ssh key on the server"; fi
fi
log_step "Phone prerequisites (manual confirm, cannot be probed before tunnel exists)"
log_hint "Rooted + KernelSU installed? DSH Go (proot Ubuntu) installed? Answer during 'install.sh all'."
if [ "$hard_missing" = 1 ]; then echo; echo "RESULT: hard prerequisites missing - fix the [MISSING] items above."; exit 1; fi
echo; echo "RESULT: host side ready."

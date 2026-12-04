#!/bin/sh
# muse-phone-control one-click installer.
#   scripts/install.sh            guided full flow (check -> config -> server -> phone -> verify)
#   scripts/install.sh check|config|server|phone|verify   run one phase
# Guided flow stops at every phase that changes a system and asks first.
# Set MPC_YES=1 to auto-confirm (only on machines you control).
set -eu
cd "$(dirname "$0")/.."
phase="${1:-all}"
run() { sh "scripts/installer/$1.sh" ${2:-}; }
case "$phase" in
  check|config|server|verify) run "$phase" ;;
  phone) run phone "${2:-}" ;;
  all)
    run check || true
    run config
    run server
    echo "Connect the phone by USB (or same-LAN adb), enable USB debugging, then press Enter."; read -r _
    run phone "${2:-}"
    echo "Waiting 60s for reboot + tunnel..."; sleep 60
    run verify
    ;;
  *) echo "usage: install.sh [all|check|config|server|phone|verify]"; exit 2 ;;
esac

# Shared helpers for installer scripts. Sourced, not executed.
log_ok()   { printf '[OK]      %s\n' "$*"; }
log_miss() { printf '[MISSING] %s\n' "$*"; }
log_step() { printf '\n== %s ==\n' "$*"; }
log_hint() { printf '          -> %s\n' "$*"; }
MPC_HOME="${MPC_HOME:-$HOME/.muse-phone-control}"
load_env() {
  if [ -f .env ]; then set -a; . ./.env; set +a; fi
  : "${TUNNEL_PORT:=2222}" "${ADB_ADDR:=127.0.0.1:2222}" "${AGENT_PORT:=18080}" "${TUNNEL_USER:=phonetunnel}"
}
confirm() { # confirm "question" -> returns 0 on yes (auto-yes when MPC_YES=1)
  [ "${MPC_YES:-0}" = "1" ] && return 0
  printf '%s [y/N] ' "$1"; read -r ans; [ "$ans" = "y" ] || [ "$ans" = "Y" ]
}

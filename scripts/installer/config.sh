#!/bin/sh
# Phase 2: generate .env and the dedicated tunnel keypair.
# Non-interactive: pass SERVER_HOST / SERVER_USER env vars. Interactive otherwise.
set -eu
. "$(dirname "$0")/../lib/common.sh"
cd "$(dirname "$0")/../.."
log_step "Config"
if [ -f .env ]; then log_ok ".env already exists (kept)"; else
  [ -n "${SERVER_HOST:-}" ] || { printf 'Server IP or domain: '; read -r SERVER_HOST; }
  [ -n "${SERVER_USER:-}" ] || { printf 'Server ssh user [root]: '; read -r SERVER_USER; SERVER_USER="${SERVER_USER:-root}"; }
  TOKEN=$(python3 -c "import secrets;print(secrets.token_hex(16))")
  [ -n "${PHONE_ROOTFS:-}" ] || { printf 'Phone proot rootfs path [DSH Go default]: '; read -r PHONE_ROOTFS; PHONE_ROOTFS="${PHONE_ROOTFS:-/data/data/io.github.ccch1mneyyy.dsh_app/files/runtime/rootfs}"; }
  sed -e "s/YOUR_SERVER_IP_OR_DOMAIN/$SERVER_HOST/" -e "s/YOUR_SSH_USER/$SERVER_USER/" \
      -e "s|/data/data/YOUR_PROOT_APP/files/runtime/rootfs|$PHONE_ROOTFS|" \
      -e "s/GENERATE_A_RANDOM_TOKEN/$TOKEN/" .env.example > .env
  log_ok ".env generated (AGENT_TOKEN randomized)"
fi
mkdir -p "$MPC_HOME"
if [ -f "$MPC_HOME/tunnel_key" ]; then log_ok "tunnel key exists"; else
  ssh-keygen -t ed25519 -N '' -f "$MPC_HOME/tunnel_key" -C "muse-phone-control" >/dev/null
  log_ok "tunnel keypair generated at $MPC_HOME/tunnel_key(.pub)"
fi
echo "Public key (installed on the server by the next phase):"; cat "$MPC_HOME/tunnel_key.pub"

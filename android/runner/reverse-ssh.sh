#!/bin/bash
# Runs INSIDE the proot rootfs. Keeps the reverse tunnel alive.
# Server side sees: 127.0.0.1:2222 -> phone 127.0.0.1:5555
source /root/.env 2>/dev/null || true
exec ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=2 \
  -o StrictHostKeyChecking=accept-new -LogLevel=ERROR \
  -i /root/.ssh/tunnel_key \
  -R "127.0.0.1:${TUNNEL_PORT:-2222}:127.0.0.1:5555" \
  "${TUNNEL_USER:-phonetunnel}@${SERVER_HOST:?set SERVER_HOST}"

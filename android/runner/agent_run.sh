#!/bin/sh
# Starts agent.py inside the proot rootfs (same env -i discipline as run.sh).
# PHONE_ROOTFS comes from /data/adb/phone_tunnel/mpc.env (written by the
# installer phone phase); the placeholder below is only a fallback.
[ -f /data/adb/phone_tunnel/mpc.env ] && . /data/adb/phone_tunnel/mpc.env
ROOTFS="${PHONE_ROOTFS:-/data/data/YOUR_PROOT_APP/files/runtime/rootfs}"
# Agent token: read from the rootfs /root/.env the installer wrote.
TOKEN=$(sed -n 's/^AGENT_TOKEN=//p' "$ROOTFS/root/.env" 2>/dev/null | head -1)
# AGENT_IPC_DIR must match android_runner.sh's DIR ($ROOTFS/root/workspace/agent).
chroot "$ROOTFS" /usr/bin/env -i HOME=/root PATH=/usr/bin:/usr/sbin:/bin:/sbin \
  AGENT_TOKEN="$TOKEN" AGENT_IPC_DIR=/root/workspace/agent \
  /usr/bin/python3 /root/agent.py

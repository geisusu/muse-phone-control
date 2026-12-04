#!/bin/sh
# Starts agent.py inside the proot rootfs (same env -i discipline as run.sh).
ROOTFS="${PHONE_ROOTFS:-/data/data/YOUR_PROOT_APP/files/runtime/rootfs}"
chroot "$ROOTFS" /usr/bin/env -i HOME=/root PATH=/usr/bin:/usr/sbin:/bin:/sbin \
  AGENT_TOKEN="${AGENT_TOKEN:-}" /usr/bin/python3 /root/agent.py

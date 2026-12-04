#!/bin/sh
# Root runner: PPID 1 supervisor. Loops the tunnel inside the proot rootfs.
# Bare chroot has no env -> must pass env -i with PATH (rc=127 pitfall).
[ -f /data/adb/phone_tunnel/mpc.env ] && . /data/adb/phone_tunnel/mpc.env
ROOTFS="${PHONE_ROOTFS:-/data/data/YOUR_PROOT_APP/files/runtime/rootfs}"
LOG=/data/adb/phone_tunnel/root-tunnel.log
exec >>"$LOG" 2>&1
while true; do
  chroot "$ROOTFS" /usr/bin/env -i HOME=/root PATH=/usr/bin:/usr/sbin:/bin:/sbin /bin/bash /root/reverse-ssh.sh
  echo "tunnel exited rc=$? - restarting in 5s"
  sleep 5
done

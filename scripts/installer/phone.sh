#!/bin/sh
# Phase 4: deploy phone side through a LOCALLY connected adb device
# (USB or same-LAN adb). Needs root (KernelSU su) on the phone.
set -eu
. "$(dirname "$0")/../lib/common.sh"
load_env
cd "$(dirname "$0")/../.."
SERIAL="${1:-}"
ADB="adb"; [ -n "$SERIAL" ] && ADB="adb -s $SERIAL"
$ADB get-state >/dev/null
$ADB shell su -c id | grep -q 'uid=0' || { echo "phone root (su) not available - check KernelSU"; exit 1; }
log_ok "phone connected and rooted"
ROOTFS_PATH="${PHONE_ROOTFS:-/data/data/YOUR_PROOT_APP/files/runtime/rootfs}"
confirm "Deploy phone side (KSU service.d + runner + agent, then reboot phone)?" || { echo skipped; exit 0; }
$ADB push android/service.d/90-muse-agent.sh android/runner/run.sh android/runner/agent_run.sh android/runner/android_runner.sh android/runner/reverse-ssh.sh android/runner/agent.py /data/local/tmp/mpc/ >/dev/null
$ADB shell su -c '
  mkdir -p /data/adb/phone_tunnel /data/adb/service.d
  cp /data/local/tmp/mpc/90-muse-agent.sh /data/adb/service.d/
  cp /data/local/tmp/mpc/run.sh /data/local/tmp/mpc/agent_run.sh /data/local/tmp/mpc/android_runner.sh /data/adb/phone_tunnel/
  chmod 755 /data/adb/service.d/90-muse-agent.sh /data/adb/phone_tunnel/run.sh /data/adb/phone_tunnel/agent_run.sh /data/adb/phone_tunnel/android_runner.sh
'
$ADB shell su -c "printf 'PHONE_ROOTFS=%s\n' '$ROOTFS_PATH' > /data/adb/phone_tunnel/mpc.env"
# tunnel key + config go into the proot rootfs /root/
$ADB push "$MPC_HOME/tunnel_key" /data/local/tmp/mpc/tunnel_key >/dev/null
$ADB shell su -c "
  mkdir -p $ROOTFS_PATH/root/.ssh $ROOTFS_PATH/root/workspace/agent
  cp /data/local/tmp/mpc/tunnel_key $ROOTFS_PATH/root/.ssh/tunnel_key
  cp /data/local/tmp/mpc/reverse-ssh.sh /data/local/tmp/mpc/agent.py $ROOTFS_PATH/root/
  chmod 600 $ROOTFS_PATH/root/.ssh/tunnel_key
  printf 'SERVER_HOST=%s\nTUNNEL_USER=%s\nTUNNEL_PORT=%s\nAGENT_TOKEN=%s\n' '$SERVER_HOST' '$TUNNEL_USER' '$TUNNEL_PORT' '${AGENT_TOKEN:-}' > $ROOTFS_PATH/root/.env
"
log_ok "phone side deployed - rebooting phone"
$ADB reboot || true

#!/bin/sh
# Phase 3: deploy server side over ssh - tunnel account + sshd hardening.
set -eu
. "$(dirname "$0")/../lib/common.sh"
load_env
cd "$(dirname "$0")/../.."
: "${SERVER_HOST:?run install.sh config first}" "${SERVER_USER:=root}"
confirm "Deploy server side on $SERVER_HOST (creates user '$TUNNEL_USER', installs sshd snippet, reloads sshd)?" || { echo "skipped"; exit 0; }
scp server/sshd_tunnel.conf.example "$SERVER_USER@$SERVER_HOST:/tmp/10-tunnel.conf"
scp "$MPC_HOME/tunnel_key.pub" "$SERVER_USER@$SERVER_HOST:/tmp/tunnel_key.pub"
ssh "$SERVER_USER@$SERVER_HOST" 'sh -s' <<REMOTE
set -e
id $TUNNEL_USER >/dev/null 2>&1 || useradd -m -s /usr/sbin/nologin $TUNNEL_USER
mkdir -p /home/$TUNNEL_USER/.ssh
printf 'restrict,port-forwarding,permitlisten="127.0.0.1:$TUNNEL_PORT" ' > /home/$TUNNEL_USER/.ssh/authorized_keys
cat /tmp/tunnel_key.pub >> /home/$TUNNEL_USER/.ssh/authorized_keys
chmod 700 /home/$TUNNEL_USER/.ssh; chmod 600 /home/$TUNNEL_USER/.ssh/authorized_keys
chown -R $TUNNEL_USER:$TUNNEL_USER /home/$TUNNEL_USER/.ssh
cp /tmp/10-tunnel.conf /etc/ssh/sshd_config.d/10-tunnel.conf
sed -i "s/^Match User .*/Match User $TUNNEL_USER/" /etc/ssh/sshd_config.d/10-tunnel.conf
sshd -t && (systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || service ssh reload)
echo server-side done
REMOTE
log_ok "server side deployed"

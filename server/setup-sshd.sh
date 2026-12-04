#!/bin/sh
# Run on the server as root AFTER review. Creates the tunnel account and
# installs the sshd snippet. Deliberately explicit, no silent changes.
set -eu
id phonetunnel >/dev/null 2>&1 || useradd -m -s /usr/sbin/nologin phonetunnel
mkdir -p /home/phonetunnel/.ssh
if [ -n "${1:-}" ] && [ -f "$1" ]; then
  printf 'restrict,port-forwarding,permitlisten="127.0.0.1:2222" ' > /home/phonetunnel/.ssh/authorized_keys
  cat "$1" >> /home/phonetunnel/.ssh/authorized_keys
  chmod 700 /home/phonetunnel/.ssh; chmod 600 /home/phonetunnel/.ssh/authorized_keys
  chown -R phonetunnel:phonetunnel /home/phonetunnel/.ssh
  echo "public key installed from $1"
else
  echo "Now paste the tunnel PUBLIC key (generated on the control side) into"
  echo "/home/phonetunnel/.ssh/authorized_keys with this prefix:"
  echo 'restrict,port-forwarding,permitlisten="127.0.0.1:2222"'
  echo "(or re-run with the pubkey file as argument and it is written for you)"
fi
cp "$(dirname "$0")/sshd_tunnel.conf.example" /etc/ssh/sshd_config.d/10-tunnel.conf
sshd -t && systemctl reload ssh || service ssh reload

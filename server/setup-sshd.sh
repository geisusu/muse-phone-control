#!/bin/sh
# Run on the server as root AFTER review. Creates the tunnel account and
# installs the sshd snippet. Deliberately explicit, no silent changes.
set -eu
id phonetunnel >/dev/null 2>&1 || useradd -m -s /usr/sbin/nologin phonetunnel
mkdir -p /home/phonetunnel/.ssh
echo "Now paste the phone's tunnel PUBLIC key into /home/phonetunnel/.ssh/authorized_keys"
echo "with this prefix: restrict,port-forwarding,permitlisten="127.0.0.1:2222""
cp "$(dirname "$0")/sshd_tunnel.conf.example" /etc/ssh/sshd_config.d/10-tunnel.conf
sshd -t && systemctl reload ssh || service ssh reload

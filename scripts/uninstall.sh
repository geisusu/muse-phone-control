#!/bin/sh
# Prints removal steps (deliberately manual).
echo "Phone: remove the KSU service.d script and /data/adb/phone_tunnel/, reboot."
echo "Server: remove the tunnel account or its authorized_keys entry; remove the sshd config snippet and reload sshd."
echo "Host: adb disconnect 127.0.0.1:2222 (use the real ADB_ADDR from .env)"

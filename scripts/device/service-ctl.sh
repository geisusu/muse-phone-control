#!/bin/sh
# Run ON the phone (root): status of runner + tunnel processes.
ps -A | grep -E 'phone_tunnel|reverse-ssh' | grep -v grep || echo "not running"
tail -n 50 /data/adb/phone_tunnel/root-tunnel.log 2>/dev/null || true

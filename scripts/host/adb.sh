#!/bin/sh
# Whitelisted adb wrapper: always targets the tunnel device explicitly.
set -eu
cd "$(dirname "$0")/../.." && [ -f .env ] && . ./.env
exec adb -s "${ADB_ADDR:-127.0.0.1:2222}" "$@"

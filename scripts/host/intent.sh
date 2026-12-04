#!/bin/sh
# Open an Intent URI via the tunnel device. Check config/policy first.
set -eu
[ $# -ge 1 ] || { echo "usage: intent.sh <intent-uri>"; exit 2; }
exec "$(dirname "$0")/adb.sh" shell am start -a android.intent.action.VIEW -d "$1"

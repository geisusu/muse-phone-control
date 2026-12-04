#!/bin/sh
# Optional installer step: install the overlay companion APK that ships
# with this repo (android/companion/release/muse-companion.apk).
# End users never download the APK separately; the installer brings it
# along while deploying the agent. Skips when already installed.
# Usage: ADB="adb -s <serial>" sh scripts/install_companion.sh
set -eu
PKG="com.muse.phonecontrol.companion"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APK="$ROOT/android/companion/release/muse-companion.apk"
ADB="${ADB:-adb}"

if [ ! -f "$APK" ]; then
  echo "companion APK not found at $APK (build it first, see android/companion/README.md)" >&2
  exit 1
fi
if $ADB shell pm path "$PKG" >/dev/null 2>&1; then
  echo "companion already installed, skipping"
else
  echo "installing companion APK..."
  $ADB install -r "$APK"
fi
# Grant the overlay permission without a settings trip (root shell).
$ADB shell su -c "appops set --uid $PKG SYSTEM_ALERT_WINDOW allow" 2>/dev/null \
  || echo "note: grant 'display over other apps' manually in the companion app if the capsule does not appear"
echo "companion ready: open the app once, paste the agent token, tap Start."

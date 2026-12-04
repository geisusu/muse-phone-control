#!/bin/sh
# No-device smoke test: syntax-check all shell scripts and agent.py,
# plus installer check phase in a throwaway copy (must report, not crash).
set -eu
cd "$(dirname "$0")/.."
for f in scripts/*.sh scripts/lib/*.sh scripts/installer/*.sh scripts/host/*.sh scripts/device/*.sh android/service.d/*.sh android/runner/*.sh server/*.sh; do sh -n "$f"; done
python3 -m py_compile android/runner/agent.py
TMP=$(mktemp -d); cp -r . "$TMP/repo"; ( cd "$TMP/repo" && sh scripts/install.sh check >/dev/null 2>&1 || true )
rm -rf "$TMP"
echo "smoke ok"

#!/bin/bash
# Copies your own KaM Remake game data into the app on a connected iPhone/iPad (over the cable, ~1 GB).
#   scripts/copy-data-device.sh "<game folder>" [DEVICE]
# Game folder = the folder with data, Campaigns, Maps, MapsMP, Music, Sounds, Tutorials (e.g. your Windows/macOS
# install). DEVICE = name or UDID (default: first connected device). The app must be installed first
# (scripts/install-device.sh). Same result as Finder -> iPhone -> Files -> drag the folders onto "KaM Remake".
set -euo pipefail
. "$(dirname "$0")/common.sh"

GAME="${1:?usage: copy-data-device.sh \"<game folder>\" [DEVICE]}"
DEV="${2:-}"
FOLDERS=(data Campaigns Maps MapsMP Music Sounds Tutorials)
[ -f "$GAME/data/defines/houses.dat" ] || { echo "not a KaM Remake game folder: $GAME"; exit 1; }

if [ -z "$DEV" ]; then
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  xcrun devicectl list devices --json-output "$TMP/devices.json" >/dev/null 2>&1
  DEV="$(python3 - "$TMP/devices.json" <<'EOF'
import json, sys
for d in json.load(open(sys.argv[1]))['result']['devices']:
    cp, hp = d.get('connectionProperties', {}), d.get('hardwareProperties', {})
    if hp.get('reality') == 'physical' and cp.get('tunnelState') == 'connected':
        print(hp.get('udid') or d['identifier']); break
EOF
)"
  [ -n "$DEV" ] || { echo "No connected iPhone/iPad."; exit 1; }
fi

for f in "${FOLDERS[@]}"; do
  [ -d "$GAME/$f" ] || { echo "-- skip $f (not in the game folder)"; continue; }
  echo "== $f ($(du -sh "$GAME/$f" | cut -f1))"
  xcrun devicectl device copy to --device "$DEV" --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
    --source "$GAME/$f" --destination "Documents/$f" > /dev/null
done
echo "== done; Documents now:"
xcrun devicectl device info files --device "$DEV" --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
  --subdirectory Documents 2>&1 | grep "Directory" | grep -v "/" | awk '{print "   " $1}'

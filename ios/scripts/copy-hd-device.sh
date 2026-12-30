#!/bin/bash
# Copies the upscaled textures / smoothed font made by the macOS build (the 2x cache) into the app on a
# connected iPhone/iPad: Documents/hd, next to the game data (~1 GB over the cable). Nothing is upscaled on iOS.
#   scripts/copy-hd-device.sh [HD_FOLDER] [DEVICE]
# HD_FOLDER = the macOS cache (default ~/Library/Application Support/KaM Remake/hd; made by the macOS game with
# "Upscaled textures" / "Smoothed font" on, with the same game data). DEVICE = name or UDID (default: first
# connected device). Switch it on in the game options or in iOS Settings -> KaM Remake; parts that do not fit
# into the memory of the device stay normal (see the game log, lines "HD:").
set -euo pipefail
. "$(dirname "$0")/common.sh"

HD="${1:-$HOME/Library/Application Support/KaM Remake/hd}"
DEV="${2:-}"
COUNT=$(find "$HD" -maxdepth 1 -name '*.hd' 2>/dev/null | wc -l | tr -d ' ')
[ "$COUNT" -gt 0 ] || { echo "no *.hd files in $HD (start the macOS game with Upscaled textures on first)"; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
if [ -z "$DEV" ]; then
  xcrun devicectl list devices --json-output "$TMP/devices.json" >/dev/null 2>&1
  DEV="$(python3 - "$TMP/devices.json" <<'PY'
import json, sys
for d in json.load(open(sys.argv[1]))['result']['devices']:
    cp, hp = d.get('connectionProperties', {}), d.get('hardwareProperties', {})
    if hp.get('reality') == 'physical' and cp.get('tunnelState') == 'connected':
        print(hp.get('udid') or d['identifier']); break
PY
)"
  [ -n "$DEV" ] || { echo "No connected iPhone/iPad."; exit 1; }
fi

# Only the cache files (not the macOS AI engine, logs, markers). Hard links: no extra disk space
mkdir "$TMP/hd"
find "$HD" -maxdepth 1 -name '*.hd' -exec ln {} "$TMP/hd/" \; 2>/dev/null ||
  find "$HD" -maxdepth 1 -name '*.hd' -exec cp {} "$TMP/hd/" \;
echo "== $COUNT files ($(du -sh "$TMP/hd" | cut -f1)) -> $DEV Documents/hd"
xcrun devicectl device copy to --device "$DEV" --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
  --source "$TMP/hd" --destination "Documents/hd" > /dev/null
echo "== done: $(xcrun devicectl device info files --device "$DEV" --domain-type appDataContainer \
  --domain-identifier "$BUNDLE_ID" --subdirectory Documents/hd 2>&1 | grep -c '\.hd') files in Documents/hd"

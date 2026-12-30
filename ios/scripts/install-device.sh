#!/bin/bash
# Builds (optional), installs and starts "KaM Remake.app" on an iPhone/iPad connected to this Mac.
#   scripts/install-device.sh                     install build/app/device/KaM Remake.app on the connected device
#   scripts/install-device.sh --build             first build (re-sign) the app for this device; the engine only
#                                                 when missing or with KAM_ENGINE=1 (after source changes)
#   scripts/install-device.sh [--build] <DEVICE>  pick the device by name or UDID (xcrun devicectl list devices)
# Env: KAM_TEAM_ID (default: ios/Local.xcconfig, else the Personal Team Xcode knows), KAM_BUNDLE_ID (default:
# ios/Local.xcconfig, else cz.kamremake.ios).
# The device must be unlocked, paired ("Trust this computer") and in Developer Mode. Game data and saves in the
# app's Documents are kept on reinstall. With a free Apple ID the app stops starting after 7 days: run this again.
set -euo pipefail

. "$(dirname "$0")/common.sh"
BUILD=0
[ "${1:-}" = "--build" ] && { BUILD=1; shift; }
DEV="${1:-}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Device: given, else the first connected physical iPhone/iPad
if [ -z "$DEV" ]; then
  xcrun devicectl list devices --json-output "$TMP/devices.json" >/dev/null 2>&1
  DEV="$(python3 - "$TMP/devices.json" <<'EOF'
import json, sys
for d in json.load(open(sys.argv[1]))['result']['devices']:
    cp, hp = d.get('connectionProperties', {}), d.get('hardwareProperties', {})
    if hp.get('reality') == 'physical' and cp.get('tunnelState') == 'connected':
        print(hp.get('udid') or d['identifier']); break
EOF
)"
  [ -n "$DEV" ] || { echo "No connected iPhone/iPad: connect it with a cable, unlock it, trust this Mac."; exit 1; }
fi
echo "== device: $DEV"

if [ $BUILD = 1 ]; then
  TEAM="${KAM_TEAM_ID:-$(local_setting DEVELOPMENT_TEAM)}"
  if [ -z "$TEAM" ]; then
    # The (only) Personal Team signed in to Xcode
    TEAM="$(defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null \
            | grep -E 'teamID' | head -1 | sed -E 's/.*= *"?([A-Z0-9]+)"?;/\1/')"
  fi
  [ -n "$TEAM" ] || { echo "No team: sign in to Xcode (Settings -> Accounts) or set KAM_TEAM_ID."; exit 1; }
  # Engine only when missing (or KAM_ENGINE=1): re-signing needs just the app build
  if [ ! -f "$PROJ/build/ios/device/libkamcore.a" ] || [ "${KAM_ENGINE:-0}" = 1 ]; then
    "$HERE/build-engine.sh" device
  fi
  KAM_DEVICE_ID="$DEV" KAM_BUNDLE_ID="$BUNDLE_ID" "$HERE/build-app.sh" device "$TEAM"
fi

APP="$PROJ/build/app/device/KaM Remake.app"
[ -d "$APP" ] || { echo "missing $APP: run scripts/install-device.sh --build"; exit 1; }
EXP="$(security cms -D -i "$APP/embedded.mobileprovision" 2>/dev/null | plutil -extract ExpirationDate raw - 2>/dev/null || true)"
echo "== signature valid until: ${EXP:-?}"

xcrun devicectl device install app --device "$DEV" "$APP" 2>&1 | grep -vE "^\s*$" | tail -5
echo "== starting"
if OUT="$(xcrun devicectl device process launch --device "$DEV" --terminate-existing "$BUNDLE_ID" 2>&1)"; then
  echo "$OUT" | tail -1
elif echo "$OUT" | grep -q "could not be, unlocked"; then
  echo "Installed. The device is locked: unlock it and start KaM Remake from the home screen (or run this again)."
else
  echo "$OUT" | tail -3
  echo "Start failed. First install on this device? On the device: Settings -> General -> VPN & Device Management"
  echo "-> Developer App -> trust your Apple ID, then start KaM Remake from the home screen."
  exit 1
fi

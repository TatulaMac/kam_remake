#!/bin/bash
# Builds "KaM Remake.app" with xcodebuild from ios/KaMRemake.xcodeproj.
#   scripts/build-app.sh sim                 -> build/app/sim/KaM Remake.app (Simulator, ad hoc signed)
#   scripts/build-app.sh device [TEAM_ID]    -> build/app/device/KaM Remake.app (signed with your Personal Team)
# Env: KAM_DEVICE_ID (device UDID to register/build for), KAM_CONFIG=Release|Debug (default Release), KAM_BUNDLE_ID (must be unique
#      in the world: use your own when you build this for your devices). Team and bundle id can also be set
#      permanently in ios/Local.xcconfig (see ios/Signing.xcconfig).
# Needs build/ios/<variant>/libkamcore.a (scripts/build-engine.sh) and vendor/ios/<variant> (scripts/build-deps.sh).
# Device signing: sign in to Xcode once (Xcode -> Settings -> Accounts). TEAM_ID is the 10 character id shown
# there (Personal Team); it can also come from KAM_TEAM_ID.
set -euo pipefail

. "$(dirname "$0")/common.sh"
V="${1:?usage: build-app.sh sim|device [TEAM_ID]}"
CONFIG="${KAM_CONFIG:-Release}"
LOG="$PROJ/logs/app-$V.log"
DERIVED="$PROJ/build/xcode-$V"
mkdir -p "$PROJ/logs"

case "$V" in
  sim)
    [ -f "$PROJ/build/ios/sim/libkamcore.a" ] || { echo "missing build/ios/sim/libkamcore.a: run scripts/build-engine.sh sim"; exit 1; }
    ARGS=(-sdk iphonesimulator -destination 'generic/platform=iOS Simulator'
          CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM=) ;;
  device)
    [ -f "$PROJ/build/ios/device/libkamcore.a" ] || { echo "missing build/ios/device/libkamcore.a: run scripts/build-engine.sh device"; exit 1; }
    TEAM="${2:-${KAM_TEAM_ID:-$(local_setting DEVELOPMENT_TEAM)}}"
    [ -n "$TEAM" ] || { echo "device build needs your Team ID: scripts/build-app.sh device <TEAM_ID>"; exit 1; }
    # A concrete device (KAM_DEVICE_ID = UDID) gets registered in the team and added to the profile; needed for
    # every new iPhone (family) with a free Apple ID
    DEST='generic/platform=iOS'
    [ -n "${KAM_DEVICE_ID:-}" ] && DEST="id=$KAM_DEVICE_ID"
    ARGS=(-sdk iphoneos -destination "$DEST" -allowProvisioningUpdates -allowProvisioningDeviceRegistration
          DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic) ;;
  *) echo "usage: build-app.sh sim|device [TEAM_ID]"; exit 1 ;;
esac

echo "== xcodebuild $V ($CONFIG, $BUNDLE_ID), log: $LOG"
set +e
xcodebuild -project "$PROJ/KaMRemake.xcodeproj" -scheme KaMRemake -configuration "$CONFIG" \
  -derivedDataPath "$DERIVED" "${ARGS[@]}" KAM_BUNDLE_ID="$BUNDLE_ID" build > "$LOG" 2>&1
RC=$?
set -e
if [ $RC -ne 0 ]; then
  grep -E "error:|warning: .*(KaM|kam)|\*\* BUILD" "$LOG" | head -40
  exit $RC
fi
grep -E "warning:" "$LOG" | grep -v "no_fixup_chains\|FPC_THREADVARTABLES\|pointer not aligned" | sort -u | head -20 || true

SUB=$([ "$V" = sim ] && echo iphonesimulator || echo iphoneos)
APP="$DERIVED/Build/Products/$CONFIG-$SUB/KaM Remake.app"
mkdir -p "$PROJ/build/app/$V"
rm -rf "$PROJ/build/app/$V/KaM Remake.app"
cp -R "$APP" "$PROJ/build/app/$V/"
[ -d "$APP.dSYM" ] && { rm -rf "$PROJ/build/app/$V/KaM Remake.app.dSYM"; cp -R "$APP.dSYM" "$PROJ/build/app/$V/"; }
echo "== built: build/app/$V/KaM Remake.app ($(du -sh "$PROJ/build/app/$V/KaM Remake.app" | cut -f1))"

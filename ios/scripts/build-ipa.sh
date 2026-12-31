#!/bin/bash
# Builds an UNSIGNED "KaM Remake" .ipa for people without a Mac: they sign it with their own Apple ID in a
# sideloading tool (e.g. Sideloadly). No game data, no certificate, no profile, no team id inside.
#   scripts/build-ipa.sh            clean engine build + app -> build/ipa/KaM-Remake-r<rev>-ios-unsigned.ipa
#   scripts/build-ipa.sh noengine   keep build/ios/device/libkamcore.a
# Needs vendor/ios/device (scripts/build-deps.sh device). The matching .dSYM is kept next to the .ipa (not for
# publishing): it is needed to symbolize crash reports of testers. Fails when the result contains a signature or
# paths of this Mac.
set -euo pipefail

. "$(dirname "$0")/common.sh"
SRC="$PROJ/vendor/src"
OUT="$PROJ/build/ipa"
DERIVED="$PROJ/build/xcode-ipa"
LOG="$PROJ/logs/ipa.log"
REV="$(sed -n 's/^GAME_REVISION_NUM=\([0-9]*\).*/\1/p' "$REPO/KM_Revision.inc")"
IPA="$OUT/KaM-Remake-r$REV-ios-unsigned.ipa"
MINIMP3="$TC/src/minimp3"; [ -d "$MINIMP3" ] || MINIMP3="$SRC/minimp3"
mkdir -p "$PROJ/logs"

[ "${1:-}" = noengine ] || "$HERE/build-engine.sh" device

echo "== xcodebuild (unsigned), log: $LOG"
rm -rf "$DERIVED" "$OUT"; mkdir -p "$OUT/Payload"
# Default bundle id and no team, whatever ios/Local.xcconfig says
xcodebuild -project "$PROJ/KaMRemake.xcodeproj" -scheme KaMRemake -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM= \
  KAM_BUNDLE_ID="${KAM_BUNDLE_ID:-cz.kamremake.ios}" build > "$LOG" 2>&1 \
  || { grep -E "error:|\*\* BUILD" "$LOG" | head -20; exit 1; }
cp -R "$DERIVED/Build/Products/Release-iphoneos/KaM Remake.app" "$OUT/Payload/"
cp -R "$DERIVED/Build/Products/Release-iphoneos/KaM Remake.app.dSYM" "$OUT/"
APP="$OUT/Payload/KaM Remake.app"
strip -S -x "$APP/KaM Remake"

# Licenses have to be distributed together with the binary
{
  echo "KaM Remake for iOS r$REV - licenses"
  echo "Source code: https://github.com/TatulaMac/kam_remake (branch ios-arm64)"
  echo "Free Pascal RTL and LazUtils are linked under the LGPL with the static linking exception."
  add() { printf '\n\n======== %s ========\n\n' "$1"; cat "$2"; }
  add "KaM Remake and the iOS port (GNU AGPL v3)" "$REPO/LICENSE.txt"
  add "gl4es" "$SRC/gl4es/LICENSE"
  add "OpenAL Soft" "$SRC/openal-soft/COPYING"
  add "OpenAL Soft: BSD-3-Clause parts" "$SRC/openal-soft/BSD-3Clause"
  add "OpenAL Soft: PFFFT" "$SRC/openal-soft/LICENSE-pffft"
  add "libogg" "$SRC/libogg/COPYING"
  add "libvorbis" "$SRC/libvorbis/COPYING"
  add "minimp3" "$MINIMP3/LICENSE"
} > "$APP/Licenses.txt"

# Checks: nothing personal, nothing signed
[ ! -e "$APP/embedded.mobileprovision" ] && [ ! -e "$APP/_CodeSignature" ] || { echo "ERROR: the app is signed"; exit 1; }
if grep -raqE "/Users/|/Volumes/|$(id -un)" "$APP"; then
  echo "ERROR: paths or the user name of this Mac in:"; grep -ralE "/Users/|/Volumes/|$(id -un)" "$APP"; exit 1
fi
find "$OUT/Payload" -name .DS_Store -delete
(cd "$OUT" && zip -qryX "$IPA" Payload)
rm -rf "$OUT/Payload"
echo "== $IPA ($(du -h "$IPA" | cut -f1 | tr -d ' '))"
echo "== sha256 $(shasum -a 256 "$IPA" | cut -d' ' -f1)"

#!/bin/bash
# Builds the KaM Remake engine as a static library for iOS: build/ios/<variant>/libkamcore.a
#   scripts/build-engine.sh device|sim [extra FPC options]
# Env: KAM_MULTIPLAYER=0 hides the Multiplayer menu (shown by default: play with the macOS build over LAN by IP;
#      both builds use -dDBG_SKIP_SECURE_AUTH and the same engine revision, otherwise they cannot connect).
# Same sources and unit set as the Android port (android/pascal/kamcore.lpr + shims), compiled by FPC 3.2.4
# for -Tios with -Cn (no link). FPC's object list (linkfiles*.res: kamcore, all units, RTL) is packed into one
# archive with libtool. The app links it together with vendor/ios/<variant>/lib/*.a (see ios/ Xcode project).
# Always a clean build: incremental FPC builds hit internal errors 200611031 / 200510011 in this code base.
set -euo pipefail

. "$(dirname "$0")/common.sh"
V="${1:?usage: build-engine.sh device|sim [fpc options]}"; shift
OUT="$PROJ/build/ios/$V"
UNITS="$OUT/units"
LOG="$PROJ/logs/engine-$V.log"

rm -rf "$UNITS"
mkdir -p "$UNITS" "$OUT"

# Multiplayer with the macOS build needs the same network protocol: warn when the macOS branch has commits that
# this branch does not contain yet. Checked: origin (GitHub) and, if set up, macos-local (macOS repo on this Mac).
for r in origin macos-local; do
  if git -C "$REPO" fetch -q "$r" macos-arm64 2>/dev/null &&
     ! git -C "$REPO" merge-base --is-ancestor FETCH_HEAD HEAD; then
    echo "!! WARNING: $r/macos-arm64 has commits missing here - iOS and macOS may not play together"
    echo "   (merge them: git merge $r/macos-arm64):"
    git -C "$REPO" log --oneline HEAD..FETCH_HEAD | head -5
  fi
done

# PascalScript submodule + the aarch64 / DelphiUnicode patch (fresh clone). An existing checkout is left alone.
PS="$REPO/src/ext/pascalscript_submodule"
[ -d "$PS/Source" ] || git -C "$REPO" submodule update -q --init src/ext/pascalscript_submodule
if [ ! -f "$PS/Source/aarch64methods.inc" ]; then
  for p in "$PROJ"/patches/pascalscript/*.patch; do echo "== applying $(basename "$p")"; git -C "$PS" apply "$p"; done
fi

DEFS=(-dDBG_SKIP_SECURE_AUTH) # Same as the macOS build (KaM_Remake_macOS.lpi), required to join each other's games
[ "${KAM_MULTIPLAYER:-1}" = 1 ] || DEFS+=(-dNO_MULTIPLAYER_UI)

FU=(-Fu"$REPO/android/pascal" -Fu"$REPO/android/pascal/shims" -Fi"$REPO/android/pascal/shims")
while IFS= read -r d; do
  FU+=(-Fu"$REPO/src/$d" -Fi"$REPO/src/$d")
done < <(cd "$REPO/src" && find . -type d \
    -not -path './forms*' -not -path './ext/Virtual-TreeView*' -not -path './ext/BGRABitmap*' \
    -not -path './ext/Overbyte*' -not -path './ext/LazarusOpenGL*' -not -path './ext/pascalscript_submodule*' \
    -not -path './unused*' | sort)
FU+=(-Fu"$REPO/src/ext/pascalscript_submodule/Source" -Fi"$REPO/src/ext/pascalscript_submodule/Source")

# Same message filter as the Android build (hints/notes the code base produces by the thousand)
QUIET=-vm5023,5024,5025,5026,5027,5028,5057,5058,5059,5060,5089,5090,5091,5092,5093,6058,3123,3124,4055,4056,4079,4080,4081,4082,5036,5037,4035,4105,4104

echo "== engine ($V), log: $LOG"
start=$(date +%s)
"$HERE/fpc-ios.sh" "$V" -Cn -MDelphi -Sh -Sa -O2 -g -gl -vewn $QUIET \
  -Fi"$REPO" "${FU[@]}" -FU"$UNITS" -FE"$OUT" \
  "${DEFS[@]}" "$@" "$REPO/android/pascal/kamcore.lpr" > "$LOG" 2>&1 \
  || { grep -E "Error|Fatal" "$LOG" | head -40; echo "FAILED, see $LOG"; exit 1; }

# One static archive from FPC's object list (-filelist: the project path contains spaces)
rm -f "$OUT/libkamcore.a"
libtool -static -o "$OUT/libkamcore.a" -filelist "$(ls "$OUT"/linkfiles*.res | head -1)" 2> "$OUT/libtool.log" \
  || { cat "$OUT/libtool.log"; exit 1; }
rm -f "$OUT"/linkfiles*.res "$OUT"/linksyms*.fpc "$OUT"/symbol_order*.fpc "$OUT"/ppas.sh
echo "== $OUT/libkamcore.a ($(du -h "$OUT/libkamcore.a" | cut -f1), $(( $(date +%s) - start )) s)"

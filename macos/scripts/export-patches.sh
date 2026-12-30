#!/bin/bash
# export-patches.sh – exports all macOS port commits of src/kam_remake (branch macos-arm64) to patches/kam_remake/.
# Base = merge commit "Merge Vadim170/kam-remake-android android/r16397" on top of reyandme/kam_remake master.
# To re-create the branch elsewhere:
#   git clone https://github.com/reyandme/kam_remake.git && cd kam_remake
#   git checkout -b macos-arm64 <upstream base>   (see patches/kam_remake/BASE.txt)
#   git pull --no-rebase https://github.com/Vadim170/kam-remake-android.git android/r16397
#   git am ../patches/kam_remake/*.patch
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Layout: <project>/src/kam_remake (local working folder) or <repo>/macos/scripts (git checkout)
if [ -d "$ROOT/src/kam_remake" ]; then SRC="$ROOT/src/kam_remake"; else SRC="$(cd "$ROOT/.." && pwd)"; fi
OUT="$ROOT/patches/kam_remake"
BASE="$(git -C "$SRC" log --merges --format=%H --grep='Merge Vadim170/kam-remake-android' -1)"
[ -n "$BASE" ] || { echo "ERROR: base merge commit not found"; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT"
git -C "$SRC" format-patch -q "$BASE..macos-arm64" -o "$OUT"
{
  echo "upstream: https://github.com/reyandme/kam_remake.git master @ $(git -C "$SRC" rev-parse "$BASE^1")"
  echo "merged:   https://github.com/Vadim170/kam-remake-android.git android/r16397 @ $(git -C "$SRC" rev-parse "$BASE^2")"
  echo "base merge commit (local): $BASE"
} > "$OUT/BASE.txt"
echo "Exported $(ls "$OUT"/*.patch | wc -l | tr -d ' ') patches to $OUT"

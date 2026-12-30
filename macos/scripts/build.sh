#!/bin/bash
# build.sh – compiles KaM Remake for macOS arm64 (Cocoa) with lazbuild.
#
# Prerequisite: scripts/setup-toolchain.sh has been run once (creates ~/kam-toolchain).
# Source: src/kam_remake (git branch macos-arm64).
# Output: src/kam_remake/build/macos/KaM_Remake (plain executable; scripts/bundle.sh makes the .app)
# Full log: logs/build-<date>.log
# Usage: scripts/build.sh            (clean build, ~35 s)
#        scripts/build.sh fast       (keep compiled units – may hit FPC internal error 200611031)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Layout: <project>/src/kam_remake (local working folder) or <repo>/macos/scripts (git checkout)
if [ -d "$ROOT/src/kam_remake" ]; then SRC="$ROOT/src/kam_remake"; else SRC="$(cd "$ROOT/.." && pwd)"; fi
TC="${KAM_TOOLCHAIN:-$HOME/kam-toolchain}"
[ -f "$TC/env.sh" ] || { echo "ERROR: toolchain missing – run scripts/setup-toolchain.sh first"; exit 1; }
# shellcheck disable=SC1091
. "$TC/env.sh"
[ -d /Library/Developer/CommandLineTools/usr/bin ] && export DEVELOPER_DIR=/Library/Developer/CommandLineTools

# PascalScript submodule + aarch64 patch from the Android port (adds a native aarch64 call helper)
git -C "$SRC" submodule update --init src/ext/pascalscript_submodule
PS="$SRC/src/ext/pascalscript_submodule"
PSPATCH="$SRC/android/toolchain/patches/pascalscript-aarch64.patch"
if git -C "$PS" apply --check "$PSPATCH" 2>/dev/null; then
  echo "== applying PascalScript aarch64 patch"
  git -C "$PS" apply "$PSPATCH"
fi
for p in "$ROOT"/patches/pascalscript/*.patch; do
  [ -e "$p" ] || continue
  if git -C "$PS" apply --check "$p" 2>/dev/null; then echo "== applying $(basename "$p")"; git -C "$PS" apply "$p"; fi
done

# Always a clean build by default: incremental FPC builds of this project hit
# "Internal error 200611031" (generics). `scripts/build.sh fast` skips the cleanup.
[ "${1:-}" = fast ] || rm -rf "$SRC/build/macos/units"

# --- Native audio libraries -> build/macos/lib (all with @rpath install names) ---
# libbass.dylib: BASS API subset on OpenAL Soft (music), source shared with the Android port
# OpenAL Soft / libvorbisfile / libvorbis / libogg: copied from Homebrew
LIB="$SRC/build/macos/lib"
mkdir -p "$LIB"
BREW="$(brew --prefix)/opt"
copy_lib() { # copy_lib <path> : copy dylib, set id to @rpath/<name>, add unversioned symlink for -l linking
  local src="$1" name; name="$(basename "$src")"
  cp -f "$src" "$LIB/$name"; chmod u+w "$LIB/$name"
  install_name_tool -id "@rpath/$name" "$LIB/$name"
  ln -sf "$name" "$LIB/$(echo "$name" | sed -E 's/\.[0-9.]+\.dylib$/.dylib/')"
}
copy_lib "$BREW/openal-soft/lib/libopenal.1.dylib"
copy_lib "$BREW/libogg/lib/libogg.0.dylib"
copy_lib "$BREW/libvorbis/lib/libvorbis.0.dylib"
copy_lib "$BREW/libvorbis/lib/libvorbisfile.3.dylib"
# rewrite references between the copied libs to @rpath
for f in "$LIB"/*.dylib; do
  [ -L "$f" ] && continue
  for dep in $(otool -L "$f" | awk 'NR>1 {print $1}' | grep -E "^$(brew --prefix)|^/opt/homebrew"); do
    install_name_tool -change "$dep" "@rpath/$(basename "$dep")" "$f"
  done
done
clang -arch arm64 -mmacosx-version-min=11.0 -O2 -fPIC -shared -fvisibility=hidden -Wall -Wno-unused-function \
  -I"$TC/src/minimp3" -I"$BREW/openal-soft/include" -I"$BREW/libvorbis/include" -I"$BREW/libogg/include" \
  -o "$LIB/libbass.dylib" "$SRC/android/native/bass_android.c" \
  -L"$LIB" -lopenal -lvorbisfile -lvorbis -logg -install_name @rpath/libbass.dylib 2>&1 | grep -v "built for newer version" || true
for f in "$LIB"/*.dylib; do [ -L "$f" ] || codesign -f -s - "$f" 2>/dev/null; done
mkdir -p "$ROOT/logs" "$SRC/build/macos"
LOG="$ROOT/logs/build-$(date +%Y%m%d-%H%M%S).log"
echo "== lazbuild (log: $LOG)"
cd "$SRC"
# shellcheck disable=SC2086
if lazbuild $LAZBUILD_OPTS KaM_Remake_macOS.lpi > "$LOG" 2>&1; then
  echo "OK: $SRC/build/macos/KaM_Remake"
  file "$SRC/build/macos/KaM_Remake"
else
  echo "BUILD FAILED – errors:"
  grep -E "Error:|Fatal:" "$LOG" | head -20
  echo "--- tail:"
  tail -40 "$LOG"
  exit 1
fi

#!/bin/bash
# setup-toolchain.sh – builds Free Pascal + Lazarus (lazbuild, Cocoa LCL) for aarch64-darwin from source.
#
# Why not fpcupdeluxe: it is GUI-only (no CLI build for darwin), not scriptable/reproducible.
# Result: $KAM_TOOLCHAIN (default ~/kam-toolchain – must be a path WITHOUT spaces):
#   fpc/bin/fpc, fpc/bin/ppca64, fpc/etc/fpc.cfg   – Free Pascal compiler + RTL/packages
#   lazarus/lazbuild                              – Lazarus command line builder (LCL for cocoa built on demand)
#   env.sh                                        – `source` it to get PATH etc.
#
# Requirements: Homebrew `fpc` (3.2.2, bootstrap only): brew install fpc ; Xcode or Command Line Tools; git.
# Idempotent: re-running skips finished steps. Delete $KAM_TOOLCHAIN to start over.
# Usage: scripts/setup-toolchain.sh
set -euo pipefail

TC="${KAM_TOOLCHAIN:-$HOME/kam-toolchain}"
FPC_TAG="${FPC_TAG:-release_3_2_4}"
LAZ_TAG="${LAZ_TAG:-lazarus_4_8}"
JOBS="$(sysctl -n hw.ncpu)"

case "$TC" in *" "*) echo "ERROR: toolchain path must not contain spaces: $TC"; exit 1;; esac
BOOT="$(command -v fpc || true)"
[ -n "$BOOT" ] || { echo "ERROR: bootstrap fpc missing. Run: brew install fpc"; exit 1; }
# Make sure we bootstrap with the Homebrew compiler, not with our own (half-built) one
case "$BOOT" in "$TC"/*) BOOT=/opt/homebrew/bin/fpc;; esac

# Use Command Line Tools (path without spaces). Xcode lives on a volume with spaces in its name and
# recursive `make` calls inside the FPC/Lazarus makefiles break on spaces in $(MAKE).
if [ -d /Library/Developer/CommandLineTools/usr/bin ]; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
MAKE_BIN="$(xcrun -f make)"
case "$MAKE_BIN" in *" "*) echo "ERROR: make path contains spaces ($MAKE_BIN); install Command Line Tools: xcode-select --install"; exit 1;; esac

# macOS SDK: needed by the linker to find libSystem / frameworks
SDK="${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}"
[ -d "$SDK" ] || { echo "ERROR: macOS SDK not found ($SDK)"; exit 1; }
export SDKROOT="$SDK"
echo "Toolchain: $TC  make: $MAKE_BIN  FPC: $FPC_TAG  Lazarus: $LAZ_TAG  SDK: $SDK  bootstrap: $BOOT ($($BOOT -iV))"
mkdir -p "$TC/src" "$TC/logs"

# --- 1. Sources ---
if [ ! -d "$TC/src/fpc/.git" ]; then
  git clone -q --depth 1 --branch "$FPC_TAG" https://gitlab.com/freepascal.org/fpc/source.git "$TC/src/fpc"
fi
if [ ! -d "$TC/src/lazarus/.git" ]; then
  git clone -q --depth 1 --branch "$LAZ_TAG" https://gitlab.com/freepascal.org/lazarus/lazarus.git "$TC/src/lazarus"
fi

# --- 2. Free Pascal compiler + RTL + packages ---
PPC="$TC/fpc/lib/fpc/$(cat "$TC/src/fpc/compiler/version.pas" | sed -n "s/.*version_nr *= *'\(.*\)'.*/\1/p").$(sed -n "s/.*release_nr *= *'\(.*\)'.*/\1/p" "$TC/src/fpc/compiler/version.pas").$(sed -n "s/.*patch_nr *= *'\(.*\)'.*/\1/p" "$TC/src/fpc/compiler/version.pas")/ppca64"
if [ ! -x "$PPC" ]; then
  echo "== Building FPC (log: $TC/logs/fpc-build.log)"
  "$MAKE_BIN" -C "$TC/src/fpc" -j"$JOBS" all PP="$BOOT" OPT="-XR$SDK" FPMAKEOPT="-T $JOBS" > "$TC/logs/fpc-build.log" 2>&1 \
    || { tail -40 "$TC/logs/fpc-build.log"; exit 1; }
  "$MAKE_BIN" -C "$TC/src/fpc" install PP="$BOOT" PREFIX="$TC/fpc" OPT="-XR$SDK" > "$TC/logs/fpc-install.log" 2>&1 \
    || { tail -40 "$TC/logs/fpc-install.log"; exit 1; }
fi
FPCVER="$(basename "$(dirname "$PPC")")"
ln -sf "../lib/fpc/$FPCVER/ppca64" "$TC/fpc/bin/ppca64"

# fpc.cfg (the compiler looks into <prefix>/etc/fpc.cfg next to bin/)
if [ ! -f "$TC/fpc/etc/fpc.cfg" ]; then
  mkdir -p "$TC/fpc/etc"
  "$TC/fpc/bin/fpcmkcfg" -d basepath="$TC/fpc/lib/fpc/$FPCVER" -o "$TC/fpc/etc/fpc.cfg"
  cat >> "$TC/fpc/etc/fpc.cfg" <<EOF

# --- KaM Remake mac toolchain additions ---
# macOS SDK for the linker (libSystem, frameworks)
-XR$SDK
-Fl$SDK/usr/lib
EOF
fi

# --- 3. env.sh ---
cat > "$TC/env.sh" <<EOF
# source this file: . "$TC/env.sh"
export KAM_TOOLCHAIN="$TC"
export PATH="$TC/fpc/bin:$TC/lazarus:\$PATH"
export PPC_CONFIG_PATH="$TC/fpc/etc"
export FPCDIR="$TC/fpc/lib/fpc/$FPCVER/source"
export SDKROOT="$SDK"
EOF
# FPC sources are needed by Lazarus (codetools) – point FPCDIR at the git checkout
sed -i '' "s|^export FPCDIR=.*|export FPCDIR=\"$TC/src/fpc\"|" "$TC/env.sh"
# shellcheck disable=SC1091
. "$TC/env.sh"

# --- 4. Lazarus: lazbuild (LCL for cocoa is compiled by lazbuild on first use) ---
if [ ! -x "$TC/lazarus/lazbuild" ]; then
  [ -e "$TC/lazarus" ] || ln -s "$TC/src/lazarus" "$TC/lazarus"
  echo "== Building lazbuild (log: $TC/logs/lazbuild.log)"
  "$MAKE_BIN" -C "$TC/src/lazarus" lazbuild FPC="$TC/fpc/bin/fpc" LCL_PLATFORM=cocoa OPT="-XR$SDK" > "$TC/logs/lazbuild.log" 2>&1 \
    || { tail -40 "$TC/logs/lazbuild.log"; exit 1; }
fi
# Lazarus config dir local to the toolchain (keeps ~/.lazarus untouched)
mkdir -p "$TC/lazconfig"
cat > "$TC/lazconfig/environmentoptions.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<CONFIG>
  <EnvironmentOptions>
    <Version Value="110" Lazarus="4.8"/>
    <LazarusDirectory Value="$TC/lazarus/"/>
    <CompilerFilename Value="$TC/fpc/bin/fpc"/>
    <FPCSourceDirectory Value="$TC/src/fpc/"/>
  </EnvironmentOptions>
</CONFIG>
EOF
grep -q LAZBUILD_OPTS "$TC/env.sh" || echo "export LAZBUILD_OPTS=\"--pcp=$TC/lazconfig --ws=cocoa --os=darwin --cpu=aarch64\"" >> "$TC/env.sh"

# --- 5. Audio libraries (native arm64 via Homebrew, small) + minimp3 header (CC0) ---
# OpenAL Soft: sound effects + music output; libogg/libvorbis: OGG decoding; minimp3: MP3 music decoding
for f in openal-soft libogg libvorbis; do
  brew list --formula "$f" >/dev/null 2>&1 || brew install "$f"
done
MINIMP3_COMMIT=ea99364f61c14656440e8d77e9c233ccf3124633 # same as the Android port
if [ ! -f "$TC/src/minimp3/minimp3_ex.h" ]; then
  rm -rf "$TC/src/minimp3"
  git clone -q https://github.com/lieff/minimp3.git "$TC/src/minimp3"
  git -C "$TC/src/minimp3" checkout -q "$MINIMP3_COMMIT"
fi

echo
echo "OK. Toolchain ready:"
"$TC/fpc/bin/fpc" -iV
"$TC/lazarus/lazbuild" --version
echo "Use:  . \"$TC/env.sh\""

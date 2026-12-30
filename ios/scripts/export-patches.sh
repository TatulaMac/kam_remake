#!/bin/bash
# Exports all iOS source changes as patches:
#   patches/kam_remake/   - (git-ignored, engine changes only) branch ios-arm64 on top of the macOS branch (origin/macos-arm64)
#   patches/pascalscript/ - submodule branch ios-arm64 on top of upstream ce8590d
set -euo pipefail
. "$(dirname "$0")/common.sh"
R="$REPO"
rm -rf "$PROJ/patches/kam_remake" "$PROJ/patches/pascalscript"
git -C "$R" format-patch -q origin/macos-arm64..ios-arm64 -o "$PROJ/patches/kam_remake" -- . ':!ios' ':!README.md'
git -C "$R/src/ext/pascalscript_submodule" format-patch -q ce8590d..ios-arm64 -o "$PROJ/patches/pascalscript"
ls "$PROJ/patches/kam_remake" "$PROJ/patches/pascalscript"

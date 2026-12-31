#!/bin/bash
# bundle.sh – packs the built game into "dist/KaM Remake.app" (arm64, ad-hoc signed).
#
# Usage:  scripts/bundle.sh            (runs scripts/build.sh first)
#         scripts/bundle.sh nobuild    (only packs the existing build)
#
# The .app contains NO game data. On first start the game asks for the KaM Remake game folder
# (native folder dialog) and remembers it in ~/Library/Application Support/KaM Remake/GameDir.txt.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Layout: <project>/src/kam_remake (local working folder) or <repo>/macos/scripts (git checkout)
if [ -d "$ROOT/src/kam_remake" ]; then SRC="$ROOT/src/kam_remake"; else SRC="$(cd "$ROOT/.." && pwd)"; fi
BUILD="$SRC/build/macos"
APP="$ROOT/dist/KaM Remake.app"
EXE_NAME="KaM_Remake"

if [ "${1:-}" != "nobuild" ]; then
  "$ROOT/scripts/build.sh"
fi
[ -x "$BUILD/$EXE_NAME" ] || { echo "ERROR: $BUILD/$EXE_NAME not found – run scripts/build.sh"; exit 1; }
if git -C "$SRC" diff --quiet KaM_Remake.lpr; then :; else
  echo "WARNING: KaM_Remake.lpr has local (debug?) changes – they are part of this build."
fi

REV="r$(grep -oE "[0-9]+" "$SRC/KM_Revision.inc" | head -1)"
echo "== Packing $APP ($REV)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources"

# Executable
cp "$BUILD/$EXE_NAME" "$APP/Contents/MacOS/$EXE_NAME"
# Remove the debug map: it holds the absolute paths (incl. the user name) of the Mac the game was built on.
# The unstripped executable stays in build/macos (keep it to symbolize crash reports with atos).
strip -S "$APP/Contents/MacOS/$EXE_NAME" 2>/dev/null

# Libraries: copy real files (not symlinks); ids are already @rpath/<name>,
# executable has LC_RPATH @executable_path/../Frameworks
for f in "$BUILD"/lib/*.dylib; do
  [ -L "$f" ] && continue
  cp "$f" "$APP/Contents/Frameworks/"
done

# Optional AI engine for "Upscaled textures" (Real-ESRGAN ncnn Vulkan, MIT) -> Contents/Resources/realesrgan
"$ROOT/scripts/fetch-realesrgan.sh"
cp -R "$ROOT/vendor/realesrgan" "$APP/Contents/Resources/realesrgan"

# Icon (256 px source -> .icns)
ICONSET="$(mktemp -d)/KaMRemake.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -s format png -z $s $s "$SRC/KaM_Remake_Icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -s format png -z $d $d "$SRC/KaM_Remake_Icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/KaMRemake.icns"
rm -rf "$(dirname "$ICONSET")"

# Minimum macOS = the Homebrew dylibs' deployment target
MINOS="$(otool -l "$APP/Contents/Frameworks/libopenal.1.dylib" | awk '/minos/ {print $2; exit}')"
MINOS="${MINOS:-11.0}"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>KaM Remake</string>
  <key>CFBundleDisplayName</key><string>KaM Remake</string>
  <key>CFBundleIdentifier</key><string>com.kamremake.mac.local</string>
  <key>CFBundleExecutable</key><string>$EXE_NAME</string>
  <key>CFBundleIconFile</key><string>KaMRemake</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${REV#r}</string>
  <key>CFBundleVersion</key><string>${REV#r}</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>LSMinimumSystemVersion</key><string>$MINOS</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.strategy-games</string>
  <key>LSArchitecturePriority</key><array><string>arm64</string></array>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocalNetworkUsageDescription</key><string>KaM Remake uses the local network for LAN multiplayer games.</string>
</dict>
</plist>
EOF

# Nothing personal may be published: stop when the user name or the source path of this Mac is left anywhere
if LEFT="$(grep -ralF -e "$(id -un)" -e "$SRC" "$APP")"; then
  echo "ERROR: user name or paths of this Mac in:"; echo "$LEFT"; exit 1
fi

# Ad-hoc signing (inside-out), clear quarantine for local testing
for f in "$APP/Contents/Frameworks/"*.dylib; do codesign --force --sign - "$f"; done
codesign --force --sign - "$APP/Contents/Resources/realesrgan/realesrgan-ncnn-vulkan"
codesign --force --sign - "$APP"
xattr -cr "$APP"
codesign --verify --deep --strict "$APP" && echo "== codesign OK"

echo "== Architecture:"
lipo -info "$APP/Contents/MacOS/$EXE_NAME"
for f in "$APP/Contents/Frameworks/"*.dylib "$APP/Contents/Resources/realesrgan/realesrgan-ncnn-vulkan"; do lipo -info "$f"; done
echo "== Done: $APP"
echo "   Run:  open \"$APP\""

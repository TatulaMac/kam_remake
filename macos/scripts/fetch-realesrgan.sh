#!/bin/bash
# fetch-realesrgan.sh – downloads the Real-ESRGAN ncnn Vulkan engine (MIT license,
# https://github.com/xinntao/Real-ESRGAN-ncnn-vulkan) used for the optional "Upscaled textures".
# Result: vendor/realesrgan/{realesrgan-ncnn-vulkan (arm64 only), models/realesr-animevideov3-x2.*, LICENSE.txt}
# Idempotent: does nothing when the engine is already there.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/vendor/realesrgan"
URL="https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.5.0/realesrgan-ncnn-vulkan-20220424-macos.zip"

if [ -x "$OUT/realesrgan-ncnn-vulkan" ] && [ -f "$OUT/models/realesr-animevideov3-x2.bin" ]; then
  echo "== Real-ESRGAN already in $OUT"; exit 0
fi
DL="$(mktemp -d)"
echo "== Downloading Real-ESRGAN ncnn Vulkan (~45 MB): $URL"
curl -fL --retry 3 -o "$DL/engine.zip" "$URL"
mkdir -p "$DL/unzipped"
unzip -q "$DL/engine.zip" -d "$DL/unzipped"
EXE="$(find "$DL/unzipped" -type f -name realesrgan-ncnn-vulkan | head -1)"
MODELS="$(dirname "$EXE")/models"
[ -n "$EXE" ] && [ -f "$MODELS/realesr-animevideov3-x2.bin" ] || { echo "ERROR: unexpected archive content"; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT/models"
lipo "$EXE" -thin arm64 -output "$OUT/realesrgan-ncnn-vulkan" 2>/dev/null || cp "$EXE" "$OUT/realesrgan-ncnn-vulkan"
chmod +x "$OUT/realesrgan-ncnn-vulkan"
cp "$MODELS"/realesr-animevideov3-x2.{bin,param} "$OUT/models/"
cat > "$OUT/LICENSE.txt" <<'LIC'
Real-ESRGAN ncnn Vulkan – https://github.com/xinntao/Real-ESRGAN-ncnn-vulkan
MIT License, Copyright (c) 2021 Xintao Wang. Model: realesr-animevideov3 (x2).
LIC
xattr -cr "$OUT"
rm -rf "$DL"
lipo -info "$OUT/realesrgan-ncnn-vulkan"
echo "== Real-ESRGAN ready in $OUT"

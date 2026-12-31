#!/bin/bash
# Builds the native libraries the engine needs as static arm64 libraries for iOS.
#   scripts/build-deps.sh [device|sim|all] [lib...]     (default: all variants, all libs)
#   libs: gl4es ogg vorbis openal bass
# Result: vendor/ios/<variant>/lib/*.a + vendor/ios/<variant>/include
#   libgl4es.a     - desktop OpenGL 1.x/2.x on OpenGL ES 2 (gl4es, Apple code path: no EGL, no loader;
#                    GLES entry points are taken from OpenGLES.framework)
#   libogg.a, libvorbis.a, libvorbisfile.a
#   libopenal.a    - OpenAL Soft (CoreAudio backend). Not the system OpenAL.framework: the music shim needs
#                    ALC_EXT_thread_local_context and alext.h, which only OpenAL Soft has (same as the macOS build)
#   libbass.a      - BASS API subset (android/native/bass_android.c from the engine repo) on minimp3 + vorbisfile + OpenAL
# Sources are cloned into vendor/src (pinned versions, same as the Android port). Needs cmake + ninja (Homebrew).
set -euo pipefail

. "$(dirname "$0")/common.sh"
ENGINE="$REPO"
SRC="$PROJ/vendor/src"
BUILD="$PROJ/vendor/build"
LOGS="$PROJ/logs"
IOS_MIN="${KAM_IOS_MIN:-26.0}"
MINIMP3="${KAM_MINIMP3:-$TC/src/minimp3}"

GL4ES_COMMIT=a025615bc79ac43ec911dced8fe5b8eb45a0b72d
MINIMP3_COMMIT=ea99364f61c14656440e8d77e9c233ccf3124633
OPENAL_TAG=1.24.3
OGG_TAG=v1.3.5
VORBIS_TAG=v1.3.7

command -v cmake >/dev/null && command -v ninja >/dev/null || { echo "cmake + ninja are required: brew install cmake ninja"; exit 1; }
mkdir -p "$SRC" "$BUILD" "$LOGS"

# ---------- sources ----------
clone_tag() { [ -d "$SRC/$2" ] || git -c advice.detachedHead=false clone -q --depth 1 --branch "$3" "$1" "$SRC/$2"; }
if [ ! -d "$SRC/gl4es" ]; then
  git clone -q https://github.com/ptitSeb/gl4es.git "$SRC/gl4es"
  git -C "$SRC/gl4es" -c advice.detachedHead=false checkout -q "$GL4ES_COMMIT"
fi
# Patches: the Android port's fixes (stipple texture unit; the EGL part is unused with NOEGL) + Mach-O has no aliases
# + gl4es_setMainFBO (the iOS window is an FBO, framebuffer 0 must map to it)
if ! git -C "$SRC/gl4es" diff --quiet; then :; else
  git -C "$SRC/gl4es" apply "$ENGINE/android/toolchain/patches/gl4es-android-host-context.patch"
  git -C "$SRC/gl4es" apply "$PROJ/patches/gl4es-ios-no-alias.patch"
  git -C "$SRC/gl4es" apply "$PROJ/patches/gl4es-ios-main-fbo.patch"
fi
clone_tag https://github.com/xiph/ogg.git libogg "$OGG_TAG"
clone_tag https://github.com/xiph/vorbis.git libvorbis "$VORBIS_TAG"
clone_tag https://github.com/kcat/openal-soft.git openal-soft "$OPENAL_TAG"
if [ ! -f "$MINIMP3/minimp3_ex.h" ]; then
  MINIMP3="$SRC/minimp3"
  [ -d "$MINIMP3" ] || { git clone -q https://github.com/lieff/minimp3.git "$MINIMP3"; git -C "$MINIMP3" -c advice.detachedHead=false checkout -q "$MINIMP3_COMMIT"; }
fi

# ---------- per variant ----------
build_variant() { # $1 = device|sim, then libs
  local v="$1"; shift
  local sysroot out
  if [ "$v" = sim ]; then sysroot=iphonesimulator; else sysroot=iphoneos; fi
  out="$PROJ/vendor/ios/$v"
  mkdir -p "$out/lib" "$out/include"
  local cm=(-Wno-dev -G Ninja -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=$sysroot -DCMAKE_OSX_ARCHITECTURES=arm64
            -DCMAKE_OSX_DEPLOYMENT_TARGET="$IOS_MIN" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$out"
            -DCMAKE_PREFIX_PATH="$out" -DCMAKE_FIND_ROOT_PATH="$out" -DBUILD_SHARED_LIBS=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5)
  # No absolute paths of this Mac in the binaries (__FILE__ in gl4es / OpenAL Soft); quoted: the path may have spaces
  local map="\"-ffile-prefix-map=$PROJ/=\""
  cm+=(-DCMAKE_CXX_FLAGS="$map")
  # cmake_build <name> <source dir> [cmake options...]
  cmake_build() {
    local name="$1" s="$2"; shift 2
    local b="$BUILD/$name-$v" log="$LOGS/deps-$name-$v.log"
    echo "== $v: $name (log: $log)"
    rm -rf "$b"
    { cmake -S "$s" -B "$b" "${cm[@]}" -DCMAKE_C_FLAGS="$map" "$@" && ninja -C "$b"; } > "$log" 2>&1 || { tail -30 "$log"; exit 1; }
  }
  for lib in "$@"; do
    case "$lib" in
      gl4es)
        cmake_build gl4es "$SRC/gl4es" -DSTATICLIB=ON -DNOEGL=ON -DNOX11=ON -DGBM=OFF -DDEFAULT_ES=2 \
          -DCMAKE_C_FLAGS="$map -g -Wno-deprecated-declarations"
        # gl4es writes its library into <source>/lib, not into the build dir
        cp "$SRC/gl4es/lib/libGL.a" "$out/lib/libgl4es.a"
        rm -rf "$out/include/gl4es"; mkdir -p "$out/include/gl4es"
        cp "$SRC/gl4es/include/gl4esinit.h" "$SRC/gl4es/include/gl4eshint.h" "$out/include/gl4es/"
        ;;
      ogg)
        cmake_build ogg "$SRC/libogg" -DINSTALL_DOCS=OFF -DBUILD_TESTING=OFF
        ninja -C "$BUILD/ogg-$v" install >> "$LOGS/deps-ogg-$v.log" 2>&1
        ;;
      vorbis)
        cmake_build vorbis "$SRC/libvorbis" -DOGG_INCLUDE_DIR="$out/include" -DOGG_LIBRARY="$out/lib/libogg.a"
        ninja -C "$BUILD/vorbis-$v" install >> "$LOGS/deps-vorbis-$v.log" 2>&1
        ;;
      openal)
        cmake_build openal "$SRC/openal-soft" -DLIBTYPE=STATIC -DALSOFT_UTILS=OFF -DALSOFT_EXAMPLES=OFF \
          -DALSOFT_TESTS=OFF -DALSOFT_INSTALL_CONFIG=OFF -DALSOFT_INSTALL_HRTF_DATA=OFF \
          -DALSOFT_INSTALL_AMBDEC_PRESETS=OFF -DALSOFT_BACKEND_COREAUDIO=ON -DALSOFT_REQUIRE_COREAUDIO=ON \
          -DALSOFT_BACKEND_SDL2=OFF -DALSOFT_BACKEND_SDL3=OFF -DALSOFT_BACKEND_PORTAUDIO=OFF \
          -DALSOFT_BACKEND_WAVE=OFF -DALSOFT_BACKEND_JACK=OFF -DALSOFT_BACKEND_PIPEWIRE=OFF -DALSOFT_BACKEND_PULSEAUDIO=OFF
        ninja -C "$BUILD/openal-$v" install >> "$LOGS/deps-openal-$v.log" 2>&1
        ;;
      bass)
        echo "== $v: bass (BASS subset shim)"
        local o="$BUILD/bass-$v"; rm -rf "$o"; mkdir -p "$o"
        xcrun --sdk $sysroot clang -target arm64-apple-ios"$IOS_MIN"$( [ "$v" = sim ] && echo -simulator ) \
          -ffile-prefix-map="$REPO/=" -O2 -g -Wall -Wno-unused-function -I"$MINIMP3" -I"$out/include" \
          -c "$ENGINE/android/native/bass_android.c" -o "$o/bass_android.o" > "$LOGS/deps-bass-$v.log" 2>&1 \
          || { cat "$LOGS/deps-bass-$v.log"; exit 1; }
        rm -f "$out/lib/libbass.a"
        libtool -static -o "$out/lib/libbass.a" "$o/bass_android.o"
        ;;
      *) echo "unknown lib: $lib"; exit 1 ;;
    esac
  done
}

VARIANTS=(device sim)
case "${1:-all}" in device|sim) VARIANTS=("$1"); shift ;; all) [ $# -gt 0 ] && shift ;; esac
LIBS=("$@"); [ ${#LIBS[@]} -gt 0 ] || LIBS=(gl4es ogg vorbis openal bass)
for v in "${VARIANTS[@]}"; do build_variant "$v" "${LIBS[@]}"; done

for v in "${VARIANTS[@]}"; do
  echo "== $v: $(cd "$PROJ/vendor/ios/$v/lib" && ls *.a | tr '\n' ' ')"
done

#!/usr/bin/env bash
# Build the re3 engine for one macOS architecture.
#   usage: scripts/build.sh <x86_64|arm64>
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${SRC_DIR:-$ROOT/.deps/re3}"
ARCH="${1:-$(uname -m)}"
BUILD="$ROOT/build/$ARCH"

command -v brew >/dev/null || { echo "Homebrew is required" >&2; exit 1; }
BREW="${BREW_PREFIX:-$(brew --prefix)}"

GLFW_P="$(brew --prefix glfw 2>/dev/null || echo "$BREW")"
OAL_P="$(brew --prefix openal-soft 2>/dev/null || echo "$BREW")"
MPG_P="$(brew --prefix mpg123 2>/dev/null || echo "$BREW")"

export PKG_CONFIG_PATH="$BREW/lib/pkgconfig:$MPG_P/lib/pkgconfig:$OAL_P/lib/pkgconfig:${PKG_CONFIG_PATH:-}"

echo ">> configuring re3 ($ARCH) from $SRC"
cmake -S "$SRC" -B "$BUILD" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES="$ARCH" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0 \
  -DCMAKE_PREFIX_PATH="$BREW;$GLFW_P;$OAL_P;$MPG_P" \
  -DOPENAL_INCLUDE_DIR="$OAL_P/include" \
  -DOPENAL_LIBRARY="$OAL_P/lib/libopenal.dylib" \
  -Dmpg123_DIR="$MPG_P" \
  -DRE3_AUDIO=OAL \
  -DRE3_VENDORED_LIBRW=ON \
  -DLIBRW_PLATFORM=GL3 \
  -DLIBRW_GL3_GFXLIB=GLFW \
  -DLIBRW_INSTALL=OFF \
  -DLIBRW_TOOLS=OFF \
  -DCMAKE_C_FLAGS="-DGL_SILENCE_DEPRECATION" \
  -DCMAKE_CXX_FLAGS="-DGL_SILENCE_DEPRECATION" \
  -DCMAKE_EXE_LINKER_FLAGS="-framework OpenGL -framework Cocoa -framework IOKit -framework CoreVideo -framework CoreFoundation"

echo ">> building"
cmake --build "$BUILD" -j"$(sysctl -n hw.ncpu)"

BIN="$BUILD/src/re3"
[ -f "$BIN" ] || { echo "!! expected $BIN not produced" >&2; exit 1; }
echo ">> built $BIN ($(file -b "$BIN"))"

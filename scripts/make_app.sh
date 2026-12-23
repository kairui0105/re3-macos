#!/usr/bin/env bash
# Wrap a universal re3 binary into a double-clickable "GTA III.app" and zip it.
#   usage: scripts/make_app.sh <path-to-universal-re3-binary> <output-dir>
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${1:?universal binary required}"
OUT="${2:-$ROOT/dist}"
PKG="$OUT/GTA-III-re3-macos-universal"
APP="$PKG/GTA III.app"
SRC="${SRC_DIR:-$ROOT/.deps/re3}"

rm -rf "$PKG"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/game"

cp "$BIN" "$APP/Contents/MacOS/re3-bin"

# Launcher: chdir into the game directory before starting the engine, because
# re3 resolves models/ audio/ data/ relative to the current directory.
cat > "$APP/Contents/MacOS/re3" <<'LAUNCHER'
#!/bin/bash
HERE="$(cd "$(dirname "$0")" && pwd)"
CONTENTS="$(dirname "$HERE")"
GAME="${RE3_GAME_DIR:-$CONTENTS/Resources/game}"
if [ ! -d "$GAME" ] || [ -z "$(ls -A "$GAME" 2>/dev/null)" ]; then
  for d in "$HOME/GTA3" "$HOME/Documents/GTA3" "$HOME/Documents/GTA III"; do
    if [ -d "$d" ]; then GAME="$d"; break; fi
  done
fi
if [ ! -d "$GAME" ]; then
  osascript -e 'display alert "未找到 GTA III 游戏文件" message "请把 GTA III 游戏文件复制到：\nGTA III.app/Contents/Resources/game/\n或放到 ~/GTA3"' >/dev/null 2>&1
  exit 1
fi
cd "$GAME" || exit 1
exec "$HERE/re3-bin" "$@"
LAUNCHER
chmod +x "$APP/Contents/MacOS/re3" "$APP/Contents/MacOS/re3-bin"

# Engine-supplied default assets (gamecontrollerdb.txt, default TEXT/data).
if [ -d "$SRC/gamefiles" ]; then
  cp -R "$SRC/gamefiles/." "$APP/Contents/Resources/game/" 2>/dev/null || true
fi

cp "$ROOT/scripts/Info.plist" "$APP/Contents/Info.plist"

# Ad-hoc signature so the bundle is internally consistent.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || \
  echo "warning: ad-hoc codesign failed (app will still run after removing quarantine)"

# Fallback terminal launcher next to the app.
cat > "$PKG/运行 GTA III.command" <<'CMD'
#!/bin/bash
cd "$(dirname "$0")"
exec "./GTA III.app/Contents/MacOS/re3" "$@"
CMD
chmod +x "$PKG/运行 GTA III.command"

rm -f "$OUT/GTA-III-re3-macos-universal.zip"
ditto -c -k --keepParent "$PKG" "$OUT/GTA-III-re3-macos-universal.zip"

echo ">> app: $APP"
echo ">> zip: $OUT/GTA-III-re3-macos-universal.zip"

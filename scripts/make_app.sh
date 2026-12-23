#!/usr/bin/env bash
# Wrap a re3 binary into a double-clickable "GTA III.app" and zip it.
#   usage: scripts/make_app.sh <re3-binary> <output-dir>
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${1:?re3 binary required}"
OUT="${2:-$ROOT/dist}"
NAME="${PKG_NAME:-GTA-III-re3-macos-universal}"
PKG="$OUT/$NAME"
APP="$PKG/GTA III.app"
SRC="${SRC_DIR:-$ROOT/.deps/re3}"

rm -rf "$PKG"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/gamefiles"

cp "$BIN" "$APP/Contents/MacOS/re3-bin"

# Launcher: show a native folder picker, require a valid GTA III directory,
# remember the choice, then chdir there before starting the engine
# (re3 resolves models/ audio/ data/ relative to the current directory).
cat > "$APP/Contents/MacOS/re3" <<'LAUNCHER'
#!/bin/bash
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
CONTENTS="$(dirname "$HERE")"
BIN="$HERE/re3-bin"
SUPPORT="$HOME/Library/Application Support/GTA III (re3)"
CFG="$SUPPORT/gamepath.txt"
mkdir -p "$SUPPORT"

is_game_dir() {
  [ -n "${1:-}" ] && [ -d "$1" ] || return 1
  [ -d "$1/models" ] || [ -d "$1/audio" ] || [ -d "$1/data" ] || [ -f "$1/models/gta3.img" ]
}

GAME="${RE3_GAME_DIR:-}"
if ! is_game_dir "$GAME"; then
  GAME=""
  [ -f "$CFG" ] && GAME="$(cat "$CFG" 2>/dev/null)"
fi

if ! is_game_dir "$GAME"; then
  while true; do
    GAME="$(osascript <<'AS' 2>/dev/null
try
  set f to choose folder with prompt "请选择 GTA III 游戏文件夹（应包含 models、audio、data、anim 等）"
  return POSIX path of f
on error
  return ""
end try
AS
)"
    [ -z "$GAME" ] && exit 0
    GAME="${GAME%/}"
    if is_game_dir "$GAME"; then
      printf '%s\n' "$GAME" > "$CFG"
      break
    fi
    osascript -e 'display alert "目录不正确" message "所选文件夹里没有 models / audio / data 等 GTA III 文件，请重新选择。" as warning' >/dev/null 2>&1
  done
fi

# Drop engine-supplied defaults (gamecontrollerdb.txt, default TEXT/data) into
# the game folder without overwriting the user's own files.
GAMEFILES="$CONTENTS/Resources/gamefiles"
if [ -d "$GAMEFILES" ]; then
  cp -Rn "$GAMEFILES/." "$GAME/" 2>/dev/null || true
fi

cd "$GAME" || exit 1
exec "$BIN" "$@"
LAUNCHER
chmod +x "$APP/Contents/MacOS/re3" "$APP/Contents/MacOS/re3-bin"

# Engine-supplied default assets.
if [ -d "$SRC/gamefiles" ]; then
  cp -R "$SRC/gamefiles/." "$APP/Contents/Resources/gamefiles/" 2>/dev/null || true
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

# Force the folder picker again on the next launch.
cat > "$PKG/重新选择游戏文件夹.command" <<'CMD'
#!/bin/bash
rm -f "$HOME/Library/Application Support/GTA III (re3)/gamepath.txt"
cd "$(dirname "$0")"
exec "./GTA III.app/Contents/MacOS/re3"
CMD
chmod +x "$PKG/重新选择游戏文件夹.command"

rm -f "$OUT/$NAME.zip"
ditto -c -k --keepParent "$PKG" "$OUT/$NAME.zip"

echo ">> app: $APP"
echo ">> zip: $OUT/$NAME.zip"

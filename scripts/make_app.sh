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

# Launcher: native folder picker, strict validation (must contain models/gta3.img
# or models/peds.txd), remembers the choice, then chdir there and start re3.
cat > "$APP/Contents/MacOS/re3" <<'LAUNCHER'
#!/bin/bash
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
CONTENTS="$(dirname "$HERE")"
BIN="$HERE/re3-bin"
SUPPORT="$HOME/Library/Application Support/GTA III (re3)"
CFG="$SUPPORT/gamepath.txt"
LOG="$SUPPORT/launcher.log"
mkdir -p "$SUPPORT"
: > "$LOG"

ci_path() {
  # case-insensitive lookup of an entry inside a directory
  _d="$1"; _n="$2"
  if [ -e "$_d/$_n" ]; then printf '%s\n' "$_d/$_n"; return 0; fi
  _p="$(/bin/ls -1 "$_d" 2>/dev/null | grep -i -x "$_n" | head -n 1)"
  if [ -n "$_p" ]; then printf '%s\n' "$_d/$_p"; return 0; fi
  return 1
}

models_dir() {
  if [ -d "$1/models" ]; then printf '%s\n' "$1/models"; return 0; fi
  _p="$(/bin/ls -1 "$1" 2>/dev/null | grep -i -x "models" | head -n 1)"
  if [ -n "$_p" ] && [ -d "$1/$_p" ]; then printf '%s\n' "$1/$_p"; return 0; fi
  return 1
}

is_game_dir() {
  [ -n "${1:-}" ] && [ -d "$1" ] || return 1
  _m="$(models_dir "$1")" || return 1
  ci_path "$_m" "gta3.img" >/dev/null 2>&1 || return 1
  ci_path "$_m" "fonts.txd" >/dev/null 2>&1 || return 1
  return 0
}

# Accept a parent folder that contains exactly one valid game subfolder.
resolve_game() {
  [ -n "${1:-}" ] && [ -d "$1" ] || return 1
  if is_game_dir "$1"; then printf '%s\n' "$1"; return 0; fi
  for _sub in "$1"/*/; do
    [ -d "$_sub" ] || continue
    _sub="${_sub%/}"
    if is_game_dir "$_sub"; then printf '%s\n' "$_sub"; return 0; fi
  done
  return 1
}

GAME=""
if [ -n "${RE3_GAME_DIR:-}" ]; then
  GAME="$(resolve_game "$RE3_GAME_DIR" 2>/dev/null)" || GAME=""
fi
if [ -z "$GAME" ] && [ -f "$CFG" ]; then
  GAME="$(resolve_game "$(cat "$CFG" 2>/dev/null)" 2>/dev/null)" || GAME=""
fi

while [ -z "$GAME" ]; do
  SEL="$(osascript <<'AS' 2>/dev/null
try
  set f to choose folder with prompt "请选择 GTA III 游戏文件夹（必须包含 models/gta3.img、audio、data 等）"
  return POSIX path of f
on error
  return ""
end try
AS
)"
  [ -z "$SEL" ] && exit 0
  SEL="${SEL%/}"
  GAME="$(resolve_game "$SEL" 2>/dev/null)" || GAME=""
  if [ -z "$GAME" ]; then
    echo "[launcher] INVALID: $SEL" | tee -a "$LOG"
    echo "[launcher] 未找到 models/gta3.img 或 models/fonts.txd，游戏文件可能不完整。" | tee -a "$LOG"
    osascript -e 'display alert "GTA III 游戏文件不完整" message "所选目录里缺少 models/gta3.img 或 models/fonts.txd。\n请选择完整解压后的 GTA III PC 版游戏根目录（里面能看到 models、audio、data 文件夹，且 models 内包含 gta3.img 与 fonts.txd）。" as warning' >/dev/null 2>&1
  fi
done

printf '%s\n' "$GAME" > "$CFG"
echo "[launcher] game dir: $GAME" | tee -a "$LOG"

# Drop engine-supplied defaults without overwriting the user's own files.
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

codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || \
  echo "warning: ad-hoc codesign failed (app will still run after removing quarantine)"

cat > "$PKG/运行 GTA III.command" <<'CMD'
#!/bin/bash
cd "$(dirname "$0")"
exec "./GTA III.app/Contents/MacOS/re3" "$@"
CMD
chmod +x "$PKG/运行 GTA III.command"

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

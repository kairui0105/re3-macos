#!/usr/bin/env bash
# Fetch the re3 (GTA III) source tree and its pinned librw submodule.
# The source is intentionally NOT vendored into this repo (it is a fan
# re-implementation of GTA III and has been subject to DMCA takedowns).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${DEST:-$ROOT/.deps}"
RE3_PIN="a4412e8d636175670017b4aba5874bb3dc1c48a5"
RE3_DIR="$DEST/re3"

mkdir -p "$DEST"

if [ ! -d "$RE3_DIR/.git" ]; then
  ok=0
  for url in \
    "https://gitee.com/wizstriver1/re3.git" \
    "https://gitee.com/richard99/re3-gta3-fps-cpp.git"; do
    echo ">> cloning $url"
    rm -rf "$RE3_DIR"
    if git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 \
         clone --depth 1 "$url" "$RE3_DIR"; then
      ok=1
      break
    fi
  done
  [ "$ok" = 1 ] || { echo "!! could not clone re3 from any mirror" >&2; exit 1; }
fi

cd "$RE3_DIR"
# Prefer the pinned revision when reachable, otherwise use the mirror HEAD.
if ! git cat-file -e "${RE3_PIN}^{commit}" 2>/dev/null; then
  git fetch --depth 1 origin "$RE3_PIN" 2>/dev/null || true
fi
git -c advice.detachedHead=false checkout "$RE3_PIN" 2>/dev/null || true

echo ">> re3 at $(git rev-parse --short HEAD)"
echo ">> initialising librw submodule (pinned by the re3 tree)"
git submodule sync --recursive
git submodule update --init --depth 1 vendor/librw
( cd vendor/librw && echo ">> librw at $(git rev-parse --short HEAD)" )

# Apply local portability patches (e.g. macOS windowed-mode fallback).
for p in "$ROOT"/patches/*.patch; do
  [ -e "$p" ] || continue
  if git apply --check "$p" 2>/dev/null; then
    git apply "$p"
    echo ">> applied $(basename "$p")"
  else
    echo ">> skipped $(basename "$p") (already applied or conflicting)"
  fi
done

# Patches that live inside the librw submodule.
for p in "$ROOT"/patches/librw/*.patch; do
  [ -e "$p" ] || continue
  if git -C vendor/librw apply --check "$p" 2>/dev/null; then
    git -C vendor/librw apply "$p"
    echo ">> applied librw/$(basename "$p")"
  else
    echo ">> skipped librw/$(basename "$p") (already applied or conflicting)"
  fi
done


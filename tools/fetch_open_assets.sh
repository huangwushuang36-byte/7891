#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Kenney Space Kit — CC0 3D spacecraft, astronaut and modular space props.
DEST="$ROOT/assets/models/kenney-spacekit"
COUNT=0
if [[ -d "$DEST" ]]; then
  COUNT="$(find "$DEST" -maxdepth 1 -type f -name '*.glb' | wc -l | tr -d ' ')"
fi
if [[ "$COUNT" -lt 150 ]]; then
  git clone --depth 1 --filter=blob:none --sparse https://github.com/lampe-games/godot-open-rts.git "$TMP/open-rts"
  git -C "$TMP/open-rts" sparse-checkout set assets/models/kenney-spacekit
  mkdir -p "$DEST"
  cp "$TMP/open-rts"/assets/models/kenney-spacekit/*.glb "$DEST/"
  cp "$TMP/open-rts"/assets/models/kenney-spacekit/*.glb.import "$DEST/" 2>/dev/null || true
  COUNT="$(find "$DEST" -maxdepth 1 -type f -name '*.glb' | wc -l | tr -d ' ')"
fi
if [[ "$COUNT" -lt 150 ]]; then
  echo "Expected at least 150 Kenney GLB models, found $COUNT" >&2
  exit 1
fi
echo "Kenney Space Kit: $COUNT GLB models."

# Quaternius model library — 1,545 GLB files (~190 MB). The upstream
# LICENSES.md maps each model pack to its official CC0-1.0 source page.
# Only model files and the license inventory are copied, never viewer code.
QUAT_DEST="$ROOT/assets/models/quaternius-library"
QUAT_COUNT=0
if [[ -d "$QUAT_DEST" ]]; then
  QUAT_COUNT="$(find "$QUAT_DEST" -type f -iname '*.glb' | wc -l | tr -d ' ')"
fi
if [[ "$QUAT_COUNT" -lt 1500 ]]; then
  git clone --depth 1 --filter=blob:none --sparse https://github.com/trebeljahr/quaternius-showcase.git "$TMP/quaternius"
  git -C "$TMP/quaternius" sparse-checkout set --no-cone "public/glb/**" LICENSES.md
  mkdir -p "$QUAT_DEST"
  cp -a "$TMP/quaternius/public/glb/." "$QUAT_DEST/"
  cp "$TMP/quaternius/LICENSES.md" "$QUAT_DEST/LICENSES.md"
  QUAT_COUNT="$(find "$QUAT_DEST" -type f -iname '*.glb' | wc -l | tr -d ' ')"
fi
QUAT_BYTES="$(du -sb "$QUAT_DEST" | cut -f1)"
if [[ "$QUAT_COUNT" -lt 1500 || "$QUAT_BYTES" -lt 180000000 ]]; then
  echo "Expected 1,500+ Quaternius GLB files and 180 MB; found $QUAT_COUNT files / $QUAT_BYTES bytes" >&2
  exit 1
fi
echo "Quaternius library: $QUAT_COUNT CC0 GLB models ($QUAT_BYTES bytes)."

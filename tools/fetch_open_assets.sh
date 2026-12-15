#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/assets/models/kenney-spacekit"
COUNT=0
if [[ -d "$DEST" ]]; then
  COUNT="$(find "$DEST" -maxdepth 1 -type f -name '*.glb' | wc -l | tr -d ' ')"
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
if [[ "$COUNT" -lt 150 ]]; then
  git clone --depth 1 --filter=blob:none --sparse https://github.com/lampe-games/godot-open-rts.git "$TMP/open-rts"
  git -C "$TMP/open-rts" sparse-checkout set assets/models/kenney-spacekit
  mkdir -p "$DEST"
  cp "$TMP/open-rts"/assets/models/kenney-spacekit/*.glb "$DEST/"
  COUNT="$(find "$DEST" -maxdepth 1 -type f -name '*.glb' | wc -l | tr -d ' ')"
fi
if [[ "$COUNT" -lt 150 ]]; then
  echo "Expected at least 150 Kenney GLB models, found $COUNT" >&2
  exit 1
fi
echo "Imported $COUNT Kenney Space Kit GLB models."

QUAT_DEST="$ROOT/assets/models/quaternius-ultimate-space-kit"
QUAT_COUNT=0
if [[ -d "$QUAT_DEST" ]]; then
  QUAT_COUNT="$(find "$QUAT_DEST" -type f -iname '*.glb' | wc -l | tr -d ' ')"
fi
if [[ "$QUAT_COUNT" -lt 80 ]]; then
  curl -fL --retry 3 --retry-delay 2 \
    "https://opengameart.org/sites/default/files/ultimate_space_kit-glb.zip" \
    -o "$TMP/ultimate_space_kit-glb.zip"
  mkdir -p "$QUAT_DEST"
  unzip -q -o "$TMP/ultimate_space_kit-glb.zip" -d "$QUAT_DEST"
  QUAT_COUNT="$(find "$QUAT_DEST" -type f -iname '*.glb' | wc -l | tr -d ' ')"
fi
if [[ "$QUAT_COUNT" -lt 80 ]]; then
  echo "Expected at least 80 Quaternius GLB models, found $QUAT_COUNT" >&2
  exit 1
fi
echo "Imported $QUAT_COUNT Quaternius Ultimate Space Kit GLB models."

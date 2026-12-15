#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/assets/models/kenney-spacekit"
COUNT=0
if [[ -d "$DEST" ]]; then
  COUNT="$(find "$DEST" -maxdepth 1 -type f -name '*.glb' | wc -l | tr -d ' ')"
fi
if [[ "$COUNT" -ge 150 ]]; then
  echo "Kenney Space Kit already present ($COUNT GLB files)."
  exit 0
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
git clone --depth 1 --filter=blob:none --sparse https://github.com/lampe-games/godot-open-rts.git "$TMP/open-rts"
git -C "$TMP/open-rts" sparse-checkout set assets/models/kenney-spacekit
mkdir -p "$DEST"
cp "$TMP/open-rts"/assets/models/kenney-spacekit/*.glb "$DEST/"
COUNT="$(find "$DEST" -maxdepth 1 -type f -name '*.glb' | wc -l | tr -d ' ')"
if [[ "$COUNT" -lt 150 ]]; then
  echo "Expected at least 150 GLB models, found $COUNT" >&2
  exit 1
fi
echo "Imported $COUNT Kenney Space Kit GLB models."

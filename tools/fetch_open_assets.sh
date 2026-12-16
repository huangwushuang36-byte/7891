#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Kenney Space Kit (CC0): retain the full modular 3D space kit already used by the game.
KENNEY_DEST="$ROOT/assets/models/kenney-spacekit"
KENNEY_COUNT=0
if [[ -d "$KENNEY_DEST" ]]; then
  KENNEY_COUNT="$(find "$KENNEY_DEST" -maxdepth 1 -type f -name '*.glb' | wc -l | tr -d ' ')"
fi
if [[ "$KENNEY_COUNT" -lt 150 ]]; then
  git clone --depth 1 --filter=blob:none --sparse https://github.com/lampe-games/godot-open-rts.git "$TMP/open-rts"
  git -C "$TMP/open-rts" sparse-checkout set assets/models/kenney-spacekit
  mkdir -p "$KENNEY_DEST"
  cp "$TMP/open-rts"/assets/models/kenney-spacekit/*.glb "$KENNEY_DEST/"
fi
KENNEY_COUNT="$(find "$KENNEY_DEST" -maxdepth 1 -type f -name '*.glb' | wc -l | tr -d ' ')"
if [[ "$KENNEY_COUNT" -lt 150 ]]; then
  echo "Expected 150+ Kenney models, found $KENNEY_COUNT" >&2
  exit 1
fi
echo "Kenney Space Kit: $KENNEY_COUNT GLBs."

# Selective 3,309-asset CC0 library. Pull only the 32 distinct unit bodies, 32 distinct
# weapons, and actual scenery pieces used by the seven large battle theaters.
LIB_DEST="$ROOT/assets/models/shooter-library"
mkdir -p "$LIB_DEST"
ATTR_URL="https://raw.githubusercontent.com/Touhid-HZ/shooter-asset-library/main"
curl -fLsS --retry 3 "$ATTR_URL/ATTRIBUTION.md" -o "$LIB_DEST/ATTRIBUTION.md"
curl -fLsS --retry 3 "$ATTR_URL/LICENSE" -o "$LIB_DEST/LIBRARY_LICENSE.txt"
python3 - "$ROOT/scripts/unit.gd" "$TMP/catalog_paths.txt" <<'PY'
from pathlib import Path
import re, sys
source = Path(sys.argv[1]).read_text(encoding="utf-8")
models = re.search(r"const UNIT_MODEL_CATALOG := \{(.*?)\n\}", source, re.S)
weapons = re.search(r"const UNIT_WEAPON_CATALOG := \{(.*?)\n\}", source, re.S)
if not models or not weapons:
    raise SystemExit("unit model/weapon catalog missing")
paths = set(re.findall(r'"path": "res://assets/models/shooter-library/([^\"]+\.glb)"', models.group(1)))
weapon_names = set(re.findall(r'"[A-Z_]+": "([^\"]+\.glb)"', weapons.group(1)))
paths.update("weapons/" + name for name in weapon_names)
if len(paths.intersection(set(re.findall(r'"path": "res://assets/models/shooter-library/([^\"]+\.glb)"', models.group(1))))) != 29:
    # Three mech archetypes are sourced from the separate animated mech pack.
    raise SystemExit("Expected 29 unique Shooter Asset Library unit bodies")
if len(weapon_names) != 32:
    raise SystemExit(f"Expected 32 unique weapons, got {len(weapon_names)}")
# Actual GLB scenery from the CC0 library, each file is used in the theater generator.
scenery = {
  "buildings": [
    "k-city-commercial-building-a.glb", "k-city-commercial-building-b.glb", "k-city-commercial-building-c.glb",
    "k-city-commercial-building-d.glb", "k-city-commercial-building-e.glb", "k-city-commercial-building-f.glb",
    "k-city-commercial-building-g.glb", "k-city-commercial-building-h.glb",
    "k-city-commercial-building-skyscraper-a.glb", "k-city-commercial-building-skyscraper-b.glb",
    "k-city-commercial-building-skyscraper-c.glb", "k-city-commercial-building-skyscraper-d.glb",
    "k-city-commercial-building-skyscraper-e.glb",
    "k-city-industrial-building-a.glb", "k-city-industrial-building-b.glb", "k-city-industrial-building-c.glb",
    "k-city-industrial-building-d.glb", "k-city-industrial-building-e.glb", "k-city-industrial-building-g.glb",
    "k-city-industrial-building-i.glb", "k-city-industrial-building-k.glb", "k-city-industrial-building-m.glb",
    "k-city-industrial-building-n.glb", "k-city-industrial-building-o.glb", "k-city-industrial-building-p.glb",
    "k-city-industrial-building-r.glb", "k-city-industrial-building-s.glb", "k-city-industrial-building-t.glb",
    "k-city-industrial-detail-tank.glb", "k-city-roads-road-bridge.glb", "k-factory-crane.glb"
  ],
  "sci-fi": [
    "k-modular-space-gate.glb", "k-modular-space-room-large.glb", "k-modular-space-room-large-variation.glb",
    "k-modular-space-corridor-wide.glb", "k-modular-space-stairs-wide.glb", "k-space-gate-complex.glb"
  ],
  "nature": [
    "k-nature-rock-largea.glb", "k-nature-rock-largec.glb", "k-nature-rock-largee.glb",
    "k-nature-cliff-large-rock.glb", "k-nature-cliff-steps-rock.glb", "k-nature-cliff-large-stone.glb",
    "k-nature-cliff-steps-stone.glb", "k-nature-tree-pinedefaulta.glb", "k-nature-tree-pineroundb.glb",
    "k-nature-tree-oak.glb"
  ]
}
for category, names in scenery.items():
    paths.update(f"{category}/{name}" for name in names)
Path(sys.argv[2]).write_text("\n".join(sorted(paths)) + "\n", encoding="utf-8")
print(f"Selective shooter library manifest: {len(paths)} GLBs")
PY
while IFS= read -r rel; do
  [[ -n "$rel" ]] || continue
  mkdir -p "$LIB_DEST/$(dirname "$rel")"
  out="$LIB_DEST/$rel"
  if [[ ! -s "$out" ]]; then
    curl -fLsS --retry 3 "$ATTR_URL/assets/$rel" -o "$out"
  fi
  size="$(wc -c < "$out")"
  if [[ "$size" -lt 1024 ]]; then
    echo "Invalid GLB download: $rel ($size bytes)" >&2
    exit 1
  fi
done < "$TMP/catalog_paths.txt"
LIB_COUNT="$(find "$LIB_DEST" -type f -iname '*.glb' | wc -l | tr -d ' ')"
echo "Selected Shooter Asset Library: $LIB_COUNT GLBs."

# Only the four animated Quaternius mechs required by Haodongshen fusion; do not pull
# the previous 1,545-model / 190 MB library or its Draco-only showcase props.
MECH_DEST="$ROOT/assets/models/quaternius-runtime/mech_pack"
if [[ ! -s "$MECH_DEST/George.glb" || ! -s "$MECH_DEST/Leela.glb" || ! -s "$MECH_DEST/Mike.glb" || ! -s "$MECH_DEST/Stan.glb" ]]; then
  git clone --depth 1 --filter=blob:none --sparse https://github.com/trebeljahr/quaternius-showcase.git "$TMP/quaternius"
  git -C "$TMP/quaternius" sparse-checkout set public/glb/mech_pack
  mkdir -p "$MECH_DEST"
  for model in George Leela Mike Stan; do
    cp "$TMP/quaternius/public/glb/mech_pack/$model.glb" "$MECH_DEST/$model.glb"
    test -s "$MECH_DEST/$model.glb"
  done
  curl -fLsS --retry 3 "https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/LICENSES.md" -o "$ROOT/assets/models/quaternius-runtime/LICENSES.md"
fi

# Third-party record: original library model licenses are CC0 1.0.
cat > "$ROOT/assets/models/README_ASSET_BUNDLE.md" <<'EOF'
# STARFRONT model bundle

- Kenney Space Kit: 150+ GLB environment/space assets, CC0 1.0.
- Shooter Asset Library: selectively downloaded 32 distinct unit body models, 32 distinct weapon models and theater scenery models. Its upstream attribution file identifies the included Kenney and Quaternius model sources as CC0 1.0.
- Quaternius Animated Mech Pack: George, Leela, Mike and Stan GLBs for the Haodongshen fusion model; CC0 as described in the upstream Quaternius license inventory.

The full 3,309-model library and unused Quaternius showcase files are not copied into the APK.
EOF

echo "Asset bundle ready: $(find "$ROOT/assets/models" -type f -iname '*.glb' | wc -l | tr -d ' ') total GLBs, $(du -sh "$ROOT/assets/models" | cut -f1)."
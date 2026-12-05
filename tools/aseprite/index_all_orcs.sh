#!/usr/bin/env bash
# Indexes all orc sprites (art/orcs/*.ase|*.aseprite) to the Sweetie 16 palette.
# Writes copies to art/orcs/sweetie16/ and 4x idle previews to
# art/orcs/sweetie16/preview/. The originals are never written.
# art/ is gitignored: never commit the results (pack licence).
#
# Usage: tools/aseprite/index_all_orcs.sh [fitCriteria]   (default cielab)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ASEPRITE="${ASEPRITE:-$HOME/.local/share/Steam/steamapps/common/Aseprite/aseprite}"
SRC="$ROOT/art/orcs"
OUT="$SRC/sweetie16"
PREVIEW="$OUT/preview"
PALETTE="$ROOT/art/palettes/sweetie-16.aseprite"
SCRIPT="$ROOT/tools/aseprite/index_to_palette.lua"
FIT="${1:-cielab}"

if [[ ! -f "$PALETTE" ]]; then
  cp "$HOME/.config/aseprite/palettes/sweetie-16.aseprite" "$PALETTE"
fi
mkdir -p "$OUT" "$PREVIEW"

count=0
while IFS= read -r -d '' file; do
  name="$(basename "$file")"
  "$ASEPRITE" -b \
    --script-param input="$file" \
    --script-param palette="$PALETTE" \
    --script-param output="$OUT/$name" \
    --script-param preview="$PREVIEW/${name%.*}.png" \
    --script-param scale=4 \
    --script-param fit="$FIT" \
    --script "$SCRIPT"
  count=$((count + 1))
done < <(find "$SRC" -path "$OUT" -prune -o -type f \( -name '*.ase' -o -name '*.aseprite' \) -print0 | sort -z)

echo "indexed $count files -> $OUT"

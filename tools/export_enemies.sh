#!/usr/bin/env bash
# Exports the orc .aseprite files (MiniFolks by LYASeeK, already on the
# Sweetie 16 palette) to assets/enemies/<id>/<id>.png + .json (gitignored: the
# pack may not be redistributed). The sources stay untouched. The sprites have
# no baked-in shadow. Afterwards build the SpriteFrames:
#   godot --headless --path . -s res://scripts/editor/build_enemy_frames.gd
# Usage: tools/export_enemies.sh   (ASEPRITE=/path/to/aseprite to override)
set -euo pipefail
cd "$(dirname "$0")/.."

ASEPRITE="${ASEPRITE:-$(command -v aseprite || echo "$HOME/.local/share/Steam/steamapps/common/Aseprite/aseprite")}"
SRC="art/orcs"

declare -A IDS=(
	["MiniGoblin"]=goblin ["MiniOrc"]=orc ["MiniWolfRider"]=wolf_rider
	["MiniGoblinThief"]=goblin_thief ["MiniOrcWarrior"]=orc_warrior
	["MiniOrcAxeThrower"]=axe_thrower ["MiniOrcBerserker"]=berserker
	["MiniWargRider"]=warg_rider ["MiniOrcVeteran"]=veteran ["MiniOrcWarChief"]=war_chief
)

for name in "${!IDS[@]}"; do
	id="${IDS[$name]}"
	mkdir -p "assets/enemies/$id"
	"$ASEPRITE" -b "$SRC/$name.aseprite" \
		--sheet "assets/enemies/$id/$id.png" --data "assets/enemies/$id/$id.json" \
		--format json-array --list-tags --sheet-type horizontal
	echo "exported $id"
done

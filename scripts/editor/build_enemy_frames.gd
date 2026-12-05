extends SceneTree
## Builds the enemies' SpriteFrames and wave preview icons from the sheets
## exported from the .aseprite files (see tools/export_enemies.sh).
##
## Run (no import needed, the sheets are read straight from the PNGs, but the
## SpriteFrames reference the imported PNG: open the editor once afterwards):
##   godot --headless --path . -s res://scripts/editor/build_enemy_frames.gd
##
## Reads   assets/enemies/<id>/<id>.png + <id>.json (horizontal sheet,
##         json-array with frameTags; the cell size comes from the json)
## Writes  assets/enemies/<id>/<id>_frames.tres (SpriteFrames)
##         assets/enemies/<id>/<id>_icon.tres   (AtlasTexture, cropped walk frame)
##         assets/enemies/axe_thrower/axe_thrower_axe.png (thrown axe)
##         assets/ui/tier_icons/<tier>.png (wave preview icons, cut from idle frames)
## assets/ is gitignored: never commit these files (pack licence).

const ENEMY_DIR := "res://assets/enemies/"

## Aseprite tag -> animation name (tags not listed here are skipped)
const DEFAULT_TAGS := {
	"idle": &"idle",
	"walk": &"walk",
	"jump": &"jump",
	"attack": &"attack",
	"attack2": &"attack2",
	"throw": &"throw",
	"block": &"block",
	"defend": &"block",
	"rage": &"rage",
	"warcry": &"warcry",
	"hurt": &"hurt",
	"hit": &"hurt",
	"damage": &"hurt",
	"death": &"death",
}
## One-shot animations (all others loop)
const NO_LOOP: Array[StringName] = [&"attack", &"attack2", &"throw", &"block", &"rage", &"warcry", &"hurt", &"death", &"jump"]

## Per enemy: tag overrides (lower-case tag -> animation, "" removes a default)
const ENEMIES := {
	&"goblin": {},
	&"orc": {},
	&"wolf_rider": {},
	&"goblin_thief": {},
	&"orc_warrior": {},
	# attack2 is the throw (the axe leaves the hand on its 4th frame)
	&"axe_thrower": {"attack2": &"throw"},
	&"berserker": {},
	&"warg_rider": {},
	&"veteran": {},
	&"war_chief": {},
}

## The Axe Thrower's hand axe in its first idle frame (cell coordinates)
const AXE_RECT := Rect2i(22, 21, 6, 7)

const TIER_ICON_DIR := "res://assets/ui/tier_icons/"
## Wave preview icons: file name -> [enemy id, region (head) in its first
## idle frame, cell coordinates]
const TIER_ICONS := {
	"simple": [&"goblin", Rect2i(10, 18, 10, 10)],
	"strong": [&"orc_warrior", Rect2i(8, 14, 19, 11)],
	"elite": [&"berserker", Rect2i(9, 13, 12, 12)],
	"boss": [&"war_chief", Rect2i(9, 13, 13, 13)],
}


func _init() -> void:
	var built := 0
	for id in ENEMIES:
		if _build_enemy(id, ENEMIES[id]):
			built += 1
	_build_axe()
	_build_tier_icons()
	print("[build_enemy_frames] built %d/%d enemies" % [built, ENEMIES.size()])
	quit()


func _build_enemy(id: StringName, overrides: Dictionary) -> bool:
	var base := ENEMY_DIR + id + "/" + id
	var sheet := load(base + ".png") as Texture2D
	var data := _load_json(base + ".json")
	if sheet == null or data.is_empty():
		push_error("[build_enemy_frames] %s: sheet or json missing (export and import first)" % id)
		return false
	var cell := _cell_size(data)

	var tag_map := DEFAULT_TAGS.duplicate()
	for tag in overrides:
		if String(overrides[tag]).is_empty():
			tag_map.erase(tag)
		else:
			tag_map[tag] = overrides[tag]

	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	var durations := _frame_durations(data)
	var tags := _tags(data)
	for tag in tags:
		var key := String(tag).to_lower()
		if not tag_map.has(key):
			continue
		var anim: StringName = tag_map[key]
		if frames.has_animation(anim):
			push_warning("[build_enemy_frames] %s: two tags for %s, %s skipped" % [id, anim, tag])
			continue
		_add_animation(frames, anim, sheet, cell, tags[tag], durations)
	ResourceSaver.save(frames, base + "_frames.tres")

	# icon: first walk frame, cropped to its used pixels
	var walk_tag := _find_tag(tags, "walk")
	if not walk_tag.is_empty():
		var icon := AtlasTexture.new()
		icon.atlas = sheet
		icon.region = _used_rect(sheet, cell, tags[walk_tag].x)
		ResourceSaver.save(icon, base + "_icon.tres")
	print("[build_enemy_frames] %s (%dx%d): %s" % [id, cell.x, cell.y, frames.get_animation_names()])
	return true


func _add_animation(frames: SpriteFrames, anim: StringName, sheet: Texture2D, cell: Vector2i, range_: Vector2i, durations: Array[int]) -> void:
	# fps from the shortest frame, longer frames get a relative duration
	var shortest := 1000000
	for i in range(range_.x, range_.y + 1):
		shortest = mini(shortest, durations[i])
	shortest = maxi(shortest, 1)
	frames.add_animation(anim)
	frames.set_animation_speed(anim, 1000.0 / shortest)
	frames.set_animation_loop(anim, not anim in NO_LOOP)
	for i in range(range_.x, range_.y + 1):
		frames.add_frame(anim, _cell(sheet, cell, i), float(durations[i]) / shortest)


func _build_axe() -> void:
	var base := ENEMY_DIR + "axe_thrower/axe_thrower"
	var sheet := _load_sheet_image(base + ".png")
	var data := _load_json(base + ".json")
	if sheet == null or data.is_empty():
		return
	var tags := _tags(data)
	var idle_tag := _find_tag(tags, "idle")
	var frame: int = tags[idle_tag].x if not idle_tag.is_empty() else 0
	var cell := _cell_size(data)
	var axe := sheet.get_region(Rect2i(AXE_RECT.position + Vector2i(frame * cell.x, 0), AXE_RECT.size))
	axe.save_png(ProjectSettings.globalize_path(base + "_axe.png"))


func _build_tier_icons() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TIER_ICON_DIR))
	for icon_name in TIER_ICONS:
		var id: StringName = TIER_ICONS[icon_name][0]
		var region: Rect2i = TIER_ICONS[icon_name][1]
		var base := ENEMY_DIR + id + "/" + id
		var sheet := _load_sheet_image(base + ".png")
		var data := _load_json(base + ".json")
		if sheet == null or data.is_empty():
			continue
		var tags := _tags(data)
		var idle_tag := _find_tag(tags, "idle")
		var frame: int = tags[idle_tag].x if not idle_tag.is_empty() else 0
		var cell := _cell_size(data)
		var icon := sheet.get_region(Rect2i(region.position + Vector2i(frame * cell.x, 0), region.size))
		icon.save_png(ProjectSettings.globalize_path(TIER_ICON_DIR + icon_name + ".png"))


## The exported sheet as an Image, straight from the PNG (no import needed)
func _load_sheet_image(path: String) -> Image:
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image:
		image.convert(Image.FORMAT_RGBA8)
	return image


## Size of one cell (all frames of a sheet have the same size)
func _cell_size(data: Dictionary) -> Vector2i:
	var frames: Array = data.get("frames", [])
	if frames.is_empty():
		return Vector2i(32, 32)
	var rect: Dictionary = frames[0]["frame"]
	return Vector2i(int(rect["w"]), int(rect["h"]))


func _cell(sheet: Texture2D, cell: Vector2i, index: int) -> AtlasTexture:
	var tex := AtlasTexture.new()
	tex.atlas = sheet
	tex.region = Rect2(index * cell.x, 0, cell.x, cell.y)
	return tex


func _used_rect(sheet: Texture2D, cell: Vector2i, index: int) -> Rect2:
	var image := sheet.get_image()
	if image.is_compressed():
		image.decompress()
	var cell_image := image.get_region(Rect2i(index * cell.x, 0, cell.x, cell.y))
	var used := cell_image.get_used_rect()
	return Rect2(used.position + Vector2i(index * cell.x, 0), used.size)


func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


func _frame_durations(data: Dictionary) -> Array[int]:
	var result: Array[int] = []
	for frame in data.get("frames", []):
		result.append(int(frame.get("duration", 100)))
	return result


## tag name -> Vector2i(from, to)
func _tags(data: Dictionary) -> Dictionary:
	var result := {}
	for tag in data.get("meta", {}).get("frameTags", []):
		result[String(tag["name"])] = Vector2i(int(tag["from"]), int(tag["to"]))
	return result


## The tag whose lower-case name is tag_name ("" if there is none)
func _find_tag(tags: Dictionary, tag_name: String) -> String:
	for tag in tags:
		if String(tag).to_lower() == tag_name:
			return tag
	return ""

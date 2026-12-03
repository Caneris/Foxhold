extends Node2D
## Live decorative daylight village behind the main menu: parallax hills,
## the Heart at the center, organically placed small & large foxling houses
## and walls, patrolling foxlings, and a gentle horizontal camera pan.

const GROUND_Y: float = 289.0
const HEART_X: float = 400.0
const VILLAGE_MIN_X: float = -55.0
const VILLAGE_MAX_X: float = 855.0

const HEART_TEX: Texture2D = preload("res://assets/heart-Sheet.png")
const HOUSE_SMALL_TEX: Texture2D = preload("res://assets/foxling_house-Sheet.png")
const HOUSE_LARGE_TEX: Texture2D = preload("res://assets/baumhaus_stufe2-Sheet.png")
const WALL_TEX: Texture2D = preload("res://assets/Wall.png")

const KNIGHT_FRAMES: SpriteFrames = preload("res://assets/foxlings/foxling_knight_frames.tres")
const WORKER_FRAMES: SpriteFrames = preload("res://assets/foxlings/foxling_worker_frames.tres")
const ARCHER_FRAMES: SpriteFrames = preload("res://assets/foxlings/foxling_archer_frames.tres")

const SWORD_TEX: Texture2D = preload("res://assets/foxlings/knight_sword.png")
const HAMMER_TEX: Texture2D = preload("res://assets/foxlings/worker_hammer.png")
const BOW_TEX: Texture2D = preload("res://assets/foxlings/archer_bow.png")

## Exact frame durations for the level-2 treehouse animation (matches house.tscn)
const TREEHOUSE_DURATIONS: Array[float] = [
	14.0, 1.8, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6,
	1.1, 3.0, 1.8, 16.0, 1.6, 1.6, 6.0, 1.1, 5.0, 1.1,
	3.0, 1.4, 1.4, 15.0, 1.8, 2.2, 1.6, 7.0, 1.1, 5.0,
	1.6, 2.0, 1.8, 15.0, 1.6, 1.6, 7.0, 1.1, 4.0, 1.4, 1.4,
]

const HALF_WIDTHS: Dictionary = {
	"heart": 30.0,
	"small": 20.0,
	"large": 32.0,
	"wall": 17.0,
}

const ROLES: Array[String] = ["knight", "worker", "archer"]

## Gentle camera pan parameters (in 640x360 viewport coordinates)
@export var pan_center_x: float = 80.0
@export var pan_amplitude: float = 150.0
@export var pan_period_seconds: float = 34.0

@onready var camera: Camera2D = $Camera2D
@onready var structures_container: Node2D = $Structures
@onready var foxlings_container: Node2D = $Foxlings

var _pan_time: float = 0.0
var _foxlings: Array[Dictionary] = []
var _heart_frames: SpriteFrames
var _small_house_frames: SpriteFrames
var _large_house_frames: SpriteFrames


func _ready() -> void:
	_heart_frames = _build_heart_frames()
	_small_house_frames = _build_small_house_frames()
	_large_house_frames = _build_large_house_frames()

	var layout := _generate_village_layout()
	_spawn_structures(layout)
	_spawn_foxlings(layout)

	camera.position = Vector2(pan_center_x, 0.0)


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_foxlings(delta)


func _update_camera(delta: float) -> void:
	_pan_time += delta
	var phase := (_pan_time / pan_period_seconds) * TAU
	camera.position.x = pan_center_x + sin(phase) * pan_amplitude


## Builds an organic, non-patterned village around the center Heart.
func _generate_village_layout() -> Array[Dictionary]:
	var best_layout: Array[Dictionary] = []
	for _attempt in 10:
		var layout: Array[Dictionary] = [{"type": "heart", "x": HEART_X}]
		var has_small := false
		var has_large := false
		var has_wall := false

		for dir in [-1.0, 1.0]:
			var cursor_edge: float = HEART_X + dir * HALF_WIDTHS["heart"]
			var prev_type: String = "heart"
			var placed_on_side: int = 0

			while true:
				var gap := _pick_random_gap(placed_on_side == 0)
				var kind := _pick_random_structure(prev_type)
				var half_w: float = HALF_WIDTHS[kind]
				var center_x: float = cursor_edge + dir * (gap + half_w)

				if center_x - half_w < VILLAGE_MIN_X or center_x + half_w > VILLAGE_MAX_X:
					break

				layout.append({"type": kind, "x": center_x})
				has_small = has_small or kind == "small"
				has_large = has_large or kind == "large"
				has_wall = has_wall or kind == "wall"

				cursor_edge = center_x + dir * half_w
				prev_type = kind
				placed_on_side += 1

		best_layout = layout
		if has_small and has_large and has_wall:
			return layout

	return best_layout


func _pick_random_gap(next_to_heart: bool) -> float:
	if next_to_heart:
		return randf_range(16.0, 56.0)
	var roll := randf()
	if roll < 0.38:
		# Tight cozy cluster
		return randf_range(4.0, 18.0)
	elif roll < 0.78:
		# Medium yard
		return randf_range(22.0, 50.0)
	else:
		# Wider open meadow between clusters
		return randf_range(58.0, 96.0)


func _pick_random_structure(prev_type: String) -> String:
	var roll := randf()
	if prev_type == "wall":
		# Avoid two walls directly touching; mix small and large houses freely
		return "small" if roll < 0.58 else "large"
	if roll < 0.46:
		return "small"
	elif roll < 0.78:
		return "large"
	else:
		return "wall"


func _spawn_structures(layout: Array[Dictionary]) -> void:
	for entry in layout:
		var kind: String = entry["type"]
		var x_pos: float = entry["x"]
		match kind:
			"heart":
				var sprite := AnimatedSprite2D.new()
				sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sprite.sprite_frames = _heart_frames
				sprite.scale = Vector2(2.0, 2.0)
				sprite.position = Vector2(x_pos, GROUND_Y - 38.0)
				sprite.play(&"default")
				structures_container.add_child(sprite)
			"small":
				var sprite := AnimatedSprite2D.new()
				sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sprite.sprite_frames = _small_house_frames
				sprite.position = Vector2(x_pos, GROUND_Y - 20.0)
				sprite.play(&"default")
				sprite.frame = randi() % 4
				structures_container.add_child(sprite)
			"large":
				var sprite := AnimatedSprite2D.new()
				sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sprite.sprite_frames = _large_house_frames
				sprite.position = Vector2(x_pos, GROUND_Y - 38.0)
				sprite.play(&"stufe2")
				sprite.frame = randi() % TREEHOUSE_DURATIONS.size()
				structures_container.add_child(sprite)
			"wall":
				var sprite := Sprite2D.new()
				sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sprite.texture = WALL_TEX
				sprite.region_enabled = true
				sprite.region_rect = Rect2(0, 0, 64, 64)
				sprite.position = Vector2(x_pos + 1.0, GROUND_Y - 32.0)
				structures_container.add_child(sprite)


func _spawn_foxlings(layout: Array[Dictionary]) -> void:
	# Spawn 1-2 foxlings around each house and a couple near the Heart
	for entry in layout:
		var kind: String = entry["type"]
		var x_pos: float = entry["x"]
		var count: int = 0
		match kind:
			"heart":
				count = 2
			"small":
				count = 1
			"large":
				count = 2 if randf() < 0.7 else 1
			"wall":
				count = 1 if randf() < 0.35 else 0

		for _i in count:
			var role: String = ROLES[randi() % ROLES.size()]
			var radius: float = randf_range(50.0, 115.0)
			_create_foxling(role, x_pos, radius)


func _create_foxling(role: String, home_x: float, radius: float) -> void:
	var root := Node2D.new()
	var start_x := clampf(home_x + randf_range(-28.0, 28.0), VILLAGE_MIN_X + 10.0, VILLAGE_MAX_X - 10.0)
	root.position = Vector2(start_x, GROUND_Y)

	var anim := AnimatedSprite2D.new()
	anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	anim.position = Vector2(0.0, -12.0)

	var weapon_holder := Node2D.new()
	weapon_holder.z_index = 1
	weapon_holder.position = Vector2(0.0, -8.0)

	match role:
		"knight":
			anim.sprite_frames = KNIGHT_FRAMES
			var sword := Sprite2D.new()
			sword.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sword.texture = SWORD_TEX
			sword.position = Vector2(10.0, -4.0)
			weapon_holder.add_child(sword)
		"worker":
			anim.sprite_frames = WORKER_FRAMES
			var hammer := Sprite2D.new()
			hammer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			hammer.texture = HAMMER_TEX
			hammer.centered = false
			hammer.offset = Vector2(0.0, -4.0)
			hammer.position = Vector2(10.0, 2.0)
			hammer.rotation = -PI * 0.5
			weapon_holder.add_child(hammer)
		"archer":
			anim.sprite_frames = ARCHER_FRAMES
			var bow := Sprite2D.new()
			bow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			bow.texture = BOW_TEX
			bow.position = Vector2(9.0, -3.0)
			weapon_holder.add_child(bow)

	root.add_child(anim)
	root.add_child(weapon_holder)
	foxlings_container.add_child(root)

	var facing: float = -1.0 if randf() < 0.5 else 1.0
	var start_paused := randf() < 0.35
	var state := {
		"root": root,
		"anim": anim,
		"weapon": weapon_holder,
		"home_x": home_x,
		"radius": radius,
		"speed": randf_range(26.0, 46.0),
		"facing": facing,
		"paused": start_paused,
		"timer": randf_range(0.8, 3.0),
		"target_x": start_x,
	}
	_apply_foxling_facing(state, facing)
	if start_paused:
		anim.play(&"idle")
	else:
		_pick_next_target(state)
		anim.play(&"run")
	_foxlings.append(state)


func _update_foxlings(delta: float) -> void:
	for state in _foxlings:
		var root: Node2D = state["root"]
		var anim: AnimatedSprite2D = state["anim"]

		if state["paused"]:
			state["timer"] -= delta
			if state["timer"] <= 0.0:
				state["paused"] = false
				_pick_next_target(state)
				anim.play(&"run")
			continue

		var target_x: float = state["target_x"]
		var dx := target_x - root.position.x
		var step: float = state["speed"] * delta

		if absf(dx) <= step:
			root.position.x = target_x
			state["paused"] = true
			state["timer"] = randf_range(1.0, 3.4)
			anim.play(&"idle")
		else:
			var dir := signf(dx)
			root.position.x += dir * step
			_apply_foxling_facing(state, dir)
			if anim.animation != &"run":
				anim.play(&"run")


func _pick_next_target(state: Dictionary) -> void:
	var root: Node2D = state["root"]
	var min_x: float = maxf(VILLAGE_MIN_X + 10.0, state["home_x"] - state["radius"])
	var max_x: float = minf(VILLAGE_MAX_X - 10.0, state["home_x"] + state["radius"])
	var candidate := randf_range(min_x, max_x)
	if absf(candidate - root.position.x) < 20.0:
		candidate = max_x if root.position.x < state["home_x"] else min_x
	state["target_x"] = candidate
	_apply_foxling_facing(state, signf(candidate - root.position.x))


func _apply_foxling_facing(state: Dictionary, dir: float) -> void:
	if dir == 0.0:
		return
	state["facing"] = dir
	var anim: AnimatedSprite2D = state["anim"]
	var weapon: Node2D = state["weapon"]
	anim.flip_h = dir < 0.0
	weapon.scale.x = dir


func _build_heart_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", 6.0)
	frames.set_animation_loop(&"default", true)
	for i in 4:
		var atlas := AtlasTexture.new()
		atlas.atlas = HEART_TEX
		atlas.region = Rect2(i * 32, 0, 32, 40)
		frames.add_frame(&"default", atlas, 1.0)
	return frames


func _build_small_house_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", 5.0)
	frames.set_animation_loop(&"default", true)
	for i in 4:
		var atlas := AtlasTexture.new()
		atlas.atlas = HOUSE_SMALL_TEX
		atlas.region = Rect2(i * 40, 0, 40, 40)
		frames.add_frame(&"default", atlas, 1.0)
	return frames


func _build_large_house_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.add_animation(&"stufe2")
	frames.set_animation_speed(&"stufe2", 10.0)
	frames.set_animation_loop(&"stufe2", true)
	for i in TREEHOUSE_DURATIONS.size():
		var atlas := AtlasTexture.new()
		atlas.atlas = HOUSE_LARGE_TEX
		atlas.region = Rect2(i * 64, 0, 64, 80)
		frames.add_frame(&"stufe2", atlas, TREEHOUSE_DURATIONS[i])
	return frames

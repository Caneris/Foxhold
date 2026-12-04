extends CharacterBody2D
class_name BaseFoxling
## Base class for all foxling types. Handles shared movement, patrol, and gravity.

# Movement
@export var speed: float = 100.0
@export var patrol_radius: float = 100.0

# Gravity
@export var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
@export var max_fall_speed: float = 800.0

var game_world: Node2D
## cost_data item this foxling was bought as (set by the house, used for the
## refund when the house is torn down)
var item_type: String = ""

# Home position (set on spawn)
var home_position: Vector2

# Patrol variables
var patrol_direction: int = 1
var patrol_timer: float = 0.0
var is_paused: bool = false
var current_patrol_radius: float
var has_reversed: bool = false


## Animated sprite (optional). Sheets from assets/new_assets/{knight,archer,
## worker}.aseprite (16x24 frames, feet on the bottom row): "idle" is
## front-facing, "run" and optional one-shot actions are side views facing
## right, mirrored with flip_h for the left.
@onready var anim: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")
## One-shot animation that is playing (attack/throw), empty while looping
var _action_anim: StringName = &""
## 1 = right, -1 = left (side-view animations)
var sprite_facing: float = 1.0
var _highlight_tween: Tween
var _highlighted: bool = false


func _ready() -> void:
	home_position = global_position
	# Randomize initial patrol radius
	current_patrol_radius = patrol_radius * randf_range(0.95, 1.05)
	# Start with random pause or walk
	_decide_next_action()
	add_to_group(&"foxlings")
	if anim:
		anim.animation_finished.connect(_on_action_finished)
		if anim.material is ShaderMaterial:
			anim.material = anim.material.duplicate()
			(anim.material as ShaderMaterial).set_shader_parameter("flip_h", anim.flip_h)

	# Call child-specific setup
	_on_foxling_ready()


## Override this in child classes for additional setup
func _on_foxling_ready() -> void:
	pass


func _physics_process(delta: float) -> void:
	_apply_gravity(delta)
	_process_state(delta)
	_update_animation()


# --- Animation ----------------------------------------------------------------

## Picks the looping animation from the movement and turns the sprite with it.
## One-shot actions (play_action) run to the end before this takes over again.
func _update_animation() -> void:
	if anim == null:
		return
	if absf(velocity.x) > 1.0:
		set_sprite_facing(signf(velocity.x))
	if _action_anim != &"":
		return
	var target := _get_loop_animation()
	# Sheets without a state loop (e.g. no "work") fall back to idle
	if not anim.sprite_frames.has_animation(target):
		target = &"idle"
	if anim.animation != target or not anim.is_playing():
		anim.play(target)


## Looping animation for the current state. Override for state-specific loops.
func _get_loop_animation() -> StringName:
	return &"run" if absf(velocity.x) > 5.0 else &"idle"


func set_sprite_facing(direction: float) -> void:
	if is_zero_approx(direction):
		return
	sprite_facing = signf(direction)
	if anim:
		anim.flip_h = sprite_facing < 0.0
		if anim.material is ShaderMaterial:
			(anim.material as ShaderMaterial).set_shader_parameter("flip_h", anim.flip_h)
	_on_facing_changed(sprite_facing)


## Shows or hides the outline when this foxling's house is focused
func set_highlighted(on: bool) -> void:
	if _highlighted == on:
		return
	_highlighted = on
	if anim == null or not (anim.material is ShaderMaterial):
		return
	var mat := anim.material as ShaderMaterial
	var target_thickness := 1.0
	var current_scene := get_tree().current_scene if get_tree() else null
	if current_scene and current_scene.get("focus_outline_thickness") != null:
		target_thickness = float(current_scene.get("focus_outline_thickness"))
	if _highlight_tween and _highlight_tween.is_valid():
		_highlight_tween.kill()
	var current_thickness: float = float(mat.get_shader_parameter("thickness"))
	_highlight_tween = create_tween()
	if on:
		_highlight_tween.tween_method(_set_outline_thickness, current_thickness, target_thickness, 0.3)
	else:
		_highlight_tween.tween_method(_set_outline_thickness, current_thickness, 0.0, 0.2)


func _set_outline_thickness(thickness: float) -> void:
	if anim and anim.material is ShaderMaterial:
		(anim.material as ShaderMaterial).set_shader_parameter("thickness", thickness)


## Override to mirror child nodes (e.g. a throw point) with the facing
func _on_facing_changed(_direction: float) -> void:
	pass


## Plays a one-shot animation from its first frame (no-op if the sheet lacks it)
func play_action(anim_name: StringName) -> bool:
	if anim == null or anim.sprite_frames == null or not anim.sprite_frames.has_animation(anim_name):
		return false
	_action_anim = anim_name
	anim.play(anim_name)
	anim.set_frame_and_progress(0, 0.0)
	return true


func _on_action_finished() -> void:
	if anim.animation == _action_anim:
		_action_anim = &""


## Apply gravity - called every frame
func _apply_gravity(delta: float) -> void:
	velocity.y += gravity * delta
	if velocity.y > max_fall_speed:
		velocity.y = max_fall_speed


## Override this in child classes to handle state machine
func _process_state(_delta: float) -> void:
	pass


## Shared patrol behavior - walk back and forth near home
func patrol(delta: float) -> void:
	patrol_timer -= delta
	if patrol_timer <= 0.0:
		_decide_next_action()

	if not is_paused:
		velocity.x = patrol_direction * speed * 0.5  # Half speed while patrolling

		# Check boundaries with some randomness (always steer back toward home)
		var distance_from_home: float = abs(global_position.x - home_position.x)
		if distance_from_home >= current_patrol_radius and not has_reversed:
			patrol_direction = 1 if home_position.x >= global_position.x else -1
			current_patrol_radius = patrol_radius * randf_range(0.95, 1.05)
			has_reversed = true
		elif distance_from_home < current_patrol_radius * 0.9:
			has_reversed = false  # Reset reverse flag when within 90% of radius
	else:
		velocity.x = 0  # Stop moving while paused
		patrol_timer = max(patrol_timer, 0.0)

	move_and_slide()


## Decide whether to pause or walk
func _decide_next_action() -> void:
	# 30% chance to pause
	if randf() < 0.3:
		is_paused = true
		patrol_timer = randf_range(0.5, 2.0)  # Pause for 0.5-2 seconds
	else:
		is_paused = false
		patrol_timer = randf_range(1.0, 3.0)  # Walk for 1-3 seconds


## Return home - move back toward home_position
## Returns true when arrived home
func return_home(_delta: float) -> bool:
	var to_home = home_position - global_position
	var distance = abs(to_home.x)
	
	if distance < 10.0:  # Close enough to home
		velocity.x = 0
		# Reset patrol variables when arriving home
		has_reversed = false
		current_patrol_radius = patrol_radius * randf_range(0.95, 1.05)
		_decide_next_action()
		move_and_slide()
		return true
	else:
		# Move back toward home at half speed
		var direction = sign(to_home.x)
		velocity.x = direction * speed * 0.5
		move_and_slide()
		return false


## Move toward a target position at full speed (horizontally only: foxlings walk
## on the floor). Using the normalized 2D direction here made foxlings crawl to a
## halt below targets that sit higher up, e.g. the center of the heart.
func move_towards(target_position: Vector2, _delta: float) -> void:
	var dx: float = target_position.x - global_position.x
	if absf(dx) > 1.0:
		velocity.x = signf(dx) * speed
	else:
		velocity.x = 0.0
	move_and_slide()


## Updates home_position when this foxling's house is moved
func set_home_position(new_home: Vector2) -> void:
	home_position = new_home
	has_reversed = false
	if absf(global_position.x - home_position.x) >= current_patrol_radius:
		patrol_direction = 1 if home_position.x >= global_position.x else -1
		is_paused = false


## Horizontal distance to a point (foxlings and their targets are on different heights)
func horizontal_distance_to(target_position: Vector2) -> float:
	return absf(target_position.x - global_position.x)

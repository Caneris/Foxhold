extends Area2D
class_name BirdEnemy
## Flying enemy that patrols above the heart and attacks by dropping poop.

enum State { ASCENDING, PATROLLING, ATTACKING }

# Movement
@export var fly_speed: float = 80.0
@export var bob_amplitude: float = 8.0
@export var bob_frequency: float = 3.0

# Combat
@export var poop_scene: PackedScene
@export var poop_cooldown: float = 4.0
@export var poop_threshold: float = 30.0

# Health (the spawner raises max_health with the wave, see hp_growth_rate)
@export var max_health: int = 8
## Factor on the player's click damage (PlayerStats.click_damage) for this enemy type
@export var click_damage_multiplier: float = 1.0

# Drops
@export var drop_items: Array[PackedScene]
## Value of the dropped coin (birds are harder to hit, does not grow with the wave)
@export var coin_value: int = 12
var game_world: Node2D

# State
var current_state: State = State.ASCENDING
var target_height: float
var base_y: float
var time_elapsed: float = 0.0
var turn_left: float
var turn_right: float
var target_x: float  # Target during ASCENDING
var move_direction: int = 1
var poop_timer: float = 0.0
var is_turning: bool = false
var left: bool = false
var right: bool = false

var distance_to_target: float

# References
var heart_node: Node2D
var main_scene: Node
var heart_x: float

const CHILL_TINT := Color(0.65, 0.85, 1.0, 1.0)
const BURN_TINT := Color(1.0, 0.65, 0.4, 1.0)

@onready var health_bar: ProgressBar = %HealthBar
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var status: StatusEffects = get_node_or_null("StatusEffects")

signal enemy_died

# Guards against die() running twice before queue_free() takes effect
var is_dead: bool = false
# Source of the last hit (GameEvents damage source), reported with the kill
var _last_hit_source: StringName = &"other"


func _ready() -> void:
	main_scene = get_tree().current_scene
	heart_node = get_tree().current_scene.get_node("%Heart") as Area2D
	game_world = main_scene.get_node("%GameWorld") as Node2D
	heart_x = heart_node.global_position.x

	# Randomize patrol height (10-30% of 360 screen height)
	target_height = randf_range(0, 50)

	# Calculate turning points and initial target based on spawn position
	turn_left = heart_x - randf_range(140, 160)
	turn_right = heart_x + randf_range(140, 160)

	# Set initial target based on spawn side (fly across the heart)
	if left:
		target_x = turn_right
		move_direction = 1
	elif right:
		target_x = turn_left
		move_direction = -1

	_setup_health()
	_setup_input()
	if status:
		status.effect_applied.connect(_on_status_changed)
		status.effect_ended.connect(_on_status_changed)
	animated_sprite.play("default")
	add_to_group("birds")


func get_effective_speed() -> float:
	return fly_speed * (status.get_speed_multiplier() if status else 1.0)


func _on_status_changed(_id: StringName) -> void:
	if animated_sprite == null or status == null:
		return
	match status.get_latest_visual_effect():
		&"chill":
			animated_sprite.modulate = CHILL_TINT
		&"burn":
			animated_sprite.modulate = BURN_TINT
		_:
			animated_sprite.modulate = Color.WHITE


func _setup_health() -> void:
	# no rounding to whole numbers: damage upgrades give fractional damage
	# (e.g. 2 * 1.2 = 2.4), which a step of 1 would round away
	health_bar.step = 0.0
	health_bar.max_value = max_health
	health_bar.value = max_health
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_node("Control").mouse_filter = Control.MOUSE_FILTER_IGNORE


func _setup_input() -> void:
	input_pickable = true
	input_event.connect(_on_input_event)


func _process(delta: float) -> void:
	if is_dead:
		return
	if poop_timer > 0:
		poop_timer -= delta

	if move_direction == 1:
		distance_to_target = abs(global_position.x - turn_right)
	elif move_direction == -1:
		distance_to_target = abs(global_position.x - turn_left)

	if health_bar.value <= 0:
		die()
		return

	match current_state:
		State.ASCENDING:
			_state_ascending(delta)
		State.PATROLLING:
			_state_patrolling(delta)
		State.ATTACKING:
			_state_attacking()
	


func _state_ascending(delta: float) -> void:
	var eff_speed := get_effective_speed()
	# Move up toward target height
	global_position.y = move_toward(global_position.y, target_height, 3 * eff_speed * delta)

	# Move toward target turning point (not heart directly)
	var dir_to_target: int = signi(roundi(target_x - global_position.x))
	# Keep the last direction once the target x is reached, otherwise
	# move_direction becomes 0 and the bird hovers forever in PATROLLING
	if dir_to_target != 0:
		move_direction = dir_to_target
	global_position.x += dir_to_target * eff_speed * delta

	# Flip sprite based on movement direction
	animated_sprite.flip_h = move_direction > 0

	# Transition when reached target height
	if global_position.y <= target_height + 10:
		base_y = global_position.y
		current_state = State.PATROLLING


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _state_patrolling(delta: float) -> void:
	time_elapsed += delta

	# Horizontal movement
	global_position.x += move_direction * get_effective_speed() * delta

	# Bob up and down
	# global_position.y = base_y + sin(time_elapsed * bob_frequency) * bob_amplitude

	# Check turning points
	if not is_turning:
		if global_position.x >= turn_right and move_direction == 1:
			move_direction = -1
			animated_sprite.flip_h = false
			is_turning = true
		elif global_position.x <= turn_left and move_direction == -1:
			move_direction = 1
			animated_sprite.flip_h = true
			is_turning = true
	else:
		var away_form_edges: bool = global_position.x < turn_right - 50 and global_position.x > turn_left + 50
		if away_form_edges:
			is_turning = false

	# Check if above heart and can poop
	if heart_node:
		var above_heart = abs(global_position.x - heart_x) < poop_threshold
		if above_heart and poop_timer <= 0:
			current_state = State.ATTACKING


func _state_attacking() -> void:
	_spawn_poop()
	poop_timer = poop_cooldown
	current_state = State.PATROLLING


func _spawn_poop() -> void:
	if not poop_scene:
		return
	var poop = poop_scene.instantiate()
	game_world.add_child(poop)
	poop.global_position = global_position


func _on_input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		on_clicked()


## A player click hit this enemy: a real click or a hold-to-attack repeat
## (main.gd). Costs a click charge (managed centrally by main).
func on_clicked() -> void:
	if is_dead:
		return
	if main_scene.has_method("try_use_click_charge") and not main_scene.try_use_click_charge():
		return
	take_damage(GameManager.player_stats.click_damage * click_damage_multiplier, &"click")


## Max health of this enemy in its wave (the spawner sets max_health before _ready)
func get_max_health() -> float:
	return float(max_health)


## source: GameEvents damage source (&"click", &"knight", &"archer", ...)
func take_damage(amount: float, source: StringName = &"other") -> void:
	# dead or already at 0 (dies next frame): keep the killing blow's source
	if is_dead or health_bar.value <= 0:
		return
	health_bar.value = max(health_bar.value - amount, 0)
	_last_hit_source = source
	GameEvents.enemy_hit.emit(self, amount, source)


## Coin value including the run's coin value upgrade (rounded up, at least 1)
func get_coin_value() -> int:
	return maxi(ceili(coin_value * GameManager.player_stats.coin_value_mult), 1)


func drop_item() -> void:
	if drop_items.is_empty():
		return

	var dropped_item: RigidBody2D = drop_items.pick_random().instantiate()
	if "value" in dropped_item:
		dropped_item.value = get_coin_value()
	dropped_item.add_to_group("item")
	dropped_item.clicked.connect(main_scene._on_item_clicked)

	game_world.add_child(dropped_item)
	dropped_item.global_position = global_position
	dropped_item.gravity_scale = 1.0
	dropped_item.linear_velocity = Vector2(randf_range(-100, 100), randf_range(-350, -250))


func die() -> void:
	if is_dead:
		return
	is_dead = true
	enemy_died.emit()
	GameEvents.enemy_killed.emit(self, _last_hit_source)
	drop_item()
	queue_free()

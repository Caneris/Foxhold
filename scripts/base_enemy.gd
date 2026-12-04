extends CharacterBody2D
class_name BaseEnemy
## Base class for all enemy types. Handles health, damage, drops, and shared systems.

# Movement
@export var speed: float = 80.0
@export var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
@export var max_fall_speed: float = 800.0

# Health (the spawner raises max_health with the wave, see hp_growth_rate)
@export var max_health: int = 16
## Factor on the player's click damage (PlayerStats.click_damage) for this enemy type
@export var click_damage_multiplier: float = 1.0

# Combat
@export var attack_damage: int = 1
@export var attack_range: float = 6.0
var attack_interval: float = 1.0
var attack_cooldown: float = 0.0

# Drops
@export var drop_items: Array[PackedScene]
## Value of the dropped coin (does not grow with the wave)
@export var coin_value: int = 8

# Status visuals
const CHILL_TINT := Color(0.65, 0.85, 1.0, 1.0)
const BURN_TINT := Color(1.0, 0.65, 0.4, 1.0)

# References
var heart_node: Node2D
var main_scene: Node
var game_world: Node2D

# Child nodes - expected in scene
@onready var health_bar: ProgressBar = %HealthBar
@onready var click_area: Area2D = $Area2D
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var status: StatusEffects = get_node_or_null("StatusEffects")

signal enemy_died

# Guards against die() running twice (e.g. several physics steps in one frame
# before queue_free() takes effect), which would emit enemy_died twice.
var is_dead: bool = false
# Source of the last hit (GameEvents damage source), reported with the kill
var _last_hit_source: StringName = &"other"


func _ready() -> void:
	main_scene = get_tree().current_scene as Node
	heart_node = get_tree().current_scene.get_node("%Heart") as Area2D
	game_world = main_scene.get_node("%GameWorld") as Node2D
	
	_setup_health()
	_setup_click_area()
	if status:
		status.effect_applied.connect(_on_status_changed)
		status.effect_ended.connect(_on_status_changed)
	
	# Child-specific setup
	_on_enemy_ready()


## Override in child classes for additional setup
func _on_enemy_ready() -> void:
	pass


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if health_bar.value <= 0:
		die()
		return
	
	_apply_gravity(delta)
	_process_movement(delta)


## Override in child classes for movement behavior
func _process_movement(_delta: float) -> void:
	pass


func _apply_gravity(delta: float) -> void:
	velocity.y += gravity * delta
	velocity.y = min(velocity.y, max_fall_speed)


func _setup_health() -> void:
	# no rounding to whole numbers: damage upgrades give fractional damage
	# (e.g. 2 * 1.2 = 2.4), which a step of 1 would round away
	health_bar.step = 0.0
	health_bar.max_value = max_health
	health_bar.value = max_health
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_node("Control").mouse_filter = Control.MOUSE_FILTER_IGNORE


func _setup_click_area() -> void:
	click_area.input_pickable = true
	click_area.input_event.connect(_on_click_area_input)


func _on_click_area_input(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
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


## source: GameEvents damage source (&"click", &"knight", &"archer", ...)
func take_damage(amount: float, source: StringName = &"other") -> void:
	# dead or already at 0 (dies next physics step): the killing blow's source
	# stays the one reported with enemy_killed
	if is_dead or health_bar.value <= 0:
		return
	health_bar.value = max(health_bar.value - amount, 0)
	_last_hit_source = source
	GameEvents.enemy_hit.emit(self, amount, source)


## Max health of this enemy in its wave (the spawner sets max_health before _ready)
func get_max_health() -> float:
	return float(max_health)


func get_effective_speed() -> float:
	return speed * (status.get_speed_multiplier() if status else 1.0)


func apply_slow(slowdown_factor: float = 0.3, duration: float = 1.5) -> void:
	if status:
		status.apply(&"slow", duration, 1.0 - slowdown_factor, &"knight")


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
	dropped_item.position = global_position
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

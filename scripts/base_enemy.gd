extends CharacterBody2D
class_name BaseEnemy
## Base class for all enemy types. Handles health, damage, drops, and shared systems.
## Values and look come from an EnemyStats resource (setup() before add_child).
## The origin is the feet point: the body box stands on it.

const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")
## Gives the sprite the hit flash (Juice.flash), outline off
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")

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

## Width of the health bar (bosses get BOSS_HEALTH_BAR_WIDTH)
const HEALTH_BAR_WIDTH: float = 16.0
const BOSS_HEALTH_BAR_WIDTH: float = 32.0
const HEALTH_BAR_HEIGHT: float = 2.0
## Seconds until a dying enemy is freed even if its death animation never ends
const DEATH_FREE_TIMEOUT: float = 3.0

# Status visuals
const CHILL_TINT := Color(0.65, 0.85, 1.0, 1.0)
const BURN_TINT := Color(1.0, 0.65, 0.4, 1.0)
## Glow of a war cry buff: self_modulate pulses between white and this
const WARCRY_GLOW := Color(1.0, 0.8, 0.45, 1.0)
const WARCRY_PULSE_TIME: float = 0.3

## Data of this enemy type (null = the values set in the scene stay)
var stats: EnemyStats

# References
var heart_node: Node2D
var main_scene: Node
var game_world: Node2D

# Child nodes - expected in scene (unique names, they sit under Visual)
@onready var health_bar: ProgressBar = %HealthBar
@onready var click_area: Area2D = %ClickArea
@onready var animated_sprite: AnimatedSprite2D = %AnimatedSprite2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D
## Sprite, click area and health bar
@onready var visual: Node2D = get_node_or_null("Visual")
@onready var status: StatusEffects = get_node_or_null("StatusEffects")

signal enemy_died

# Guards against die() running twice (e.g. several physics steps in one frame
# before queue_free() takes effect), which would emit enemy_died twice.
var is_dead: bool = false
# Source of the last hit (GameEvents damage source), reported with the kill
var _last_hit_source: StringName = &"other"
# Player clicks that reached this enemy (for block_every_n_clicks)
var _click_count: int = 0
## Gold stolen from the player (thief): dropped on top of the coin value
var stolen_coins: int = 0
var _warcry_tween: Tween
## True only while a critical click is applied (read by enemy_hit listeners:
## damage number, Juice), keeps the GameEvents.enemy_hit signature unchanged
var last_hit_was_crit: bool = false


## Called by the spawner before add_child(): type data and the wave's max health
func setup(p_stats: EnemyStats, p_max_health: int) -> void:
	stats = p_stats
	max_health = p_max_health


func _ready() -> void:
	main_scene = get_tree().current_scene as Node
	heart_node = get_tree().current_scene.get_node("%Heart") as Area2D
	game_world = main_scene.get_node("%GameWorld") as Node2D

	_apply_stats()
	_setup_flash_material()
	_setup_health()
	_setup_click_area()
	if status:
		status.effect_applied.connect(_on_status_changed)
		status.effect_ended.connect(_on_status_changed)

	# Child-specific setup
	_on_enemy_ready()
	if stats and stats.is_boss():
		Sfx.play(&"bo02")


## Copies the EnemyStats values onto this enemy and sizes its shapes. New
## shapes are created for every instance: the scene's shapes are shared
## sub-resources, changing them would change every enemy of the scene.
func _apply_stats() -> void:
	if stats == null:
		return
	speed = stats.speed
	attack_damage = stats.attack_damage
	attack_range = stats.attack_range
	coin_value = stats.coin_value
	click_damage_multiplier = stats.click_damage_multiplier
	if stats.sprite_frames:
		animated_sprite.sprite_frames = stats.sprite_frames
	if status:
		status.immune_effects = stats.immune_effects.duplicate()

	var s := stats.scale
	animated_sprite.scale = Vector2(s, s)
	animated_sprite.position = stats.sprite_offset * s

	var body_size := stats.body_size * s
	var body_center := Vector2(0.0, -body_size.y / 2.0) + stats.body_offset * s
	var body := RectangleShape2D.new()
	body.size = body_size
	body_shape.shape = body
	body_shape.position = body_center

	var click_shape_node := click_area.get_node("CollisionShape2D") as CollisionShape2D
	var click_shape := RectangleShape2D.new()
	click_shape.size = body_size + Vector2.ONE * stats.click_padding * 2.0
	click_shape_node.shape = click_shape
	click_shape_node.position = body_center

	var bar_width := BOSS_HEALTH_BAR_WIDTH if stats.is_boss() else HEALTH_BAR_WIDTH
	var bar_holder := health_bar.get_parent() as Control
	bar_holder.position = Vector2(-bar_width / 2.0, stats.health_bar_offset_y * s)
	bar_holder.size = Vector2(bar_width, HEALTH_BAR_HEIGHT)
	health_bar.position = Vector2.ZERO
	health_bar.size = Vector2(bar_width, HEALTH_BAR_HEIGHT)


## Own material per enemy: a shared one would flash every enemy at once
func _setup_flash_material() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter(&"thickness", 0.0)
	animated_sprite.material = mat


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
	(health_bar.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


func _setup_click_area() -> void:
	click_area.input_pickable = true
	click_area.input_event.connect(_on_click_area_input)


func _on_click_area_input(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		on_clicked()


## A player click hit this enemy: a real click or a hold-to-attack repeat
## (main.gd). Costs a click charge (managed centrally by main), also when the
## click is blocked.
func on_clicked() -> void:
	if is_dead:
		return
	if main_scene.has_method("try_use_click_charge") and not main_scene.try_use_click_charge():
		return
	_click_count += 1
	if stats and stats.block_every_n_clicks > 0 and _click_count % stats.block_every_n_clicks == 0:
		_block_click()
		return
	var player := GameManager.player_stats
	var damage := player.click_damage * click_damage_multiplier
	# a crit stays source "click", so every click card reacts to it as usual
	last_hit_was_crit = randf() < minf(player.crit_chance, PlayerStats.MAX_CRIT_CHANCE)
	if last_hit_was_crit:
		damage *= player.crit_mult
		Telemetry.record_crit()
	take_damage(damage, &"click")
	last_hit_was_crit = false


## A blocked click: no damage, "BLOCK" instead of a damage number
func _block_click() -> void:
	_on_blocked()
	if game_world:
		var number: Label = DAMAGE_NUMBER_SCRIPT.new()
		number.text_override = "BLOCK"
		number.color = Juice.COLOR_LIGHT_BLUE
		number.pop_start = Juice.number_pop_effect
		number.position = game_world.to_local(get_hit_point() + Vector2(0, -12))
		game_world.add_child(number)
	Juice.click_sparks(self, false, true)
	GameEvents.enemy_blocked.emit(self)


## Override: react to a blocked click (e.g. block animation)
func _on_blocked() -> void:
	pass


## source: GameEvents damage source (&"click", &"knight", &"archer", ...)
func take_damage(amount: float, source: StringName = &"other") -> void:
	# dead or already at 0 (dies next physics step): the killing blow's source
	# stays the one reported with enemy_killed
	if is_dead or health_bar.value <= 0:
		return
	health_bar.value = max(health_bar.value - amount, 0)
	_last_hit_source = source
	Juice.flash(animated_sprite) # every hit and source, the killing one too
	# squash Visual (feet origin), never animated_sprite: that one carries stats.scale
	if visual and (source == &"click" or Juice.squash_on_foxling_hits):
		Juice.squash(visual, Juice.squash_enemy_amount, Juice.squash_enemy_duration)
	GameEvents.enemy_hit.emit(self, amount, source)
	if health_bar.value > 0:
		_on_damaged(amount, source)


## Override: react to a hit that did not kill (e.g. a hit flash)
func _on_damaged(_amount: float, _source: StringName) -> void:
	pass


## Heals up to the max health. Returns the health actually gained.
func heal(amount: float) -> float:
	if is_dead or health_bar.value <= 0 or amount <= 0.0:
		return 0.0
	var before := health_bar.value
	health_bar.value = minf(health_bar.value + amount, get_max_health())
	return health_bar.value - before


## Max health of this enemy in its wave (the spawner sets max_health before _ready)
func get_max_health() -> float:
	return float(max_health)


func get_health() -> float:
	return health_bar.value


## Centre of the visible body (the click area)
func get_hit_point() -> Vector2:
	var click_shape_node := click_area.get_node_or_null("CollisionShape2D") as Node2D
	return click_shape_node.global_position if click_shape_node else global_position


func get_effective_speed() -> float:
	return speed * (status.get_speed_multiplier() if status else 1.0)


func apply_slow(slowdown_factor: float = 0.3, duration: float = 1.5) -> void:
	if status:
		status.apply(&"slow", duration, 1.0 - slowdown_factor, &"knight")


func _on_status_changed(_id: StringName) -> void:
	if animated_sprite == null or status == null:
		return
	_update_tint()
	_update_warcry_glow()


## Status tints (chill, burn) win over the enemy's own tint (e.g. rage)
func _update_tint() -> void:
	match status.get_latest_visual_effect() if status else &"":
		&"chill":
			animated_sprite.modulate = CHILL_TINT
		&"burn":
			animated_sprite.modulate = BURN_TINT
		_:
			animated_sprite.modulate = _get_own_tint()


## Override: tint while no status tint is active
func _get_own_tint() -> Color:
	return Color.WHITE


## A war-cry-buffed enemy pulses orange (on self_modulate, so it mixes with
## the status tints on modulate)
func _update_warcry_glow() -> void:
	var buffed := status.has(&"warcry") and not is_dead
	if buffed == (_warcry_tween != null):
		return
	if buffed:
		_warcry_tween = create_tween().set_loops()
		_warcry_tween.tween_property(animated_sprite, "self_modulate", WARCRY_GLOW, WARCRY_PULSE_TIME)
		_warcry_tween.tween_property(animated_sprite, "self_modulate", Color.WHITE, WARCRY_PULSE_TIME)
	else:
		_warcry_tween.kill()
		_warcry_tween = null
		animated_sprite.self_modulate = Color.WHITE


## Factor on this enemy's attack damage (war cry buff)
func get_damage_multiplier() -> float:
	return status.get_damage_multiplier() if status else 1.0


## Coin value including the run's coin value upgrade (rounded up, at least 1)
func get_coin_value() -> int:
	return maxi(ceili(coin_value * GameManager.player_stats.coin_value_mult), 1)


## dir_x: away from the heart (the coin flies out of the blow)
func drop_item(dir_x: float = 0.0) -> void:
	if drop_items.is_empty():
		return

	var dropped_item: RigidBody2D = drop_items.pick_random().instantiate()
	if "value" in dropped_item:
		dropped_item.value = get_coin_value() + stolen_coins
	dropped_item.add_to_group("item")
	dropped_item.clicked.connect(main_scene._on_item_clicked)

	game_world.add_child(dropped_item)
	dropped_item.global_position = get_hit_point()
	dropped_item.gravity_scale = 1.0
	if Juice.enabled and Juice.death_juice_enabled and dir_x != 0.0:
		dropped_item.linear_velocity = Juice.coin_drop_velocity(dir_x)
		var item_sprite := dropped_item.get("sprite") as Node2D
		if item_sprite:
			Juice.coin_drop_pop(item_sprite)
	else:
		dropped_item.linear_velocity = Vector2(randf_range(-100, 100), randf_range(-350, -250))


## Away from the heart (-1 or 1): against the walking direction of ground
## enemies, else by the side of the heart they are on
func _knockback_dir_x() -> float:
	var facing: Variant = get("facing")
	if facing != null and float(facing) != 0.0:
		return -signf(float(facing))
	if heart_node:
		var side := signf(global_position.x - heart_node.global_position.x)
		if side != 0.0:
			return side
	return 1.0


## Counts the kill at once (wave, telemetry, coin), then plays the death
## animation as a corpse that no longer collides, and frees itself after it.
func die() -> void:
	if is_dead:
		return
	is_dead = true
	enemy_died.emit()
	GameEvents.enemy_killed.emit(self, _last_hit_source)
	var dir_x := _knockback_dir_x()
	drop_item(dir_x)

	remove_from_group("enemy")
	body_shape.set_deferred("disabled", true)
	var click_shape_node := click_area.get_node_or_null("CollisionShape2D")
	if click_shape_node:
		click_shape_node.set_deferred("disabled", true)
	click_area.set_deferred("input_pickable", false)
	(health_bar.get_parent() as Control).hide()
	velocity = Vector2.ZERO
	if _warcry_tween:
		_warcry_tween.kill()
		_warcry_tween = null
		animated_sprite.self_modulate = Color.WHITE
	Juice.enemy_death(self, dir_x, _last_hit_source)

	var frames := animated_sprite.sprite_frames
	if frames == null or not frames.has_animation(&"death"):
		queue_free()
		return
	animated_sprite.animation_finished.connect(queue_free, CONNECT_ONE_SHOT)
	animated_sprite.play(&"death")
	# safety net: a looping death animation would never finish
	get_tree().create_timer(DEATH_FREE_TIMEOUT, false).timeout.connect(queue_free)

extends Area2D

signal coin_in_heart(coin)
signal menu_item_selected(cost, menu_item_type)
# emitted once when health reaches 0 (game over)
signal heart_destroyed


# id in the structures array in main.gd
var structure_index : int = -1
var focused: bool = false

# get main scene
@onready var main_scene = get_tree().current_scene

@export var max_health : float = 20.0
# max_health without the run's upgrades and the bonus already applied
var base_max_health : float
var _applied_health_bonus : float = 0.0
@onready var health_bar: StructureHealthBar = %HealthBar
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var shader_material : ShaderMaterial = $AnimatedSprite2D.material

@export var heal_perc : float = 0.25  # Heal 10% of max health


var menu_item_ids = {
	"House": 0,
	"Wall": 2,
	"Heal": 3,
	"Click_Upgrade": 4
}

# filled by main (cost_data.tres)
var menu_item_costs = {
	0: 0, # House cost
	2: 0, # Wall cost
	3: 0, # Heal cost
	4: 0  # Click damage upgrade cost
}

var damage_tween: Tween
# guards heart_destroyed so it is only emitted once
var is_destroyed : bool = false


func _ready() -> void:
	add_to_group("heart")
	add_to_group("structures")
	animated_sprite.play("default")
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base_max_health = max_health
	initiate_health(max_health)
	# the run's heart bonus is applied by main (sync_max_health), after the
	# GameManager has reset the player stats for the new run
	body_entered.connect(_on_body_entered)
	
	input_event.connect(_on_heart_input_event)
	#mouse_entered.connect(_on_mouse_entered)
	#mouse_exited.connect(_on_heart_mouse_exited)

	
	# build_house_button.pressed.connect(func(): _create_item(menu_item_costs[0], "House"))
	# build_wall_button.pressed.connect(func(): _create_item(menu_item_costs[2], "Wall"))


func handle_ui_action(action_type: String) -> void:
	var cost = menu_item_costs[menu_item_ids[action_type]]

	# Emit signal to main for coin checking and deduction
	_create_item(cost, action_type)


func set_focused(is_focused: bool) -> void:
	if focused == is_focused:
		return  # No change, skip animation

	focused = is_focused

	if focused:
		show_outline()
	else:
		hide_outline()


func _set_outline_thickness(thickness: float) -> void:
	shader_material.set_shader_parameter("thickness", thickness)


func show_outline() -> void:
	var tween = create_tween()
	tween.tween_method(_set_outline_thickness, 0.0, main_scene.focus_outline_thickness, 0.3) # animate to thickness 2.0 over 0.3 seconds


func hide_outline() -> void:
	var tween = create_tween()
	tween.tween_method(_set_outline_thickness, main_scene.focus_outline_thickness, 0.0, 0.2)


func _on_heart_input_event(viewport: Viewport, event: InputEvent, shape_idx: int) -> void:
	if main_scene.building_mode:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		# Left click focuses this heart
		main_scene.set_focus(main_scene.FocusType.HEART, structure_index)


func _on_menu_item_selected(id: int) -> void:
	var cost : int = menu_item_costs[id]
	match id:
		0:
			_create_item(cost, "House")
		2:
			_create_item(cost, "Wall")
		3:
			_create_item(cost, "Heal")


func _create_item(cost: int, type: String) -> void:
	menu_item_selected.emit(cost, type)


func heal_heart() -> void:
	var heal_amount = heal_perc * max_health
	heal(int(heal_amount), &"gold")


## Heal the heart by a specific amount (used by Worker foxlings).
## source: &"worker", &"gold" (bought), &"card" (upgrade card)
func heal(amount: int, source: StringName = &"worker") -> void:
	var before : float = health_bar.value
	health_bar.value = min(health_bar.value + amount, max_health)
	if health_bar.value > before:
		GameEvents.heart_healed.emit(health_bar.value - before, source)
	# Flash green to indicate healing
	var tween = create_tween()
	tween.tween_property(animated_sprite, "modulate", Color(0.5, 1.5, 0.5, 1), 0.1)
	tween.tween_property(animated_sprite, "modulate", Color(1, 1, 1, 1), 0.1)


## attacker: the enemy that hit, the projectile of a ranged enemy, or null
func take_damage(damage: float, attacker: Node = null) -> void:
	# debug mode: the heart never drops below 1 health
	var min_health := 1.0 if GameManager.is_game_over_disabled() else 0.0
	health_bar.value = max(health_bar.value - damage, min_health)
	health_bar.flash()
	var tween := create_tween()
	# set parallel to true to run both tweens at the same time
	tween.tween_property(animated_sprite, "modulate", Color(3.0, 3.0, 3.0, 1), 0.1)
	tween.tween_property(animated_sprite, "modulate", Color(1, 1, 1, 1), 0.1)
	GameEvents.heart_damaged.emit(damage, attacker)

	if health_bar.value <= 0 and not is_destroyed:
		is_destroyed = true
		heart_destroyed.emit()


## Applies PlayerStats.heart_max_health_bonus: a bonus gained raises the max and
## the current health by the same amount (a lost bonus lowers both, at least 1
## health is kept). Called after every upgrade, safe to call any time.
func sync_max_health() -> void:
	var bonus : float = GameManager.player_stats.heart_max_health_bonus
	var delta : float = bonus - _applied_health_bonus
	if is_zero_approx(delta):
		return
	_applied_health_bonus = bonus
	max_health = base_max_health + bonus
	health_bar.max_value = max_health
	var before : float = health_bar.value
	health_bar.value = clampf(health_bar.value + delta, 1.0, max_health)
	if health_bar.value > before:
		GameEvents.heart_healed.emit(health_bar.value - before, &"card")


func initiate_health(value: float) -> void:
	health_bar.max_value = max_health
	health_bar.value = value


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("coin"):
		coin_in_heart.emit(body)

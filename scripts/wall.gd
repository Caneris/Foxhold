extends Area2D

# id in the structures array in main.gd
var wall_id : int
var structure_index : int = -1
var focused: bool = false

@export var max_health: int = 100
@export var repair_perc: float = 0.25
## Max health (and healing) per wall upgrade
@export var upgrade_health := 10
## Upgrades per wall. The price is global: it grows with every wall upgrade
## bought, whichever wall it was (like House_Upgrade)
@export var max_level := 5

## Upgrades bought for this wall (0 = never upgraded)
var level := 0

var is_destroyed: bool = false

@onready var animated_sprite: AnimatedSprite2D = $Sprite2D
@onready var health_bar: ProgressBar = %HealthBar
var damage_tween: Tween  # Add this 
## The painted wall is not centred in its 64x64 frame: x of its middle pixel
## column, unflipped and flipped. The HP bar (21 px wide) is centred on it.
const HEALTH_BAR_CENTER_X := -1.0
const HEALTH_BAR_CENTER_X_FLIPPED := 2.0
## Flash and shake of the HP bar when the wall takes damage
var health_bar_flash_tween: Tween
var health_bar_shake_tween: Tween
@onready var shader_material : ShaderMaterial = $Sprite2D.material
@onready var main_scene : Node = get_tree().current_scene
var heart_position_x : float

# menu item costs etc
var menu_item_ids = {
	"Wall_Upgrade": 0,
	"Wall_Destroy": 1,
	"Wall_Repair": 2
}


var menu_item_costs = {
	0: 0,  # Wall Upgrade cost
	1: 0,  # Wall Destroy cost
	2: 0   # Wall Repair cost
}

signal menu_item_selected(wall_id, cost, menu_item_type)


func _ready() -> void:
	add_to_group("walls")
	add_to_group("structures")
	_set_destroyed(false)
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	initiate_health(max_health)
	input_event.connect(_on_wall_input_event)
	heart_position_x = main_scene.heart.global_position.x

	update_costs()


func _process(delta: float) -> void:
	if global_position.x < heart_position_x:
		animated_sprite.flip_h = true  # Wall is left of heart, flip sprite
	else:
		animated_sprite.flip_h = false  # Wall is right of heart, normal orientation
	if not (health_bar_shake_tween and health_bar_shake_tween.is_running()):
		health_bar.position.x = _get_health_bar_x()


## Left edge of the HP bar, centred over the wall sprite
func _get_health_bar_x() -> float:
	var center_x := HEALTH_BAR_CENTER_X_FLIPPED if animated_sprite.flip_h else HEALTH_BAR_CENTER_X
	return center_x - floorf(health_bar.size.x / 2.0)


## Short flash and 1 px shake of the HP bar (pixel steps, no sub-pixel slide)
func _flash_health_bar() -> void:
	if health_bar_flash_tween:
		health_bar_flash_tween.kill()
	if health_bar_shake_tween:
		health_bar_shake_tween.kill()
	health_bar.modulate = Color(2.5, 2.5, 2.5, 1)
	health_bar_flash_tween = create_tween()
	health_bar_flash_tween.tween_property(health_bar, "modulate", Color.WHITE, 0.2)
	var base_x := _get_health_bar_x()
	health_bar_shake_tween = create_tween()
	for dx in [1.0, -1.0, 1.0, 0.0]:
		health_bar_shake_tween.tween_callback(func(): health_bar.position.x = base_x + dx).set_delay(0.04)


## Current prices from main (cost_data.tres)
func update_costs() -> void:
	# at max level the upgrade costs nothing (main reports the max level)
	menu_item_costs[0] = 0 if is_max_level() else main_scene.get_item_cost("Upgrade_Wall")
	menu_item_costs[1] = main_scene.get_item_cost("Destroy_Wall")
	menu_item_costs[2] = main_scene.get_item_cost("Repair_Wall")


func handle_ui_action(action_type:String) -> void:
	print("action_type: ", action_type)
	var menu_item_type : int = menu_item_ids.get(action_type, -1)
	print("menu item type:", menu_item_type)
	if menu_item_type == -1:
		print("Unknown wall action type: ", action_type)
		return
	
	var cost : int = menu_item_costs[menu_item_type]
	menu_item_selected.emit(wall_id, cost, action_type)


func _on_wall_input_event(viewport: Viewport, event: InputEvent, shape_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		# Left click focuses this wall
		print("Focus wall at index " + str(structure_index))
		main_scene.set_focus(main_scene.FocusType.WALL, structure_index)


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


func initiate_health(value: int) -> void:
	health_bar.max_value = max_health
	health_bar.value = value


## attacker: the enemy that hit (null if unknown)
func take_damage(amount: int, attacker: Node = null):
	if is_destroyed:
		return  # Can't damage a destroyed wall
	
	health_bar.value = max(health_bar.value - amount, 0)
	GameEvents.wall_damaged.emit(self, amount, attacker)
	_flash_health_bar()

	# Kill any existing tween before creating a new one
	if damage_tween:
		damage_tween.kill()
	
	# Reset to base color first, then flash
	animated_sprite.modulate = Color(1, 1, 1, 1)
	
	damage_tween = create_tween()
	damage_tween.tween_property(animated_sprite, "modulate", Color(3.0, 3.0, 3.0, 1), 0.1)
	damage_tween.tween_property(animated_sprite, "modulate", Color(1, 1, 1, 1), 0.1)

	if health_bar.value <= 0:
		_set_destroyed(true)

	if focused:
		main_scene.update_focused_wall_labels()


func _set_destroyed(destroyed: bool):
	is_destroyed = destroyed
	# $CollisionShape2D.set_deferred("disabled", destroyed)

	if destroyed:
		$Sprite2D.play("destroyed")
	else:
		$Sprite2D.play("default")  # or "intact"/"normal"


## cost_data items refunded when this wall is torn down, scaled by its health
## (no free repair by rebuilding)
func get_refund_items() -> Array[String]:
	return ["Wall"]


## The upgrades bought for this wall, refunded in full when it is torn down
## (like the upgrades of a house)
func get_upgrade_refund_items() -> Array[String]:
	var items : Array[String] = []
	for i in level:
		items.append("Upgrade_Wall")
	return items


## 0..1, scales the refund when the wall is torn down
func get_health_ratio() -> float:
	return clampf(float(health_bar.value) / float(max_health), 0.0, 1.0)


func repair(amount: int):
	heal(amount)


## Heal the wall by a specific amount (used by Worker foxlings)
func heal(amount: int) -> void:
	health_bar.value = min(health_bar.value + amount, max_health)

	if is_destroyed and health_bar.value > 0:
		_set_destroyed(false)

	# Flash green to indicate healing
	var tween = create_tween()
	tween.tween_property(animated_sprite, "modulate", Color(0.5, 1.5, 0.5, 1), 0.1)
	tween.tween_property(animated_sprite, "modulate", Color(1, 1, 1, 1), 0.1)


## Raises the max health and heals by the same amount (Bulwark card)
func add_max_health(amount: int) -> void:
	max_health += amount
	health_bar.max_value = max_health
	heal(amount)
	if focused:
		main_scene.update_focused_wall_labels()


func is_max_level() -> bool:
	return level >= max_level


## One upgrade: more max health, healed by the same amount
func upgrade_wall() -> void:
	if is_max_level():
		return
	level += 1
	add_max_health(upgrade_health)
	update_costs()


func rebuild():
	if is_destroyed:
		health_bar.value = max_health
		_set_destroyed(false)


func destroy() -> void: # destroyed by player not enemy
	remove_from_group("focusable_structures")
	queue_free()


func repair_wall() -> void:
	var repair_amount = int(repair_perc * max_health)
	health_bar.value = min(health_bar.value + repair_amount, max_health)

	# If wall was destroyed, restore it
	if is_destroyed and health_bar.value > 0:
		_set_destroyed(false)  # This already calls animated_sprite.play("default")

	# Flash green to indicate repair
	var tween = create_tween()
	tween.tween_property(animated_sprite, "modulate", Color(0.5, 1.5, 0.5, 1), 0.1)
	tween.tween_property(animated_sprite, "modulate", Color(1, 1, 1, 1), 0.1)
extends Area2D

# house id
var house_id : int
@export var max_foxlings : int = 5
var n_foxlings : int = 0
var foxlings: Array = []
var level : int = 1
## From this level on the house shows the animated tree house (level 1 + 2 upgrades)
const TREEHOUSE_LEVEL : int = 3
## Tree house sprite: 64x80 frames, content ends 2 px above the frame bottom
const TREEHOUSE_SPRITE_POS := Vector2(0, -38)
const TREEHOUSE_SHAPE_SIZE := Vector2(58, 74)
const TREEHOUSE_SHAPE_POS := Vector2(0, -37)
const TREEHOUSE_COUNT_OFFSET_TOP : float = -86.0
## Added to the workers' work area radius (PlayerStats.worker_work_radius) of
## this house once it is a tree house: the bigger house gets a bigger area
@export var treehouse_work_radius_bonus: float = 24.0
var game_world : Node2D

# id in the structures array in main.gd
var structure_index : int = -1
var focused: bool = false
## True while this house is the building preview (being placed)
var placing: bool = false
var work_area_display: WorkAreaDisplay

signal menu_item_selected(house_id, cost, menu_item_type)

@onready var main_scene : Node = get_tree().current_scene
@onready var shader_material : ShaderMaterial = $Sprite2D.material
@onready var foxling_number_label : Label = $FoxlingCount/FoxlingNumberLabel
@onready var sprite : AnimatedSprite2D = $Sprite2D

var foxling_scenes = {
	"Knight_Foxling": preload("res://scenes/knight_foxling.tscn"),
	"Worker_Foxling": preload("res://scenes/worker_foxling.tscn"),
	"Archer_Foxling": preload("res://scenes/archer_foxling.tscn")
}


var menu_item_ids = {
	"House_Upgrade": 0,
	"Knight_Foxling": 1,
	"Worker_Foxling": 2,
	"House_Destroy": 3,
	"House_Move": 4,
	"Archer_Foxling": 5
}


var menu_item_costs = {
	0: 0,  # House Upgrade cost
	1: 0,  # Knight Foxling cost
	2: 0,  # Worker Foxling cost
	3: 0,  # House Destroy cost
	4: 0,  # House Move cost (free)
	5: 0   # Archer Foxling cost
}


func _ready() -> void:

	input_event.connect(_on_house_input_event)

	# work area of this house's workers (behind the house sprite)
	work_area_display = WorkAreaDisplay.new()
	work_area_display.name = "WorkAreaDisplay"
	add_child(work_area_display)
	move_child(work_area_display, 0)
	_update_work_area_display()
	update_foxling_number_label()

	update_costs()


## Current prices from main (they grow with every unit bought, for all houses)
func update_costs() -> void:
	menu_item_costs[0] = main_scene.get_item_cost("House_Upgrade")
	menu_item_costs[1] = main_scene.get_item_cost("Knight_Foxling")
	menu_item_costs[2] = main_scene.get_item_cost("Worker_Foxling")
	menu_item_costs[5] = main_scene.get_item_cost("Archer_Foxling")


func handle_ui_action(action_type: String) -> void:
	var cost = menu_item_costs[menu_item_ids[action_type]]
	print("House ", house_id, " selected action: ", action_type, " with cost: ", cost)
	# Emit signal to main for coin checking and deduction
	menu_item_selected.emit(house_id, cost, action_type)


func set_focused(is_focused: bool) -> void:
	if focused == is_focused:
		return  # No change, skip animation

	focused = is_focused
	_update_work_area_display()

	if focused:
		show_outline()
	else:
		hide_outline()

	for foxling in foxlings:
		if is_instance_valid(foxling) and not foxling.is_queued_for_deletion() \
				and foxling.has_method("set_highlighted"):
			foxling.set_highlighted(focused)


## Called by main while this house is the building preview
func set_placing(is_placing: bool) -> void:
	placing = is_placing
	_update_work_area_display()


## Work area radius of this house's workers: the global radius (cards apply to
## every house), plus treehouse_work_radius_bonus from the tree house level on
func get_work_radius() -> float:
	var radius := WorkerFoxling.get_work_radius()
	if level >= TREEHOUSE_LEVEL:
		radius += treehouse_work_radius_bonus
	return radius


func _update_work_area_display() -> void:
	if work_area_display:
		work_area_display.visible = focused or placing


func _set_outline_thickness(thickness: float) -> void:
	shader_material.set_shader_parameter("thickness", thickness)


func show_outline() -> void:
	var tween = create_tween()
	tween.tween_method(_set_outline_thickness, 0.0, main_scene.focus_outline_thickness, 0.3) # animate to thickness 2.0 over 0.3 seconds


func hide_outline() -> void:
	var tween = create_tween()
	tween.tween_method(_set_outline_thickness, main_scene.focus_outline_thickness, 0.0, 0.2)


func _on_house_input_event(viewport: Viewport, event: InputEvent, shape_idx: int) -> void:
	if main_scene.building_mode:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		# Left click focuses this house
		print("Focus house " + str(house_id) + " at index " + str(structure_index))
		main_scene.set_focus(main_scene.FocusType.HOUSE, structure_index)


# func _show_menu_at_mouse() -> void:
# 	menu.position = get_global_mouse_position()
# 	menu.show()


func _on_menu_item_selected(id: int) -> void:
	var cost : int = menu_item_costs[id]
	match id:
		0:
			menu_item_selected.emit(house_id, cost, "House_Upgrade")
		1:
			menu_item_selected.emit(house_id, cost, "Knight_Foxling")
		2:
			menu_item_selected.emit(house_id, cost, "Worker_Foxling")




# func _create_item(type: String) -> void:
# 	match type:
# 		"House_Upgrade" : _upgrade_house()
# 		"Knight_Foxling", "Worker_Foxling": _spawn_foxling(type) 


## Whether the next upgrade enlarges this house's footprint (becoming a treehouse)
func will_grow_on_upgrade() -> bool:
	return level + 1 == TREEHOUSE_LEVEL


## World-space collision rectangle this house would occupy after its next upgrade
func get_next_upgrade_world_rect() -> Rect2:
	if will_grow_on_upgrade():
		var target_size := TREEHOUSE_SHAPE_SIZE * global_scale.abs()
		var target_center := to_global(TREEHOUSE_SHAPE_POS)
		return Rect2(target_center - target_size * 0.5, target_size)
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node and shape_node.shape is RectangleShape2D:
		var size := (shape_node.shape as RectangleShape2D).size * shape_node.global_scale.abs()
		return Rect2(shape_node.global_position - size * 0.5, size)
	return Rect2(global_position, Vector2.ZERO)


## Updates the home position of every living foxling after this house moved
func update_foxling_homes() -> void:
	var new_home := global_position + Vector2(0, -10)
	for foxling in foxlings:
		if is_instance_valid(foxling) and not foxling.is_queued_for_deletion():
			if foxling.has_method("set_home_position"):
				foxling.set_home_position(new_home)
			else:
				foxling.home_position = new_home


func _upgrade_house() -> void:
	print("upgrade house!")
	level += 1
	max_foxlings += 2
	update_foxling_number_label()
	if level == TREEHOUSE_LEVEL:
		_become_treehouse()
	Juice.squash_building(sprite)
	Juice.build_dust(sprite) # after _become_treehouse: as wide as the tree house


## Swap to the bigger animated tree house (sprite, click area, foxling counter)
func _become_treehouse() -> void:
	Juice.forget_base(sprite) # the squash base must be the new sprite position
	sprite.position = TREEHOUSE_SPRITE_POS
	sprite.play("stufe2")
	var shape_node : CollisionShape2D = $CollisionShape2D
	var rect := RectangleShape2D.new()  # own shape: the scene's one is shared by all houses
	rect.size = TREEHOUSE_SHAPE_SIZE
	shape_node.shape = rect
	shape_node.position = TREEHOUSE_SHAPE_POS
	var count : Control = $FoxlingCount
	var h := count.offset_bottom - count.offset_top
	count.offset_top = TREEHOUSE_COUNT_OFFSET_TOP
	count.offset_bottom = TREEHOUSE_COUNT_OFFSET_TOP + h

func _spawn_foxling(type : String) -> void:
	print("create a foxling of type ", type)
	if n_foxlings >= max_foxlings:
		print("Max foxlings reached for this house!")
		return
	
	var foxling : CharacterBody2D = foxling_scenes[type].instantiate()
	foxling.item_type = type
	foxling.game_world = game_world
	foxling.global_position = global_position + Vector2(0, -10)  # Spawn at the door
	if "home_house" in foxling:
		foxling.home_house = self  # workers read the work area radius of their house
	# get_tree().current_scene.add_child(foxling)
	game_world.add_child(foxling)
	Sfx.play(&"fx01")
	var foxling_sprite := foxling.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if foxling_sprite:
		Juice.pop_in(foxling_sprite, Juice.sprite_bottom_offset(foxling_sprite))
		Juice.build_dust(foxling_sprite, Juice.dust_foxling_mult)
	foxlings.append(foxling)
	n_foxlings += 1

	if type == "Worker_Foxling":
		foxling.coin_deposited.connect(main_scene._coin_entered_heart)

	if focused and foxling.has_method("set_highlighted"):
		foxling.set_highlighted(true)

	update_foxling_number_label()
	GameEvents.foxlings_changed.emit()


## Counts recruited foxlings of this house grouped by item_type
func get_foxling_counts() -> Dictionary:
	var counts := {
		"Knight_Foxling": 0,
		"Worker_Foxling": 0,
		"Archer_Foxling": 0,
	}
	for foxling in foxlings:
		if is_instance_valid(foxling) and not foxling.is_queued_for_deletion():
			var t: String = foxling.item_type
			if counts.has(t):
				counts[t] += 1
	return counts


## cost_data items refunded when this house is torn down: the house, its
## upgrades and its foxlings
func get_refund_items() -> Array[String]:
	var items : Array[String] = ["House"]
	for i in level - 1:
		items.append("House_Upgrade")
	for foxling in foxlings:
		if is_instance_valid(foxling) and not foxling.is_queued_for_deletion() \
				and foxling.item_type != "":
			items.append(foxling.item_type)
	return items


func update_foxling_number_label() -> void:
	# the fox icon next to the label is a TextureRect (the pixel font has no emoji)
	foxling_number_label.text = str(n_foxlings) + "/" + str(max_foxlings)


func destroy() -> void:
	for foxling in foxlings:
		if is_instance_valid(foxling):
			foxling.remove_from_group(&"foxlings")
			if foxling.has_method("cleanup"):
				foxling.cleanup()
			foxling.queue_free()
	foxlings.clear()
	GameEvents.foxlings_changed.emit()
	remove_from_group("focusable_structures")
	queue_free()

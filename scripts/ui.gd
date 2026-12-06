extends Control

@onready var wave_preview: WavePreview = $WavePreview
@onready var click_charge_display: ClickChargeDisplay = $ClickChargeDisplay
@onready var active_effects_bar: ActiveEffectsBar = $ActiveEffectsBar
## Coin icon left of the HUD coin counter (punched with it, Juice.coin_punch)
@onready var coin_icon: TextureRect = %CoinIcon
@onready var foxling_total_label: Label = %TotalCountLabel
@onready var foxling_knight_label: Label = %KnightCountLabel
@onready var foxling_worker_label: Label = %WorkerCountLabel
@onready var foxling_archer_label: Label = %ArcherCountLabel
@onready var house_action_section: Control = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection
@onready var house_foxling_counts_label: Label = %HouseFoxlingCountsLabel

signal action_button_pressed(action_type: String)
signal start_wave_pressed

# action type -> button, filled in _ready (used to lock actions during a wave)
var action_buttons: Dictionary = {}

@onready var upgrade_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer/UpgradeHouseButton
@onready var recruit_knight_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer2/RecruitKnightButton
@onready var recruit_worker_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer3/RecruitWorkerButton
@onready var recruit_archer_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer6/RecruitArcherButton
@onready var move_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer5/MoveHouseButton
@onready var destroy_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer4/DestroyHouse

# house menu cost labels
@onready var upgrade_house_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer/HBoxContainer/Label
@onready var upgrade_house_coin_icon: TextureRect = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer/HBoxContainer/TextureRect
@onready var recruit_knight_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer2/HBoxContainer/Label
@onready var recruit_worker_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer3/HBoxContainer/Label
@onready var recruit_archer_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer6/HBoxContainer/Label
@onready var destroy_house_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer4/HBoxContainer/Label

# var focused_structure_type : String = "Heart" # Default focused structure type

# Heart Menu Buttons
@onready var build_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer/BuildHouseButton
@onready var build_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer2/BuildWallButton
@onready var heal_heart_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer4/HealHeartButton
@onready var click_upgrade_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer5/ClickUpgradeButton

# Heart menu cost labels
@onready var build_house_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer/HBoxContainer/Label
@onready var build_wall_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer2/HBoxContainer/Label
@onready var heal_heart_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer4/HBoxContainer/Label
@onready var click_upgrade_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer5/HBoxContainer/Label
## Next to the price: click damage now and after the upgrade ("3 → 4")
@onready var click_damage_label: Label = %ClickDamageLabel


# Wall menu buttons
@onready var upgrade_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer/UpgradeWallButton
@onready var destroy_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer2/DestroyWallButton
@onready var repair_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer3/RepairWallButton
@onready var move_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer4/MoveWallButton

# Wall menu cost labels
@onready var upgrade_wall_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer/HBoxContainer/Label
@onready var destroy_wall_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer2/HBoxContainer/Label
@onready var repair_wall_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer3/HBoxContainer/Label


## Shows the gold a destroy button gives back ("+30")
func set_refund_label(label: Label, amount: int) -> void:
	label.text = "+" + str(amount)


# func _ready() -> void:

# 	# Connect button signals
# 	build_house_button.pressed.connect(_on_build_house_button_pressed)
# 	build_wall_button.pressed.connect(_on_build_wall_button_pressed)

## Destroy buttons: red text (tears something down). Their number is gold the
## player gets back, shown as "+N" in green so it does not read as a price.
const DESTROY_TEXT_COLOR := Color(0.9, 0.25, 0.2)
const REFUND_TEXT_COLOR := Color(0.1, 0.45, 0.1)


func _ready() -> void:
	for button in [destroy_house_button, destroy_wall_button]:
		for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(state, DESTROY_TEXT_COLOR)
	for label in [destroy_house_cost_label, destroy_wall_cost_label]:
		label.add_theme_color_override("font_color", REFUND_TEXT_COLOR)
	action_buttons = {
		# House action buttons
		"House_Upgrade": upgrade_house_button,
		"Knight_Foxling": recruit_knight_button,
		"Worker_Foxling": recruit_worker_button,
		"Archer_Foxling": recruit_archer_button,
		"House_Move": move_house_button,
		"House_Destroy": destroy_house_button,
		# Heart action buttons
		"House": build_house_button,
		"Wall": build_wall_button,
		"Heal": heal_heart_button,
		"Click_Upgrade": click_upgrade_button,
		# Wall action buttons
		"Wall_Upgrade": upgrade_wall_button,
		"Wall_Destroy": destroy_wall_button,
		"Wall_Repair": repair_wall_button,
		"Wall_Move": move_wall_button,
	}
	for action_type in action_buttons:
		action_buttons[action_type].pressed.connect(action_button_pressed.emit.bind(action_type))

	wave_preview.start_wave_pressed.connect(start_wave_pressed.emit)
	GameEvents.foxlings_changed.connect(_update_foxling_counts)
	house_action_section.visibility_changed.connect(_sync_house_counts_visibility)
	_sync_house_counts_visibility()
	_update_foxling_counts()


func _sync_house_counts_visibility() -> void:
	house_foxling_counts_label.visible = house_action_section.visible


## Updates the focused house's per-type foxling breakdown in the bottom panel
func set_house_foxling_counts(counts: Dictionary) -> void:
	var font: Font = house_foxling_counts_label.get_theme_font("font")
	var sep: String = " · " if font and font.has_char(0x00B7) else " | "
	house_foxling_counts_label.text = "Knight %d%sWorker %d%sArcher %d" % [
		int(counts.get("Knight_Foxling", 0)),
		sep,
		int(counts.get("Worker_Foxling", 0)),
		sep,
		int(counts.get("Archer_Foxling", 0)),
	]


## Recounts all living foxlings (total and per type) on GameEvents.foxlings_changed
func _update_foxling_counts() -> void:
	var counts := {
		"Knight_Foxling": 0,
		"Worker_Foxling": 0,
		"Archer_Foxling": 0,
	}
	var total := 0
	for node in get_tree().get_nodes_in_group(&"foxlings"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		total += 1
		var item_type: String = node.get("item_type") if node.get("item_type") != null else ""
		if counts.has(item_type):
			counts[item_type] += 1
	foxling_total_label.text = str(total)
	foxling_knight_label.text = str(counts["Knight_Foxling"])
	foxling_worker_label.text = str(counts["Worker_Foxling"])
	foxling_archer_label.text = str(counts["Archer_Foxling"])


## Shows the current and the next click damage next to the price ("3 → 4")
## and in the upgrade button's tooltip
func update_click_upgrade_info() -> void:
	var damage : int = GameManager.player_stats.click_damage
	click_upgrade_button.tooltip_text = "Click damage +1 (now %d)" % damage
	# the pixel font has no arrow glyph: fall back to "->"
	var font : Font = click_damage_label.get_theme_font("font")
	var arrow : String = " → " if font.has_char(0x2192) else "->"
	click_damage_label.text = "%d%s%d" % [damage, arrow, damage + 1]


## Shows "No space" (and a tooltip) when the focused house cannot grow on its
## next upgrade without touching another structure, or restores the normal cost.
func set_house_upgrade_blocked(blocked: bool, cost: int) -> void:
	if blocked:
		upgrade_house_cost_label.text = "No space"
		upgrade_house_cost_label.add_theme_color_override("font_color", DESTROY_TEXT_COLOR)
		upgrade_house_coin_icon.visible = false
		upgrade_house_button.tooltip_text = "Not enough space! Move this house or nearby structures."
	else:
		upgrade_house_cost_label.text = str(cost)
		upgrade_house_cost_label.remove_theme_color_override("font_color")
		upgrade_house_coin_icon.visible = true
		upgrade_house_button.tooltip_text = ""


## Disables every action button whose action is not allowed right now
## (is_allowed: Callable(action_type: String) -> bool). Only disables, the
## caller enables the buttons first.
func apply_action_lock(is_allowed: Callable) -> void:
	for action_type in action_buttons:
		if not is_allowed.call(action_type):
			action_buttons[action_type].disabled = true

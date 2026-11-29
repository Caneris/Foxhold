extends Control

@onready var wave_preview: WavePreview = $WavePreview
@onready var click_charge_display: ClickChargeDisplay = $ClickChargeDisplay
@onready var active_effects_bar: ActiveEffectsBar = $ActiveEffectsBar

signal action_button_pressed(action_type: String)
signal start_wave_pressed

# action type -> button, filled in _ready (used to lock actions during a wave)
var action_buttons: Dictionary = {}

@onready var upgrade_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer/UpgradeHouseButton
@onready var recruit_knight_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer2/RecruitKnightButton
@onready var recruit_worker_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer3/RecruitWorkerButton
@onready var recruit_thrower_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer6/RecruitThrowerButton
@onready var destroy_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer4/DestroyHouse

# house menu cost labels
@onready var upgrade_house_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer/HBoxContainer/Label
@onready var recruit_knight_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer2/HBoxContainer/Label
@onready var recruit_worker_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer3/HBoxContainer/Label
@onready var recruit_thrower_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer6/HBoxContainer/Label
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
		"Thrower_Foxling": recruit_thrower_button,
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
	}
	for action_type in action_buttons:
		action_buttons[action_type].pressed.connect(action_button_pressed.emit.bind(action_type))

	wave_preview.start_wave_pressed.connect(start_wave_pressed.emit)


## Shows the current and the next click damage next to the price ("3 → 4")
## and in the upgrade button's tooltip
func update_click_upgrade_info() -> void:
	var damage : int = GameManager.player_stats.click_damage
	click_upgrade_button.tooltip_text = "Click damage +1 (now %d)" % damage
	# the pixel font has no arrow glyph: fall back to "->"
	var font : Font = click_damage_label.get_theme_font("font")
	var arrow : String = " → " if font.has_char(0x2192) else "->"
	click_damage_label.text = "%d%s%d" % [damage, arrow, damage + 1]


## Disables every action button whose action is not allowed right now
## (is_allowed: Callable(action_type: String) -> bool). Only disables, the
## caller enables the buttons first.
func apply_action_lock(is_allowed: Callable) -> void:
	for action_type in action_buttons:
		if not is_allowed.call(action_type):
			action_buttons[action_type].disabled = true

extends Control

@onready var wave_preview: WavePreview = $WavePreview
@onready var click_charge_display: ClickChargeDisplay = $ClickChargeDisplay

signal action_button_pressed(action_type: String)
signal start_wave_pressed

# action type -> button, filled in _ready (used to lock actions during a wave)
var action_buttons: Dictionary = {}

@onready var upgrade_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer/UpgradeHouseButton
@onready var recruit_knight_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer2/RecruitKnightButton
@onready var recruit_collector_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer3/RecruitCollectorButton
@onready var recruit_builder_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer5/RecruitBuilderButton
@onready var recruit_thrower_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer6/RecruitThrowerButton
@onready var destroy_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer4/DestroyHouse

# house menu cost labels
@onready var upgrade_house_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer/HBoxContainer/Label
@onready var recruit_knight_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer2/HBoxContainer/Label
@onready var recruit_collector_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer3/HBoxContainer/Label
@onready var recruit_builder_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer5/HBoxContainer/Label
@onready var recruit_thrower_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer6/HBoxContainer/Label
@onready var destroy_house_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection/VBoxContainer4/HBoxContainer/Label

# var focused_structure_type : String = "Heart" # Default focused structure type

# Heart Menu Buttons
@onready var build_house_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer/BuildHouseButton
@onready var build_tower_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer3/BuildTowerButton
@onready var build_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer2/BuildWallButton
@onready var heal_heart_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer4/HealHeartButton
@onready var click_upgrade_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer5/ClickUpgradeButton

# Heart menu cost labels
@onready var build_house_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer/HBoxContainer/Label
@onready var build_tower_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer3/HBoxContainer/Label
@onready var build_wall_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer2/HBoxContainer/Label
@onready var heal_heart_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer4/HBoxContainer/Label
@onready var click_upgrade_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection/VBoxContainer5/HBoxContainer/Label


# Wall menu buttons
@onready var upgrade_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer/UpgradeWallButton
@onready var destroy_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer2/DestroyWallButton
@onready var repair_wall_button: Button = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer3/RepairWallButton

# Wall menu cost labels
@onready var upgrade_wall_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer/HBoxContainer/Label
@onready var destroy_wall_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer2/HBoxContainer/Label
@onready var repair_wall_cost_label: Label = $BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection/VBoxContainer3/HBoxContainer/Label


# func _ready() -> void:

# 	# Connect button signals
# 	build_house_button.pressed.connect(_on_build_house_button_pressed)
# 	build_tower_button.pressed.connect(_on_build_tower_button_pressed)
# 	build_wall_button.pressed.connect(_on_build_wall_button_pressed)

func _ready() -> void:
	action_buttons = {
		# House action buttons
		"House_Upgrade": upgrade_house_button,
		"Knight_Foxling": recruit_knight_button,
		"Collector_Foxling": recruit_collector_button,
		"Builder_Foxling": recruit_builder_button,
		"Thrower_Foxling": recruit_thrower_button,
		"House_Destroy": destroy_house_button,
		# Heart action buttons
		"House": build_house_button,
		"Tower": build_tower_button,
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


## Shows the current click damage in the upgrade button's tooltip
func update_click_upgrade_info() -> void:
	var damage : int = GameManager.player_stats.click_damage
	click_upgrade_button.tooltip_text = "Click damage +1 (now %d)" % damage


## Disables every action button whose action is not allowed right now
## (is_allowed: Callable(action_type: String) -> bool). Only disables, the
## caller enables the buttons first.
func apply_action_lock(is_allowed: Callable) -> void:
	for action_type in action_buttons:
		if not is_allowed.call(action_type):
			action_buttons[action_type].disabled = true

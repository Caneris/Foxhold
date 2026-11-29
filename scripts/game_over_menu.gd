extends Control
## Game over overlay inside the game scene. Runs while the tree is paused
## (process_mode = ALWAYS) and reports the player's choice via signals.

signal main_menu_pressed
signal restart_pressed

@onready var waves_label: Label = %WavesLabel
## One line per effect card of the run (hidden without effect cards)
@onready var stats_label: Label = %StatsLabel
@onready var main_menu_button: Button = %MainMenuButton
@onready var restart_button: Button = %RestartButton


func _ready() -> void:
	hide()
	MenuFocus.link_vertical([main_menu_button, restart_button])
	main_menu_button.pressed.connect(main_menu_pressed.emit)
	restart_button.pressed.connect(restart_pressed.emit)


func open(waves_survived: int, effect_stats: PackedStringArray = []) -> void:
	waves_label.text = "Waves survived: %d" % waves_survived
	stats_label.text = "\n".join(effect_stats)
	stats_label.visible = not effect_stats.is_empty()
	show()
	main_menu_button.grab_focus()

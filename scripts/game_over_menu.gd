extends Control
## Game over overlay inside the game scene. Runs while the tree is paused
## (process_mode = ALWAYS) and reports the player's choice via signals.

signal main_menu_pressed
signal restart_pressed

@onready var waves_label: Label = %WavesLabel
@onready var main_menu_button: Button = %MainMenuButton
@onready var restart_button: Button = %RestartButton


func _ready() -> void:
	hide()
	MenuFocus.link_vertical([main_menu_button, restart_button])
	main_menu_button.pressed.connect(main_menu_pressed.emit)
	restart_button.pressed.connect(restart_pressed.emit)


func open(waves_survived: int) -> void:
	waves_label.text = "Waves survived: %d" % waves_survived
	show()
	main_menu_button.grab_focus()

extends Control
## Pause overlay inside the game scene (opened with Esc). Runs while the tree
## is paused (process_mode = ALWAYS) and reports the player's choice via signals.

signal resume_pressed
signal restart_pressed
signal main_menu_pressed

@onready var resume_button: Button = %ResumeButton
@onready var restart_button: Button = %RestartButton
@onready var main_menu_button: Button = %MainMenuButton


func _ready() -> void:
	hide()
	MenuFocus.link_vertical([resume_button, restart_button, main_menu_button])
	resume_button.pressed.connect(resume_pressed.emit)
	restart_button.pressed.connect(restart_pressed.emit)
	main_menu_button.pressed.connect(main_menu_pressed.emit)


func _unhandled_input(event: InputEvent) -> void:
	# Esc (or controller Start / "B") closes the menu again
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		resume_pressed.emit()


func open() -> void:
	show()
	resume_button.grab_focus()


func close() -> void:
	hide()
	# don't leave a menu button focused, the arrow keys belong to the game again
	get_viewport().gui_release_focus()

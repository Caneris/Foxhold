extends Control
## Pause overlay inside the game scene (opened with Esc). Runs while the tree
## is paused (process_mode = ALWAYS) and reports the player's choice via signals.

signal resume_pressed
signal restart_pressed
signal main_menu_pressed

@onready var pause_page: Control = %CenterContainer
@onready var settings_screen: Control = %SettingsScreen
@onready var resume_button: Button = %ResumeButton
@onready var settings_button: Button = %SettingsButton
@onready var restart_button: Button = %RestartButton
@onready var main_menu_button: Button = %MainMenuButton


func _ready() -> void:
	hide()
	settings_screen.hide()
	MenuFocus.link_vertical([resume_button, settings_button, restart_button, main_menu_button])
	resume_button.pressed.connect(resume_pressed.emit)
	settings_button.pressed.connect(_on_settings_pressed)
	restart_button.pressed.connect(restart_pressed.emit)
	main_menu_button.pressed.connect(main_menu_pressed.emit)
	settings_screen.back_pressed.connect(_on_settings_back_pressed)


func _unhandled_input(event: InputEvent) -> void:
	# Esc (or controller Start / "B") closes the menu again (when not in settings)
	if visible and not settings_screen.visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		resume_pressed.emit()


func open() -> void:
	settings_screen.hide()
	pause_page.show()
	show()
	resume_button.grab_focus()


func close() -> void:
	settings_screen.hide()
	pause_page.show()
	hide()
	# don't leave a menu button focused, the arrow keys belong to the game again
	get_viewport().gui_release_focus()


func _on_settings_pressed() -> void:
	pause_page.hide()
	settings_screen.open()


func _on_settings_back_pressed() -> void:
	settings_screen.hide()
	pause_page.show()
	settings_button.grab_focus()

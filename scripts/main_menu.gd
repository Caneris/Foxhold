"""
Main menu: the first scene after launch. Switches between the menu page and
the instructions screen and hands scene changes over to the GameManager.
"""

extends Control

@onready var menu_page: Control = %MenuPage
@onready var instructions_screen: Control = %InstructionsScreen
@onready var settings_screen: Control = %SettingsScreen
@onready var start_button: Button = %StartButton
@onready var instructions_button: Button = %InstructionsButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton


func _ready() -> void:
	MenuFocus.link_vertical([start_button, instructions_button, settings_button, quit_button])

	start_button.pressed.connect(_on_start_pressed)
	instructions_button.pressed.connect(_on_instructions_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	instructions_screen.back_pressed.connect(_on_instructions_back_pressed)
	settings_screen.back_pressed.connect(_on_settings_back_pressed)

	_show_menu_page()


func _show_menu_page() -> void:
	instructions_screen.hide()
	settings_screen.hide()
	menu_page.show()
	start_button.grab_focus()


func _on_start_pressed() -> void:
	GameManager.start_game()


func _on_instructions_pressed() -> void:
	menu_page.hide()
	instructions_screen.open()


func _on_instructions_back_pressed() -> void:
	_show_menu_page()
	# return focus to the button that opened the instructions
	instructions_button.grab_focus()


func _on_settings_pressed() -> void:
	menu_page.hide()
	settings_screen.open()


func _on_settings_back_pressed() -> void:
	_show_menu_page()
	settings_button.grab_focus()


func _on_quit_pressed() -> void:
	GameManager.quit_game()

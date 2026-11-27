extends Control
## Instructions screen shown from the main menu. Emits back_pressed so the
## owning menu decides where to go.

signal back_pressed

@onready var back_button: Button = %BackButton


func _ready() -> void:
	MenuFocus.link_vertical([back_button])
	back_button.pressed.connect(back_pressed.emit)


func _unhandled_input(event: InputEvent) -> void:
	# Escape / controller "B" also leaves the screen
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_pressed.emit()


func open() -> void:
	show()
	back_button.grab_focus()

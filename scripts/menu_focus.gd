class_name MenuFocus
extends RefCounted
## Helpers for keyboard/controller navigation in menus.


## Links the buttons of a vertical menu in a loop (up/down and Tab wrap around)
## and keeps focus inside the list, so it never jumps to controls outside the
## menu (e.g. the HUD buttons behind the game over menu). Hovering a button
## with the mouse focuses it, so mouse and keyboard never highlight two buttons.
static func link_vertical(buttons: Array[Button]) -> void:
	var n := buttons.size()
	for i in range(n):
		var button := buttons[i]
		var previous_path := button.get_path_to(buttons[(i - 1 + n) % n])
		var next_path := button.get_path_to(buttons[(i + 1) % n])
		var self_path := button.get_path_to(button)
		button.focus_mode = Control.FOCUS_ALL
		button.focus_neighbor_top = previous_path
		button.focus_neighbor_bottom = next_path
		button.focus_neighbor_left = self_path
		button.focus_neighbor_right = self_path
		button.focus_previous = previous_path
		button.focus_next = next_path
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(func() -> void: Sfx.play(&"ui02"))


## Like link_vertical, for a row of buttons: left/right (and Tab) wrap around,
## up/down stay on the button.
static func link_horizontal(buttons: Array[Button]) -> void:
	var n := buttons.size()
	for i in range(n):
		var button := buttons[i]
		var previous_path := button.get_path_to(buttons[(i - 1 + n) % n])
		var next_path := button.get_path_to(buttons[(i + 1) % n])
		var self_path := button.get_path_to(button)
		button.focus_mode = Control.FOCUS_ALL
		button.focus_neighbor_left = previous_path
		button.focus_neighbor_right = next_path
		button.focus_neighbor_top = self_path
		button.focus_neighbor_bottom = self_path
		button.focus_previous = previous_path
		button.focus_next = next_path
		button.mouse_entered.connect(button.grab_focus)

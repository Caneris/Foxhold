extends Control
## Settings screen shown from the main menu or pause menu.
## Runs while paused (PROCESS_MODE_ALWAYS) and emits back_pressed when closed.

signal back_pressed

@onready var sfx_slider: HSlider = %SfxSlider
@onready var sfx_value_label: Label = %SfxValueLabel
@onready var back_button: Button = %BackButton

var _dragging: bool = false
var _initializing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_focus()

	sfx_slider.drag_started.connect(_on_sfx_drag_started)
	sfx_slider.drag_ended.connect(_on_sfx_drag_ended)
	sfx_slider.value_changed.connect(_on_sfx_value_changed)
	back_button.pressed.connect(_on_back_pressed)

	_sync_from_sfx()


func _setup_focus() -> void:
	var slider_to_back := sfx_slider.get_path_to(back_button)
	var back_to_slider := back_button.get_path_to(sfx_slider)
	var back_self := back_button.get_path_to(back_button)

	sfx_slider.focus_mode = Control.FOCUS_ALL
	sfx_slider.focus_neighbor_top = slider_to_back
	sfx_slider.focus_neighbor_bottom = slider_to_back
	sfx_slider.focus_previous = slider_to_back
	sfx_slider.focus_next = slider_to_back
	sfx_slider.mouse_entered.connect(sfx_slider.grab_focus)

	back_button.focus_mode = Control.FOCUS_ALL
	back_button.focus_neighbor_top = back_to_slider
	back_button.focus_neighbor_bottom = back_to_slider
	back_button.focus_neighbor_left = back_self
	back_button.focus_neighbor_right = back_self
	back_button.focus_previous = back_to_slider
	back_button.focus_next = back_to_slider
	back_button.mouse_entered.connect(back_button.grab_focus)


func _unhandled_input(event: InputEvent) -> void:
	# Escape / controller "B" closes settings without closing the parent pause menu.
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		_close_and_emit_back()


func open() -> void:
	_sync_from_sfx()
	show()
	sfx_slider.grab_focus()


func _sync_from_sfx() -> void:
	_initializing = true
	sfx_slider.value = Sfx.sfx_volume_percent
	_update_value_label(sfx_slider.value)
	_initializing = false


func _update_value_label(value: float) -> void:
	sfx_value_label.text = "%d%%" % roundi(value)


func _on_sfx_drag_started() -> void:
	_dragging = true


func _on_sfx_drag_ended(value_changed: bool) -> void:
	_dragging = false
	if value_changed:
		Sfx.play(&"ui02")


func _on_sfx_value_changed(value: float) -> void:
	_update_value_label(value)
	Sfx.set_sfx_volume_percent(value)
	# Keyboard / controller step change plays a preview sound immediately;
	# mouse drag waits for drag_ended so it doesn't spam while dragging.
	if not _dragging and not _initializing:
		Sfx.play(&"ui02")


func _on_back_pressed() -> void:
	Sfx.play(&"ui02")
	_close_and_emit_back()


func _close_and_emit_back() -> void:
	Sfx.save_settings()
	back_pressed.emit()

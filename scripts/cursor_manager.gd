extends Node
## Custom mouse cursor (autoload "CursorManager").
##
## Uses the hardware cursor via Input.set_custom_mouse_cursor, so there is no
## frame of lag. The hardware cursor is NOT scaled by the stretch mode, so the
## 1x art is scaled here by hand to the on-screen size of one game pixel
## (SubViewport is 640x360, so at 1080p one art pixel = 3x3 screen pixels).
##
## Textures: res://assets/ui/cursor/cursor_*.png, 11x14 px at 1x, cut from
## res://assets/UiSprites/medieval.png (arrow block, second-to-last row).
## All four share the same box, the arrow tip is at HOTSPOT_1X. Colours are
## from the project palette (Sweetie 16 subset).
##
## States, highest priority first (see _compute_state):
##   PRESSED   left button held (shown at least PRESSED_MIN_TIME, also while
##             holding to attack or dragging a coin)
##   DISABLED  over a disabled button, or over the game world while a wave runs
##             and no click charge is left (reported by main.gd)
##   HOVER     over an enabled button (menus, HUD, upgrade cards), or over a
##             living enemy or a grabbable coin in the game world (main.gd)
##   NORMAL    everything else (also while placing/moving a building)
## Buttons are checked here for every scene; the game world parts come from
## main.gd via set_world_hover, because only main knows the game world.

enum CursorState { NORMAL, HOVER, PRESSED, DISABLED }

const TEXTURE_PATHS: Dictionary[CursorState, String] = {
	CursorState.NORMAL: "res://assets/ui/cursor/cursor_normal.png",
	CursorState.HOVER: "res://assets/ui/cursor/cursor_hover.png",
	CursorState.PRESSED: "res://assets/ui/cursor/cursor_pressed.png",
	CursorState.DISABLED: "res://assets/ui/cursor/cursor_disabled.png",
}
## Arrow tip in 1x art pixels
const HOTSPOT_1X := Vector2i(0, 0)
## Game resolution (SubViewport size); one game pixel = window / this
const GAME_RESOLUTION := Vector2(640.0, 360.0)
## Hardware cursors should stay <= 128x128 (hard limit 256x256)
const MAX_CURSOR_SIZE := 128
## Seconds PRESSED stays visible after a press, so even a very quick click shows
const PRESSED_MIN_TIME := 0.08

## Cursor size in game pixels per art pixel: the automatic scale is
## (size of one game pixel on screen) * size_multiplier. 2 = 66x84 px at 1080p.
@export var size_multiplier: int = 2
## Scale factor for the cursor art. 0 = automatic (see size_multiplier),
## any value > 0 forces that factor (still clamped to MAX_CURSOR_SIZE).
@export var scale_override: int = 0

var _source_images: Dictionary[CursorState, Image] = {}
var _textures: Dictionary[CursorState, ImageTexture] = {}
var _hotspot := Vector2.ZERO
var _scale: int = 0
var _current_state := CursorState.NORMAL
## false until the first set_state, so the first call always applies
var _has_state := false

var _mouse_held := false
## Time.get_ticks_msec() until which PRESSED is shown at least
var _pressed_until_msec: int = 0
## Reported by main.gd every physics frame, see set_world_hover
var _world_hover := false
var _world_no_charge := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for state: CursorState in TEXTURE_PATHS:
		var tex := load(TEXTURE_PATHS[state]) as Texture2D
		if tex == null:
			push_error("CursorManager: missing cursor texture %s" % TEXTURE_PATHS[state])
			continue
		_source_images[state] = tex.get_image()
	if _source_images.is_empty():
		return
	get_window().size_changed.connect(_on_window_size_changed)
	_rebuild_textures()
	set_state(CursorState.NORMAL)


## Called by main.gd every physics frame: `hover` = a living enemy or a
## grabbable coin is under the cursor, `no_charge` = the cursor is over the game
## world while a wave runs and no click charge is left.
## Pass (false, false) when the cursor is not over the game world.
func set_world_hover(hover: bool, no_charge: bool) -> void:
	_world_hover = hover
	_world_no_charge = no_charge


func _input(event: InputEvent) -> void:
	# only watches the button, the event is never marked as handled
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_mouse_held = mb.pressed
	if mb.pressed:
		_pressed_until_msec = Time.get_ticks_msec() + roundi(PRESSED_MIN_TIME * 1000.0)


func _process(_delta: float) -> void:
	# a release outside the window may never arrive
	if _mouse_held and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_mouse_held = false
	set_state(_compute_state())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_mouse_held = false
		_pressed_until_msec = 0


func _compute_state() -> CursorState:
	if _mouse_held or Time.get_ticks_msec() < _pressed_until_msec:
		return CursorState.PRESSED
	var button := _get_hovered_button()
	if button and button.disabled:
		return CursorState.DISABLED
	# main does not update the world parts while the tree is paused
	var world_valid := not get_tree().paused
	if world_valid and _world_no_charge:
		return CursorState.DISABLED
	if button or (world_valid and _world_hover):
		return CursorState.HOVER
	return CursorState.NORMAL


## The button under the cursor (the hovered control or one of its parents,
## e.g. a label inside a card that passes the mouse on), or null
func _get_hovered_button() -> BaseButton:
	var node: Node = get_viewport().gui_get_hovered_control()
	while node is Control:
		if node is BaseButton:
			return node as BaseButton
		node = node.get_parent()
	return null


## Shows the cursor for `state`. Only calls into the OS when the state changes.
func set_state(state: CursorState) -> void:
	if _has_state and state == _current_state:
		return
	_current_state = state
	_has_state = true
	_apply_cursor()


func _on_window_size_changed() -> void:
	if _rebuild_textures():
		_apply_cursor()


## Recomputes the scale and rebuilds the scaled textures.
## Returns true if the scale changed.
func _rebuild_textures() -> bool:
	var s := _compute_scale()
	if s == _scale:
		return false
	_scale = s
	_textures.clear()
	for state: CursorState in _source_images:
		var img := _source_images[state].duplicate() as Image
		img.resize(img.get_width() * s, img.get_height() * s, Image.INTERPOLATE_NEAREST)
		_textures[state] = ImageTexture.create_from_image(img)
	_hotspot = Vector2(HOTSPOT_1X * s)
	return true


func _compute_scale() -> int:
	var s := scale_override
	if s <= 0:
		var win := Vector2(get_window().size)
		s = floori(minf(win.x / GAME_RESOLUTION.x, win.y / GAME_RESOLUTION.y)) * size_multiplier
	var biggest_side := 1
	for img: Image in _source_images.values():
		biggest_side = maxi(biggest_side, maxi(img.get_width(), img.get_height()))
	return clampi(s, 1, maxi(1, floori(float(MAX_CURSOR_SIZE) / biggest_side)))


func _apply_cursor() -> void:
	if not _has_state or not _textures.has(_current_state):
		return
	# Only CURSOR_ARROW is used in this project (no mouse_default_cursor_shape set anywhere)
	Input.set_custom_mouse_cursor(_textures[_current_state], Input.CURSOR_ARROW, _hotspot)

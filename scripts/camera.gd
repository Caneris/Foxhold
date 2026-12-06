extends Camera2D

@export var pan_speed: float = 300.0
@export var floor_left: float = -320.0
@export var floor_right: float = 960.0
@export var floor_y: float = 300.0  # world Y position of the floor
@export var ui_height: float = 81.0  # height of bottom UI panel in pixels

## Discrete zoom steps (pixel art), from far out to close in. Single source of
## truth for min/max zoom.
@export var zoom_levels: Array[float] = [1.0, 2.0]
## Index into zoom_levels used at start. Also the furthest the player can zoom
## out: levels below this index are never used.
@export var start_zoom_index: int = 0
@export var zoom_duration: float = 0.3
@export var zoom_trans: Tween.TransitionType = Tween.TRANS_QUAD
@export var zoom_ease: Tween.EaseType = Tween.EASE_OUT
## Snap X to the screen-pixel grid when a zoom finishes.
@export var snap_after_zoom: bool = false

@export_group("Shake")
## Largest shake offset in world pixels (at trauma 1)
@export var shake_max_offset := Vector2(6, 4)
## Trauma lost per real second
@export var shake_decay: float = 2.5
@export_group("")

var target_zoom_index: int = 0
var zoom_tween: Tween
## Screenshake trauma 0..1 (Juice.shake -> shake()); the offset grows with trauma^2
var trauma: float = 0.0

# Zoom anchor: world X under the cursor and the cursor's screen X, captured at zoom start.
var _anchor_world_x: float = 0.0
var _anchor_screen_x: float = 0.0


func _ready() -> void:
	add_to_group("camera")
	target_zoom_index = clampi(start_zoom_index, 0, zoom_levels.size() - 1)
	var z: float = zoom_levels[target_zoom_index]
	zoom = Vector2(z, z)
	_update_y()
	_clamp_position()


func _process(delta: float) -> void:
	var pan_direction := 0.0

	# Keyboard panning only (no mouse edge panning)
	if Input.is_action_pressed("camera_left"):
		pan_direction -= 1.0
	if Input.is_action_pressed("camera_right"):
		pan_direction += 1.0

	# Keyboard zoom
	if Input.is_action_just_pressed("zoom_in"):
		_adjust_zoom(1.0)
	if Input.is_action_just_pressed("zoom_out"):
		_adjust_zoom(-1.0)

	# Apply panning (scale by inverse zoom so pan feels consistent)
	if pan_direction != 0.0:
		var pan_amount: float = pan_direction * pan_speed * delta / zoom.x
		if _is_zooming():
			# Shift the zoom anchor instead of position, so pan and zoom don't fight.
			_anchor_world_x += pan_amount
			_apply_zoom_frame(zoom.x)
		else:
			position.x += pan_amount
			_clamp_position()

	# Always keep Y anchored to floor (must be after any position changes)
	_update_y()
	_update_shake(delta)


## Adds screenshake trauma (called by Juice.shake through the "camera" group)
func shake(amount: float) -> void:
	trauma = minf(trauma + amount, 1.0)


## Shakes through offset only (position is clamped and tied to the floor), in
## whole world pixels, on real time so it keeps going during a hitstop.
func _update_shake(delta: float) -> void:
	if trauma <= 0.0:
		offset = Vector2.ZERO
		return
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	var s := trauma * trauma
	# at least 1 px amplitude while shaking: small trauma would round to nothing
	var amplitude := (shake_max_offset * s).max(Vector2.ONE)
	var shake_offset := (Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * amplitude).round()
	# never show anything beyond the level's left/right edges
	var view_width: float = get_viewport_rect().size.x / zoom.x
	var max_x: float = floor_right - view_width
	if max_x < floor_left:
		shake_offset.x = 0.0
	else:
		shake_offset.x = clampf(shake_offset.x, ceilf(floor_left - position.x), floorf(max_x - position.x))
	offset = shake_offset
	trauma = maxf(trauma - shake_decay * real_delta, 0.0)

func _unhandled_input(event: InputEvent) -> void:
	# Mouse wheel zoom
	if event is InputEventMouseButton and event.is_pressed():
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_adjust_zoom(1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_adjust_zoom(-1.0)

	# Trackpad pinch zoom
	if event is InputEventPanGesture:
		_adjust_zoom(-1.0 * float(sign(event.delta.y)))


func _adjust_zoom(direction: float) -> void:
	var old_index := target_zoom_index

	if direction > 0 and target_zoom_index < zoom_levels.size() - 1:
		target_zoom_index += 1
	elif direction < 0 and target_zoom_index > _get_min_zoom_index():
		target_zoom_index -= 1

	if old_index == target_zoom_index:
		return

	if zoom_tween and zoom_tween.is_valid():
		zoom_tween.kill()

	# Remember the cursor once, from the camera's current state.
	# anchor_mode = 0 (top-left): screen = (world - position) * zoom
	var viewport_width: float = get_viewport_rect().size.x
	_anchor_screen_x = clampf(get_viewport().get_mouse_position().x, 0.0, viewport_width)
	_anchor_world_x = position.x + _anchor_screen_x / zoom.x

	zoom_tween = create_tween()
	zoom_tween.tween_method(_apply_zoom_frame, zoom.x, zoom_levels[target_zoom_index], zoom_duration) \
		.set_trans(zoom_trans).set_ease(zoom_ease)
	zoom_tween.tween_callback(_on_zoom_finished)


# Applies one zoom value and keeps the anchored world point under the cursor.
func _apply_zoom_frame(z: float) -> void:
	zoom = Vector2(z, z)
	position.x = _anchor_world_x - _anchor_screen_x / z
	_update_y()
	_clamp_position()

func _on_zoom_finished() -> void:
	if snap_after_zoom:
		position.x = roundf(position.x * zoom.x) / zoom.x
		_clamp_position()


## Furthest out zoom level the player may use: the start zoom
func _get_min_zoom_index() -> int:
	return clampi(start_zoom_index, 0, zoom_levels.size() - 1)


func _is_zooming() -> bool:
	return zoom_tween != null and zoom_tween.is_running()


func _update_y() -> void:
	# Position floor_y at screen position just above the UI panel
	# Formula: (floor_y - position.y) * zoom = viewport_height - ui_height
	var visible_height: float = get_viewport_rect().size.y - ui_height
	position.y = floor_y - (visible_height / zoom.y)


func _clamp_position() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	var view_width: float = viewport_size.x / zoom.x

	# Clamp X so visible area stays within floor bounds.
	# If the view is wider than the level, keep it centered instead of flipping.
	var max_x: float = floor_right - view_width
	if max_x < floor_left:
		position.x = (floor_left + floor_right - view_width) / 2.0
	else:
		position.x = clampf(position.x, floor_left, max_x)

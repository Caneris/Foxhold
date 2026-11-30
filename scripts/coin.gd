extends RigidBody2D

signal clicked

var dragging : bool = false
var throwing : bool = false

var last_position : Vector2
var throw_velocity : Vector2

var drag_offset := Vector2.ZERO

## Coins this coin is worth when it reaches the heart (set by the enemy that
## dropped it, see coin_value on the enemies)
@export var value : int = 1

## Seconds until the coin disappears (0 = never). It blinks during the last
## blink_time seconds. The time stands still while the coin is carried by a
## worker or dragged by the player (both freeze it).
@export var lifetime : float = 0.0
@export var blink_time : float = 2.0
var _time_left : float = 0.0

@export var max_throw_speed : float = 150.0
@export var min_throw_speed : float = 100.0

## Grab area for the mouse, as large as the coin used to be (22x22): the coin
## is drawn at 1x now (11 px, like its physics shape), grabbing it must not get
## harder. Layer 8 is only used for this picking, nothing collides with it.
@onready var pick_area: Area2D = $PickArea

func _ready() -> void:
	# only pick_area takes clicks: the viewport delivers a click to the first
	# hit object only, a pickable body would swallow it
	input_pickable = false
	set_grabbable(true)
	pick_area.input_event.connect(_on_pick_area_input_event)
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	_time_left = lifetime

## Whether the player can grab the coin (off while a worker carries it)
func set_grabbable(grabbable: bool) -> void:
	pick_area.input_pickable = grabbable

func _on_pick_area_input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.is_pressed():
			clicked.emit(self)

func _process(delta: float) -> void:
	if lifetime <= 0.0:
		return
	if freeze or get_parent() is BaseFoxling: # held: no ageing, fully visible
		modulate.a = 1.0
		return
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
	elif _time_left < blink_time:
		# blink faster towards the end
		var speed : float = lerpf(4.0, 12.0, 1.0 - _time_left / blink_time)
		modulate.a = 0.25 if fmod(_time_left * speed, 1.0) < 0.5 else 1.0
	else:
		modulate.a = 1.0

func _physics_process(delta: float) -> void:
	if dragging:
		var current_pos : Vector2 = get_global_mouse_position()
		if last_position != Vector2.ZERO:
			throw_velocity = ((current_pos - last_position) / delta).limit_length(max_throw_speed)
		last_position = current_pos
		global_transform.origin = current_pos
		# global_transform.origin = get_global_mouse_position()
	else:
		if linear_velocity.length() > max_throw_speed and throwing:
			linear_velocity = linear_velocity.normalized() * max_throw_speed

func pick_up() -> void:
	if dragging:
		return
	freeze = true
	dragging = true
	throwing = false
	collision_layer = 0
	
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0

func drop(impulse = Vector2.ZERO) -> void:
	# impulse = impulse.limit_length(max_throw_speed)
	print("DROP")
	if dragging:
		freeze = false
		if throw_velocity.length() > min_throw_speed:
			throwing = true
			apply_central_impulse(throw_velocity*mass)
		dragging = false
		throw_velocity = Vector2.ZERO

		# Restore collision after physics has a frame to apply the impulse
		await get_tree().physics_frame
		collision_layer = 8

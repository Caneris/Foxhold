extends RigidBody2D

signal clicked
## The coin starts its arc to the heart (after the delay of collect_to)
signal flight_started(coin)
## The coin arrived in the heart after collect_to (main credits it)
signal collected(coin)

## Coins this coin is worth when it reaches the heart (set by the enemy that
## dropped it, see coin_value on the enemies)
@export var value : int = 1

## Seconds until the coin disappears (0 = never). It blinks during the last
## blink_time seconds. The time stands still while the coin is carried by a
## worker or flies to the heart (both freeze it).
@export var lifetime : float = 0.0
@export var blink_time : float = 2.0
var _time_left : float = 0.0

## Flying to the heart (collect_to): no physics, no picking, workers ignore it
var is_flying : bool = false
var _flight_start := Vector2.ZERO
var _flight_control := Vector2.ZERO
var _flight_target := Vector2.ZERO

## Grab area for the mouse, as large as the coin used to be (22x22): the coin
## is drawn at 1x now (11 px, like its physics shape), grabbing it must not get
## harder. Layer 8 is only used for this picking, nothing collides with it.
@onready var pick_area: Area2D = $PickArea
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready() -> void:
	# only pick_area takes clicks: the viewport delivers a click to the first
	# hit object only, a pickable body would swallow it
	input_pickable = false
	set_grabbable(true)
	pick_area.input_event.connect(_on_pick_area_input_event)
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	_time_left = lifetime

## Whether the player can collect the coin (off while a worker carries it or
## while it flies)
func set_grabbable(grabbable: bool) -> void:
	pick_area.input_pickable = grabbable

func _on_pick_area_input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.is_pressed():
			clicked.emit(self)

func _process(delta: float) -> void:
	if lifetime <= 0.0:
		return
	if freeze or get_parent() is BaseFoxling: # held or flying: no ageing, fully visible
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

## Flies to target (global) on a quadratic Bezier arc arc_height px above the
## middle, speeding up towards the end, then emits collected. Physics and
## picking are off from the start (workers drop their claim on it), the arc
## starts after delay seconds (flight_started).
func collect_to(target: Vector2, duration: float, arc_height: float, delay: float = 0.0) -> void:
	if is_flying:
		return
	is_flying = true
	freeze = true
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	collision_layer = 0
	collision_mask = 0
	set_grabbable(false)
	modulate.a = 1.0
	_flight_target = target
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_callback(func() -> void:
		_flight_start = global_position
		_flight_control = (_flight_start + target) / 2.0 + Vector2(0.0, -arc_height)
		flight_started.emit(self))
	tween.tween_method(_set_flight_t, 0.0, 1.0, maxf(duration, 0.01)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void: collected.emit(self))

func _set_flight_t(t: float) -> void:
	var a := _flight_start.lerp(_flight_control, t)
	var b := _flight_control.lerp(_flight_target, t)
	global_position = a.lerp(b, t).round()

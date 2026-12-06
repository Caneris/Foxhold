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

## A dropped coin can only be collected once it has touched the floor (no
## catching it in the air while attacking). Fallback: after this many seconds
## in the air it counts as landed anyway.
@export var land_fallback_time : float = 2.0
var is_landed : bool = false
var _air_time : float = 0.0
var _grabbable : bool = true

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
	# body_entered (the floor) needs contact reporting
	contact_monitor = true
	max_contacts_reported = 1
	body_entered.connect(_on_body_entered)
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	_time_left = lifetime

## Whether the player can collect the coin (off while a worker carries it or
## while it flies). Only takes effect once the coin has landed.
func set_grabbable(grabbable: bool) -> void:
	_grabbable = grabbable
	pick_area.input_pickable = grabbable and is_landed

func _on_body_entered(_body: Node) -> void:
	_land()

func _land() -> void:
	if is_landed:
		return
	is_landed = true
	set_grabbable(_grabbable)
	Juice.coin_land_dust(sprite)

func _physics_process(delta: float) -> void:
	if is_landed or freeze:
		return
	_air_time += delta
	if _air_time >= land_fallback_time:
		_land()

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

## Flies to target (global) on a quadratic Bezier arc whose control point is
## arc_height px above the higher of start and target, straight above the
## target: the coin rises, then drops vertically into the heart, speeding up
## strongly towards the end (cubic ease in). Before the arc a little hop
## (anticipation, Juice.coin_hop_*), during it a vertical stretch and a sparkle
## trail. Emits collected on arrival. Physics and picking are off from the
## start (workers drop their claim on it), the hop starts after delay seconds
## (flight_started: pop and sound).
func collect_to(target: Vector2, duration: float, arc_height: float, delay: float = 0.0) -> void:
	if is_flying:
		return
	is_flying = true
	# static, not kinematic: a kinematic body reports its transform one physics
	# step late and the coin would jump back now and then during the flight
	freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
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
	tween.tween_callback(func() -> void: flight_started.emit(self))
	var hop_time := Juice.get_coin_hop_time()
	if hop_time > 0.0:
		var hop_from := global_position.y
		tween.tween_method(func(y: float) -> void: global_position.y = roundf(y),
				hop_from, hop_from - Juice.coin_hop_height, hop_time) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		_flight_start = global_position
		_flight_prev = global_position
		_sparkle_distance = 0.0
		_flight_control = Vector2(target.x, minf(_flight_start.y, target.y) - arc_height))
	tween.tween_method(_set_flight_t, 0.0, 1.0, maxf(duration, 0.01)) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		sprite.scale = Vector2.ONE
		collected.emit(self))

var _flight_prev := Vector2.ZERO
var _sparkle_distance : float = 0.0

func _set_flight_t(t: float) -> void:
	var a := _flight_start.lerp(_flight_control, t)
	var b := _flight_control.lerp(_flight_target, t)
	var pos := a.lerp(b, t)
	global_position = pos.round()
	var step := pos - _flight_prev
	_flight_prev = pos
	_update_stretch(step)
	_sparkle_distance += step.length()
	var spacing := maxf(Juice.coin_sparkle_spacing, 1.0)
	if _sparkle_distance >= spacing:
		_sparkle_distance = fmod(_sparkle_distance, spacing)
		Juice.coin_sparkle(get_parent(), global_position)

## Vertical stretch by the vertical speed of this frame (Juice.coin_stretch_*)
func _update_stretch(step: Vector2) -> void:
	if not (Juice.enabled and Juice.coin_juice_enabled and Juice.squash_enabled):
		return
	var delta := get_process_delta_time()
	if delta <= 0.0:
		return
	var amount := clampf(absf(step.y) / delta / maxf(Juice.coin_stretch_full_speed, 1.0), 0.0, 1.0) \
			* Juice.coin_stretch_max
	sprite.scale = Vector2(1.0 - amount * 0.5, 1.0 + amount)

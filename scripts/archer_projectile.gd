extends Area2D
class_name ThrowerProjectile
## Arrow shot by ThrowerFoxling. Flies along a ballistic arc and always points in
## its flight direction. Damages birds (areas) and ground enemies (bodies) once.
## Misses stick in the floor for a moment, then fade out.
## The Wall layer is intentionally not in the collision mask: arrows fly over walls.

## Safety limit only: normally the arrow hits something or lands long before this
@export var lifetime: float = 8.0
## How long a landed arrow stays stuck in the floor before fading
@export var stuck_duration: float = 1.5
@export var fade_duration: float = 0.4

var velocity: Vector2 = Vector2.ZERO
var fall_gravity: float = 400.0
var damage: float = 2.0
var has_hit: bool = false
var is_stuck: bool = false

@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	get_tree().create_timer(lifetime, false).timeout.connect(_on_lifetime_timeout)
	if not velocity.is_zero_approx():
		rotation = velocity.angle()


func _physics_process(delta: float) -> void:
	if is_stuck:
		return
	velocity.y += fall_gravity * delta
	position += velocity * delta
	rotation = velocity.angle()


func _on_area_entered(area: Area2D) -> void:
	if has_hit:
		return
	# Enemy layer also contains the slimes' click areas: only birds count here,
	# slimes are hit through their body (no double hits)
	if area is BirdEnemy and not area.is_dead:
		has_hit = true
		area.take_damage(damage, &"thrower")
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if has_hit:
		return
	if body is BaseEnemy:
		# Dying enemies are ignored: the arrow keeps flying
		if not body.is_dead:
			has_hit = true
			body.take_damage(damage, &"thrower")
			queue_free()
		return
	# Only the floor is left on the mask
	_stick_in_ground()


## Stops the arrow at its current angle, disables collision and fades it out.
func _stick_in_ground() -> void:
	has_hit = true
	is_stuck = true
	velocity = Vector2.ZERO
	collision_shape.set_deferred("disabled", true)
	set_deferred("monitoring", false)

	var tween := create_tween()
	tween.tween_interval(stuck_duration)
	tween.tween_property(self, "modulate:a", 0.0, fade_duration)
	tween.tween_callback(queue_free)


func _on_lifetime_timeout() -> void:
	# A stuck arrow removes itself after fading
	if not is_stuck:
		queue_free()

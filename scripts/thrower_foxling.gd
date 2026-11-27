extends BaseFoxling
class_name ThrowerFoxling
## Thrower foxling - patrols and throws projectiles at flying enemies (birds).
## Aims with lead: the bird's velocity is measured every frame and the throw is
## aimed at the point where bird and projectile meet.

# Combat stats
@export var projectile_scene: PackedScene
@export var throw_range: float = 280.0
@export var throw_cooldown: float = 1.2
@export var projectile_speed: float = 300.0
@export var projectile_gravity: float = 150.0
@export var damage: int = 2

@onready var throw_point: Marker2D = $ThrowPoint

enum State { IDLE, AIMING, RETURNING }
var current_state: State = State.IDLE
var current_target: BirdEnemy = null
var throw_timer: float = 0.0

# Target velocity estimate (birds move by setting their position directly)
var _last_target_position: Vector2
var _target_velocity: Vector2 = Vector2.ZERO
var _has_velocity_sample: bool = false


func _on_foxling_ready() -> void:
	add_to_group("throwers")


func _process_state(delta: float) -> void:
	throw_timer -= delta

	match current_state:
		State.IDLE:
			_state_idle(delta)
		State.AIMING:
			_state_aiming(delta)
		State.RETURNING:
			_state_returning(delta)


func _state_idle(delta: float) -> void:
	patrol(delta)
	_look_for_target()


func _state_aiming(delta: float) -> void:
	if not _is_valid_target(current_target):
		_set_target(null)
		current_state = State.RETURNING
		return

	# Stand still while throwing
	velocity.x = 0.0
	move_and_slide()

	_update_target_velocity(delta)

	if throw_timer <= 0.0 and _has_velocity_sample:
		_throw_at(current_target)
		throw_timer = throw_cooldown


func _state_returning(delta: float) -> void:
	if _look_for_target():
		return
	if return_home(delta):
		current_state = State.IDLE


## Picks the nearest bird in range. Returns true if a target was found.
func _look_for_target() -> bool:
	var nearest: BirdEnemy = null
	var shortest: float = INF
	for bird in get_tree().get_nodes_in_group("birds"):
		if not _is_valid_target(bird):
			continue
		var distance := _throw_origin().distance_to(bird.global_position)
		if distance < shortest:
			shortest = distance
			nearest = bird

	if nearest:
		_set_target(nearest)
		current_state = State.AIMING
		return true
	return false


func _is_valid_target(bird) -> bool:
	if bird == null or not is_instance_valid(bird) or not bird is BirdEnemy:
		return false
	if bird.is_dead:
		return false
	# Only throw upward at birds within range
	if bird.global_position.y > _throw_origin().y:
		return false
	return _throw_origin().distance_to(bird.global_position) <= throw_range


func _set_target(bird: BirdEnemy) -> void:
	current_target = bird
	_target_velocity = Vector2.ZERO
	_has_velocity_sample = false
	if bird:
		_last_target_position = bird.global_position


func _update_target_velocity(delta: float) -> void:
	if delta <= 0.0:
		return
	var pos := current_target.global_position
	var measured := (pos - _last_target_position) / delta
	# Smooth a little: bird turns and the bob would otherwise make the aim jittery
	_target_velocity = measured if not _has_velocity_sample else _target_velocity.lerp(measured, 0.5)
	_last_target_position = pos
	_has_velocity_sample = true


func _throw_origin() -> Vector2:
	return throw_point.global_position if throw_point else global_position


func _throw_at(bird: BirdEnemy) -> void:
	if projectile_scene == null:
		return

	var origin := _throw_origin()
	var launch_velocity := _compute_launch_velocity(origin, bird.global_position, _target_velocity)

	var projectile = projectile_scene.instantiate()
	projectile.velocity = launch_velocity
	projectile.fall_gravity = projectile_gravity
	projectile.damage = damage
	game_world.add_child(projectile)
	projectile.global_position = origin


## Lead aiming: find the flight time t at which the projectile (speed ~
## projectile_speed) reaches the bird's predicted position P + V*t, then pick
## the launch velocity that hits that point after t despite gravity.
func _compute_launch_velocity(origin: Vector2, target_pos: Vector2, target_vel: Vector2) -> Vector2:
	var t: float = origin.distance_to(target_pos) / projectile_speed
	for i in 6:
		var predicted := target_pos + target_vel * t
		t = origin.distance_to(predicted) / projectile_speed
	t = maxf(t, 0.05)

	var aim_point := target_pos + target_vel * t
	# s = v*t + 0.5*g*t^2  =>  v = s/t - 0.5*g*t
	var g := Vector2(0.0, projectile_gravity)
	return (aim_point - origin) / t - 0.5 * g * t


func cleanup() -> void:
	_set_target(null)

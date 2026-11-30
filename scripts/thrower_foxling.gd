extends BaseFoxling
class_name ThrowerFoxling
## Thrower (archer) foxling - patrols and shoots arrows at birds and ground enemies (slimes).
## The bow floats beside it like the knight's sword: it rests tilted up, aims
## along the launch direction of the arc, is drawn back and released.
## Arrows fly in a high arc (Kingdom style) whose launch velocity is derived from
## the desired apex height. The target's velocity is measured every frame and the
## shot leads the target; a random spread (see PlayerStats.thrower_accuracy) makes many arrows miss.

enum TargetPriority { NEAREST, BIRDS_FIRST, GROUND_FIRST }

# Combat stats
@export var projectile_scene: PackedScene
@export var throw_range: float = 280.0
## Ground enemies closer than this (horizontally) are not shot at
@export var min_range: float = 24.0
@export var throw_cooldown: float = 1.2
@export var projectile_gravity: float = 400.0
@export var damage: int = 2
@export var target_priority: TargetPriority = TargetPriority.NEAREST

@export_group("Arc & Accuracy")
# Accuracy (1 = almost always hits, 0 = very inaccurate) is an upgradable value:
# GameManager.player_stats.thrower_accuracy
## Standard deviation of the horizontal spread in px at accuracy = 0
@export var max_spread: float = 60.0
## Scale the spread with the distance to the target (close shots are tighter)
@export var spread_scales_with_distance: bool = true
## Apex in px above the higher point of origin/target
@export var arc_height: float = 80.0
## Random variation of the apex height per shot (standard deviation in px)
@export var arc_height_random: float = 15.0
## The apex is always at least this high above the ground (walls are ~48 px)
@export var min_apex_above_ground: float = 70.0
@export_group("")

@export_group("Bow")
## Distance from the bow pivot to the bow
@export var bow_orbit_radius: float = 9.0
## How fast the bow turns toward its aim (lerp_angle weight per second)
@export var bow_turn_speed: float = 12.0
## Resting angle of the bow (negative = tilted upward), mirrored with the facing.
## 0 shows the sprite unrotated (crisp pixels).
@export var bow_rest_angle_degrees: float = 0.0
## Seconds the bow is drawn back before the arrow leaves
@export var draw_duration: float = 0.18
@export var draw_distance: float = 3.0
@export var bow_bob_amplitude: float = 1.5
@export var bow_bob_frequency: float = 3.0
@export_group("")

## Distance from the foxling's origin to its feet (body shape is 16 px high)
const FEET_OFFSET: float = 8.0
const LEAD_ITERATIONS: int = 6

@onready var bow_pivot: Node2D = $BowPivot
@onready var bow: Node2D = $BowPivot/Bow

enum State { IDLE, AIMING, RETURNING }
var current_state: State = State.IDLE
## BirdEnemy (Area2D) or BaseEnemy (CharacterBody2D)
var current_target: Node2D = null
var throw_timer: float = 0.0

# Target velocity estimate from position differences (works for birds, which set
# their position directly, and for slimes alike)
var _last_target_position: Vector2
var _target_velocity: Vector2 = Vector2.ZERO
var _has_velocity_sample: bool = false


## Target of a shot whose bow is still being drawn
var _pending_throw_target: Node2D = null

var _bow_tween: Tween
var _bow_time: float = 0.0


func _on_foxling_ready() -> void:
	add_to_group("throwers")
	bow.position.x = bow_orbit_radius
	_bow_time = randf() * TAU


## Turns toward the target and draws the bow; the arrow leaves when it is
## fully drawn (_release_arrow).
func _begin_throw(target: Node2D) -> void:
	set_sprite_facing(target.global_position.x - global_position.x)
	_pending_throw_target = target
	_kill_bow_tween()
	_bow_tween = create_tween()
	_bow_tween.tween_property(bow, "position:x", bow_orbit_radius - draw_distance, draw_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_bow_tween.tween_callback(_release_arrow)
	_bow_tween.tween_property(bow, "position:x", bow_orbit_radius, 0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _release_arrow() -> void:
	var target := _pending_throw_target
	_pending_throw_target = null
	if _is_valid_target(target):
		_throw_at(target)


func _process_state(delta: float) -> void:
	throw_timer -= delta

	match current_state:
		State.IDLE:
			_state_idle(delta)
		State.AIMING:
			_state_aiming(delta)
		State.RETURNING:
			_state_returning(delta)

	_update_bow(delta)


## Rest pose with a small float, or aiming along the arc's launch direction
## (without lead and spread: the real shot snaps the bow to its exact angle)
func _update_bow(delta: float) -> void:
	var aiming := current_state == State.AIMING and _is_valid_target(current_target)
	_bow_time += delta
	var bob_y := 0.0 if aiming else sin(_bow_time * bow_bob_frequency) * bow_bob_amplitude
	bow_pivot.position.y = lerpf(bow_pivot.position.y, -3.0 + bob_y, clampf(10.0 * delta, 0.0, 1.0))

	var desired: float
	if aiming:
		desired = _arc_velocity(_throw_origin(), current_target.global_position, 0.0).angle()
	else:
		var rest := deg_to_rad(bow_rest_angle_degrees)
		desired = rest if sprite_facing > 0.0 else PI - rest
	bow_pivot.rotation = lerp_angle(bow_pivot.rotation, desired, clampf(bow_turn_speed * delta, 0.0, 1.0))


func _state_idle(delta: float) -> void:
	patrol(delta)
	_look_for_target()


func _state_aiming(delta: float) -> void:
	if not _is_valid_target(current_target):
		_set_target(null)
		current_state = State.RETURNING
		return

	# Stand still while shooting
	velocity.x = 0.0
	move_and_slide()

	_update_target_velocity(delta)

	if throw_timer <= 0.0 and _has_velocity_sample and _pending_throw_target == null:
		_begin_throw(current_target)
		throw_timer = throw_cooldown


func _state_returning(delta: float) -> void:
	if _look_for_target():
		return
	if return_home(delta):
		current_state = State.IDLE


## Picks a target in range according to target_priority. Returns true if found.
## Walls don't block the selection: arrows fly over them.
func _look_for_target() -> bool:
	var best: Node2D = null
	var best_score: float = INF
	var candidates: Array[Node] = get_tree().get_nodes_in_group("birds")
	candidates.append_array(get_tree().get_nodes_in_group("enemy"))

	for node in candidates:
		if not _is_valid_target(node):
			continue
		var candidate := node as Node2D
		var score := _target_distance(candidate)
		# Priority: add a large penalty to the non-preferred type
		var is_bird: bool = candidate is BirdEnemy
		if target_priority == TargetPriority.BIRDS_FIRST and not is_bird:
			score += 100000.0
		elif target_priority == TargetPriority.GROUND_FIRST and is_bird:
			score += 100000.0
		if score < best_score:
			best_score = score
			best = candidate

	if best:
		if not is_instance_valid(current_target) or best != current_target:
			_set_target(best)
		current_state = State.AIMING
		return true
	return false


## Untyped on purpose: the target may already be freed (e.g. killed by a
## click), and a typed parameter would error before is_instance_valid runs.
func _is_valid_target(target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target is BirdEnemy:
		var bird := target as BirdEnemy
		if bird.is_dead:
			return false
		# Only shoot upward at birds
		if bird.global_position.y > _throw_origin().y:
			return false
		return _target_distance(bird) <= throw_range
	if target is BaseEnemy:
		var enemy := target as BaseEnemy
		if enemy.is_dead:
			return false
		var distance := _target_distance(enemy)
		return distance >= min_range and distance <= throw_range
	return false


## Birds: straight-line distance. Ground enemies: horizontal distance.
func _target_distance(target: Node2D) -> float:
	if target is BirdEnemy:
		return _throw_origin().distance_to(target.global_position)
	return absf(target.global_position.x - _throw_origin().x)


func _set_target(target: Node2D) -> void:
	current_target = target
	_target_velocity = Vector2.ZERO
	_has_velocity_sample = false
	if target:
		_last_target_position = target.global_position


func _update_target_velocity(delta: float) -> void:
	if delta <= 0.0:
		return
	var pos := current_target.global_position
	var measured := (pos - _last_target_position) / delta
	# Smooth a little: bird turns and the bob would otherwise make the aim jittery
	_target_velocity = measured if not _has_velocity_sample else _target_velocity.lerp(measured, 0.5)
	_last_target_position = pos
	_has_velocity_sample = true


## Center of the bow's orbit: used for range checks and aiming
func _throw_origin() -> Vector2:
	return bow_pivot.global_position


func _ground_y() -> float:
	return global_position.y + FEET_OFFSET


func _throw_at(target: Node2D) -> void:
	if projectile_scene == null:
		return

	# The arrow leaves from the bow itself
	var origin := bow.global_position
	var launch_velocity := _compute_launch_velocity(origin, target.global_position, _target_velocity)
	bow_pivot.rotation = launch_velocity.angle()

	var projectile: ThrowerProjectile = projectile_scene.instantiate()
	projectile.velocity = launch_velocity
	projectile.fall_gravity = projectile_gravity
	# upgrades are read per throw, so they also apply to existing throwers
	projectile.damage = damage * GameManager.player_stats.thrower_damage_mult
	game_world.add_child(projectile)
	projectile.global_position = origin


## Arc shot with lead and spread:
## 1. Lead: iterate the flight time t of the arc to the predicted point P + V*t.
## 2. Spread: offset the aim point randomly (mostly horizontally).
## 3. Solve the launch velocity for the arc through the (offset) aim point.
func _compute_launch_velocity(origin: Vector2, target_pos: Vector2, target_vel: Vector2) -> Vector2:
	var extra_height := randfn(0.0, arc_height_random)

	var aim_point := target_pos
	for i in LEAD_ITERATIONS:
		var t := _arc_flight_time(origin, aim_point, extra_height)
		aim_point = target_pos + target_vel * t

	var accuracy := clampf(GameManager.player_stats.thrower_accuracy, 0.0, 1.0)
	var sigma := (1.0 - accuracy) * max_spread
	if spread_scales_with_distance and throw_range > 0.0:
		sigma *= lerpf(0.4, 1.0, clampf(origin.distance_to(aim_point) / throw_range, 0.0, 1.0))
	aim_point += Vector2(randfn(0.0, sigma), randfn(0.0, sigma * 0.25))

	return _arc_velocity(origin, aim_point, extra_height)


## y of the arc's apex (y points down: smaller = higher)
func _apex_y(origin: Vector2, aim_point: Vector2, extra_height: float) -> float:
	var apex := minf(origin.y, aim_point.y) - maxf(arc_height + extra_height, 0.0)
	# Always clear walls
	return minf(apex, _ground_y() - min_apex_above_ground)


func _arc_flight_time(origin: Vector2, aim_point: Vector2, extra_height: float) -> float:
	var g := maxf(projectile_gravity, 1.0)
	var apex := _apex_y(origin, aim_point, extra_height)
	var t_up := sqrt(2.0 * maxf(origin.y - apex, 0.0) / g)
	var t_down := sqrt(2.0 * maxf(aim_point.y - apex, 0.0) / g)
	return maxf(t_up + t_down, 0.05)


## Launch velocity whose parabola peaks at the apex and passes through aim_point.
func _arc_velocity(origin: Vector2, aim_point: Vector2, extra_height: float) -> Vector2:
	var g := maxf(projectile_gravity, 1.0)
	var apex := _apex_y(origin, aim_point, extra_height)
	# h = v^2 / (2g)  =>  v = sqrt(2gh), upward is negative y
	var vy := -sqrt(2.0 * g * maxf(origin.y - apex, 0.0))
	var t := _arc_flight_time(origin, aim_point, extra_height)
	var vx := (aim_point.x - origin.x) / t
	return Vector2(vx, vy)


func _kill_bow_tween() -> void:
	if _bow_tween and _bow_tween.is_valid():
		_bow_tween.kill()
	_bow_tween = null


func cleanup() -> void:
	_kill_bow_tween()
	bow.position.x = bow_orbit_radius
	_pending_throw_target = null
	_set_target(null)


func _exit_tree() -> void:
	_kill_bow_tween()

extends BaseFoxling
class_name ThrowerFoxling
## Thrower foxling - patrols and shoots arrows at birds and ground enemies (slimes).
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

## Distance from the foxling's origin to its feet (body shape is 16 px high)
const FEET_OFFSET: float = 8.0
const LEAD_ITERATIONS: int = 6

@onready var throw_point: Marker2D = $ThrowPoint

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


## Frame of the "throw" animation in which the projectile leaves the sling
## (0 = windup, 1 = release, 2 = follow-through)
const THROW_RELEASE_FRAME: int = 1

## Target of a throw whose animation is still winding up
var _pending_throw_target: Node2D = null


func _on_foxling_ready() -> void:
	add_to_group("throwers")
	if anim:
		anim.frame_changed.connect(_on_anim_frame_changed)


## Turns toward the target and plays the throw; the projectile spawns on the
## release frame. Without an animated sprite it throws at once.
func _begin_throw(target: Node2D) -> void:
	set_sprite_facing(target.global_position.x - global_position.x)
	if play_action(&"throw"):
		_pending_throw_target = target
	else:
		_throw_at(target)


func _on_anim_frame_changed() -> void:
	if _pending_throw_target == null or anim.animation != &"throw" or anim.frame < THROW_RELEASE_FRAME:
		return
	var target := _pending_throw_target
	_pending_throw_target = null
	if _is_valid_target(target):
		_throw_at(target)


## The throw point sits at the sling paw: mirror it with the facing
func _on_facing_changed(direction: float) -> void:
	throw_point.position.x = absf(throw_point.position.x) * direction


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


func _throw_origin() -> Vector2:
	return throw_point.global_position if throw_point else global_position


func _ground_y() -> float:
	return global_position.y + FEET_OFFSET


func _throw_at(target: Node2D) -> void:
	if projectile_scene == null:
		return

	var origin := _throw_origin()
	var launch_velocity := _compute_launch_velocity(origin, target.global_position, _target_velocity)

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


func cleanup() -> void:
	_pending_throw_target = null
	_set_target(null)

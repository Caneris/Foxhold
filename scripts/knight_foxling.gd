extends BaseFoxling
class_name KnightFoxling
## Knight foxling - patrols and attacks enemies with a sword that floats around
## it (Brotato style): it rests beside the knight, turns toward the target and
## deals damage only through its hitbox while a swing/thrust/spin is active.

enum AttackStyle { SWING, THRUST, SPIN }

# Combat stats
@export var damage: int = 5
@export var attack_range: float = 10.0
@export var attack_cooldown: float = 1.0
@export var enemy_slow_amount: float = 0.5  # 50% speed reduction

# Detection
@export var sight_range: float = 60.0
@onready var sight: RayCast2D = $Sight

# Knight-specific state
enum State { IDLE, CHASING, SEARCHING, RETURNING }
var current_state: State = State.IDLE
var current_target: BaseEnemy
var attack_timer: float = 0.0

# Search after killing an enemy
const SEARCH_DELAY: float = 0.5
var search_timer: float = 0.0
var is_searching: bool = false

# Last non-zero horizontal direction the knight looked in. Used when an enemy is
# exactly above/below the knight (sign() == 0 would give a zero-length ray).
var facing: float = 1.0
## Max vertical offset at which an enemy still counts as "in attack range"
@export var vertical_attack_tolerance: float = 24.0
## Once in range, the target stays in range until it is this much further
## away than attack_range (no run/idle flicker at the range edge)
@export var attack_range_hysteresis: float = 8.0
# The current target was in attack range last frame
var _in_attack_range: bool = false

@export_group("Sword")
@export var attack_style: AttackStyle = AttackStyle.SWING
## Distance from the knight's center to the sword's hilt
@export var orbit_radius: float = 12.0
## How fast the sword turns toward the target (lerp_angle weight per second)
@export var aim_turn_speed: float = 10.0
@export var swing_arc_degrees: float = 140.0
## Duration of the active part of a swing (a short wind-up comes on top)
@export var swing_duration: float = 0.25
@export var thrust_distance: float = 14.0
## Rotation speed in SPIN style. Each enemy can be hit once per attack_cooldown.
@export var spin_speed_degrees: float = 540.0
## Resting angle of the sword (negative = tilted upward), mirrored with facing
@export var rest_angle_degrees: float = -25.0
@export var bob_amplitude: float = 1.5
@export var bob_frequency: float = 3.0
@export_group("")

@onready var sword_pivot: Node2D = $SwordPivot
@onready var sword: Node2D = $SwordPivot/Sword
@onready var sword_hitbox: Area2D = $SwordPivot/Sword/Hitbox

var _sword_tween: Tween
var _is_attacking: bool = false
var _hitbox_active: bool = false
var _bob_time: float = 0.0
# Enemies hit by the current swing/thrust (instance id -> true)
var _hit_ids: Dictionary = {}
# SPIN: remaining per-enemy hit cooldown (instance id -> seconds)
var _spin_cooldowns: Dictionary = {}


func _on_foxling_ready() -> void:
	# Add some randomness to attack range
	attack_range = maxf(attack_range + randfn(0, 2.0), 4.0)
	
	add_to_group("knights")
	
	# Set up sight raycast
	sight.collide_with_areas = false
	sight.collide_with_bodies = true
	# Detect enemies the knight is standing in/on (foxlings and enemies don't
	# collide, so they overlap); without this the ray ignores them
	sight.hit_from_inside = true

	# Sword: damage only while an attack is active
	sword.position.x = orbit_radius
	sword_hitbox.monitorable = false
	sword_hitbox.monitoring = false
	sword_hitbox.body_entered.connect(_try_hit)
	sword_hitbox.area_entered.connect(_try_hit)


func _process_state(delta: float) -> void:
	attack_timer -= delta
	
	match current_state:
		State.IDLE:
			_state_idle(delta)
		State.CHASING:
			_state_chasing(delta)
		State.SEARCHING:
			_state_searching(delta)
		State.RETURNING:
			_state_returning(delta)

	_update_sword(delta)


func _state_idle(delta: float) -> void:
	patrol(delta)
	_check_for_enemies(patrol_direction)


func _state_chasing(delta: float) -> void:
	# Check if target still exists (and is not already dying)
	if not is_instance_valid(current_target) or current_target.is_dead:
		current_state = State.SEARCHING
		current_target = null
		return
	
	var to_enemy = current_target.global_position - global_position
	var distance = to_enemy.length()
	
	# Lost sight - return home
	if distance > sight_range * 2.0:
		current_state = State.RETURNING
		current_target = null
		return
	
	# Move toward enemy (keep the old facing when exactly on top of it)
	if not is_zero_approx(to_enemy.x):
		facing = signf(to_enemy.x)
	
	# Range is measured horizontally: enemy origins sit at a different height
	# than the knight's, so the 2D distance could stay above attack_range even
	# when standing right on the enemy (knight stuck, never attacking).
	var reach := attack_range + (attack_range_hysteresis if _in_attack_range else 0.0)
	var in_range: bool = absf(to_enemy.x) <= reach and absf(to_enemy.y) <= vertical_attack_tolerance
	_in_attack_range = in_range
	
	# Chase until at attack range, then walk along with a moving target
	# (stopping dead would let it walk out of range and restart the chase
	# every few frames)
	if not in_range:
		velocity.x = facing * speed
	else:
		velocity.x = clampf(current_target.velocity.x, -speed, speed)
	
	# Attack if in range and cooldown ready (SPIN damages on contact instead)
	if in_range and attack_timer <= 0 and attack_style != AttackStyle.SPIN and not _is_attacking:
		_start_attack()
		attack_timer = get_attack_cooldown()

	# Keep sight pointed at enemy
	sight.target_position = Vector2(facing * sight_range, 0)
	move_and_slide()


func _state_searching(delta: float) -> void:
	# Search in the direction the knight last looked
	var direction = facing
	
	if is_searching:
		_check_for_enemies(direction)
		search_timer -= delta
		if search_timer <= 0.0:
			is_searching = false
			current_state = State.RETURNING
			_decide_next_action()
	else:
		# Start searching for enemies
		is_searching = true
		search_timer = SEARCH_DELAY


func _state_returning(delta: float) -> void:
	# Check for enemies while returning
	var dx: float = (home_position - global_position).x
	if not is_zero_approx(dx):
		facing = signf(dx)
	_check_for_enemies(facing)
	
	# Return home - if arrived, switch to IDLE
	if return_home(delta):
		current_state = State.IDLE


func _check_for_enemies(check_direction: float) -> void:
	if is_zero_approx(check_direction):
		check_direction = facing
	facing = signf(check_direction)
	sight.target_position = Vector2(facing * sight_range, 0)
	sight.force_raycast_update()

	var collider = sight.get_collider()
	if collider is BaseEnemy and collider.is_in_group("enemy") and not collider.is_dead:
		current_target = collider
		current_state = State.CHASING
		_in_attack_range = false
		is_searching = false


# --- Sword ---------------------------------------------------------------------

func _has_live_target() -> bool:
	return current_state == State.CHASING and is_instance_valid(current_target) and not current_target.is_dead


## Rest pose / aiming / spinning. Swing and thrust are driven by _sword_tween.
func _update_sword(delta: float) -> void:
	_tick_spin_cooldowns(delta)
	var has_target := _has_live_target()

	# Small up-and-down float, only while not fighting
	_bob_time += delta
	var bob_y := 0.0 if has_target else sin(_bob_time * bob_frequency) * bob_amplitude
	sword_pivot.position.y = lerpf(sword_pivot.position.y, bob_y, clampf(10.0 * delta, 0.0, 1.0))

	if attack_style == AttackStyle.SPIN and has_target and not _is_attacking:
		_set_hitbox_active(true)
		sword_pivot.rotation = wrapf(sword_pivot.rotation + facing * deg_to_rad(spin_speed_degrees) * delta, -PI, PI)
		_poll_hits()
		return

	if _is_attacking:
		_poll_hits()
		return

	_set_hitbox_active(false)
	var desired: float
	if has_target:
		desired = (current_target.global_position - sword_pivot.global_position).angle()
	else:
		var rest := deg_to_rad(rest_angle_degrees)
		desired = rest if facing > 0.0 else PI - rest
	sword_pivot.rotation = lerp_angle(sword_pivot.rotation, desired, clampf(aim_turn_speed * delta, 0.0, 1.0))


func _start_attack() -> void:
	if not is_instance_valid(current_target):
		return
	_kill_sword_tween()
	_hit_ids.clear()
	_is_attacking = true
	sword.position.x = orbit_radius
	set_sprite_facing(facing)
	play_action(&"attack")

	var aim := (current_target.global_position - sword_pivot.global_position).angle()
	# Unwrapped target angles so the tween takes the short way around
	var current := sword_pivot.rotation
	var windup := swing_duration * 0.3
	_sword_tween = create_tween()

	match attack_style:
		AttackStyle.SWING:
			# Overhead swing: starts above the target, ends below it (both facings)
			var half := deg_to_rad(swing_arc_degrees) * 0.5
			var start := current + angle_difference(current, aim - facing * half)
			var end := start + facing * half * 2.0
			_sword_tween.tween_property(sword_pivot, "rotation", start, windup) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			_sword_tween.tween_callback(_set_hitbox_active.bind(true))
			_sword_tween.tween_property(sword_pivot, "rotation", end, swing_duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		AttackStyle.THRUST:
			# Aim and pull back, stab outward, return
			_sword_tween.tween_property(sword_pivot, "rotation", current + angle_difference(current, aim), windup)
			_sword_tween.parallel().tween_property(sword, "position:x", orbit_radius - 3.0, windup)
			_sword_tween.tween_callback(_set_hitbox_active.bind(true))
			_sword_tween.tween_property(sword, "position:x", orbit_radius + thrust_distance, swing_duration * 0.4) \
				.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			_sword_tween.tween_callback(_set_hitbox_active.bind(false))
			_sword_tween.tween_property(sword, "position:x", orbit_radius, swing_duration * 0.6) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_:
			_is_attacking = false
			return

	Sfx.play(&"fx02")
	_sword_tween.tween_callback(_end_attack)


func _end_attack() -> void:
	_is_attacking = false
	_set_hitbox_active(false)
	sword.position.x = orbit_radius


func _set_hitbox_active(active: bool) -> void:
	if _hitbox_active == active:
		return
	_hitbox_active = active
	# Deferred: may be called during physics callbacks
	sword_hitbox.set_deferred("monitoring", active)


## Catches enemies that already overlap when the hitbox is switched on.
func _poll_hits() -> void:
	if not _hitbox_active or not sword_hitbox.monitoring:
		return
	for body in sword_hitbox.get_overlapping_bodies():
		_try_hit(body)
	for area in sword_hitbox.get_overlapping_areas():
		_try_hit(area)


## Damages enemies through their body. Click areas are ignored, so an enemy
## is never hit twice by one swing.
func _try_hit(node: Node2D) -> void:
	if not _hitbox_active or not is_instance_valid(node):
		return
	if not (node is BaseEnemy and node.is_in_group("enemy")) or node.is_dead:
		return

	var id := node.get_instance_id()
	if attack_style == AttackStyle.SPIN and not _is_attacking:
		if _spin_cooldowns.has(id):
			return
		_spin_cooldowns[id] = get_attack_cooldown()
	else:
		if _hit_ids.has(id):
			return
		_hit_ids[id] = true

	node.take_damage(get_damage(), &"knight")
	# Apply slow if enemy supports it
	if node.has_method("apply_slow"):
		node.apply_slow(enemy_slow_amount, 2.0)


## Damage per hit including the run's upgrades (read on every hit, so upgrades
## also apply to knights that already exist)
func get_damage() -> float:
	return damage * GameManager.player_stats.knight_damage_mult


## Seconds between attacks including the run's attack speed upgrades
func get_attack_cooldown() -> float:
	return attack_cooldown / maxf(GameManager.player_stats.knight_attack_speed_mult, 0.01)


func _tick_spin_cooldowns(delta: float) -> void:
	for id in _spin_cooldowns.keys():
		_spin_cooldowns[id] -= delta
		if _spin_cooldowns[id] <= 0.0:
			_spin_cooldowns.erase(id)


func _kill_sword_tween() -> void:
	if _sword_tween and _sword_tween.is_valid():
		_sword_tween.kill()
	_sword_tween = null


func cleanup() -> void:
	_kill_sword_tween()
	_is_attacking = false
	_set_hitbox_active(false)
	current_target = null


func _exit_tree() -> void:
	_kill_sword_tween()

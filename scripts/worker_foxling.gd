extends BaseFoxling
class_name WorkerFoxling
## Worker foxling - economy and repair, inside a fixed work area around its
## house (home_position.x ± GameManager.player_stats.worker_work_radius,
## horizontal only). Everything outside the work area is ignored. Priorities:
## 1. a carried coin is always brought to the heart first (wherever it is)
## 2. the heart is repaired, if its center is in the work area
## 3. the nearest damaged wall in the work area is repaired
## 4. the nearest coin in the work area is collected
## 5. otherwise return home / patrol
## Repairing is free but slow (heal_percentage every heal_cooldown seconds).

signal coin_deposited(coin)

## Patrol radius as a share of the work area radius (so idle workers walk
## further when the work area grows; replaces the scene's patrol_radius)
@export_range(0.0, 1.0) var patrol_fraction: float = 0.8
## Horizontal distance to the heart's center at which a carried coin is deposited
@export var deposit_distance: float = 30.0

# Repair parameters
@export var heal_percentage: float = 0.05  # 5% of max health per heal tick
@export var heal_cooldown: float = 1.0    # Heal every second
## Horizontal distance to a structure's center at which repairing starts
@export var heal_range: float = 70.0

@onready var coin_position: Marker2D = $CoinPosition

enum State { IDLE, MOVING_TO_COIN, CARRYING_COIN, MOVING_TO_STRUCTURE, REPAIRING, RETURNING_HOME }
var current_state: State = State.IDLE

# Coin tracking
var current_coin: RigidBody2D = null
var carried_coin: RigidBody2D = null

# Structure tracking
var current_target: Node2D = null
var heart_reference: Node2D = null
var heal_timer: float = 0.0

## Coin meta key: the worker that is walking to this coin (so two workers never
## chase the same coin)
const CLAIM_META := &"claimed_by_worker"


func _on_foxling_ready() -> void:
	heart_reference = get_tree().current_scene.get_node("%Heart")
	add_to_group("workers")
	# first patrol already follows the work area (base _ready used the scene value)
	patrol_radius = get_work_radius() * patrol_fraction
	current_patrol_radius = patrol_radius * randf_range(0.95, 1.05)


## Hammering loop while repairing, otherwise idle/run
func _get_loop_animation() -> StringName:
	if current_state == State.REPAIRING:
		return &"work"
	return super()


func _process_state(delta: float) -> void:
	# follows the work area (upgrades apply at once, patrol() picks it up at
	# its next turn)
	patrol_radius = get_work_radius() * patrol_fraction
	match current_state:
		State.IDLE:
			_state_idle(delta)
		State.MOVING_TO_COIN:
			_state_moving_to_coin(delta)
		State.CARRYING_COIN:
			_state_carrying_coin(delta)
		State.MOVING_TO_STRUCTURE:
			_state_moving_to_structure(delta)
		State.REPAIRING:
			_state_repairing(delta)
		State.RETURNING_HOME:
			_state_returning_home(delta)


# --- Work area ----------------------------------------------------------------

## Radius of the work area, read every time (upgrades apply at once)
static func get_work_radius() -> float:
	return maxf(GameManager.player_stats.worker_work_radius, 0.0)


## Whether a point lies in this worker's work area (around its house: the
## worker is spawned above the house, so home_position.x is the house's x)
func is_in_work_area(point: Vector2) -> bool:
	return absf(point.x - home_position.x) <= get_work_radius()


# --- States -------------------------------------------------------------------

func _state_idle(delta: float) -> void:
	patrol(delta)
	_choose_task()


func _state_returning_home(delta: float) -> void:
	if _choose_task():
		return
	if return_home(delta):
		current_state = State.IDLE


func _state_moving_to_coin(delta: float) -> void:
	# repairing comes before collecting
	if _check_for_damaged_structures():
		return

	if not _is_coin_available(current_coin):
		# taken by the player / another worker, gone, or rolled out of the area
		_release_coin()
		if not _choose_task():
			_go_home()
		return

	move_towards(current_coin.global_position, delta)

	if global_position.distance_to(current_coin.global_position) < 10.0:
		_pick_up_coin(current_coin)


func _state_carrying_coin(delta: float) -> void:
	if carried_coin == null or not is_instance_valid(carried_coin):
		carried_coin = null
		_go_home()
		return

	move_towards(heart_reference.global_position, delta)

	# Horizontal distance only: the heart's center is ~70 px above the floor
	if horizontal_distance_to(heart_reference.global_position) < deposit_distance:
		_deposit_coin()


func _state_moving_to_structure(delta: float) -> void:
	# the heart may have been damaged meanwhile: it always comes first
	var target := _find_damaged_structure()
	if target == null:
		current_target = null
		if not _choose_task():
			_go_home()
		return
	current_target = target

	move_towards(current_target.global_position, delta)

	if horizontal_distance_to(current_target.global_position) < heal_range:
		current_state = State.REPAIRING
		heal_timer = 0.0  # Start repairing immediately


func _state_repairing(delta: float) -> void:
	velocity.x = 0
	move_and_slide()

	# repaired, removed, or the heart (higher priority) got damaged meanwhile
	var target := _find_damaged_structure()
	if target != current_target:
		current_target = null
		if not _choose_task():
			_go_home()
		return

	set_sprite_facing(current_target.global_position.x - global_position.x)
	heal_timer -= delta
	if heal_timer <= 0.0:
		_apply_heal()
		heal_timer = heal_cooldown


# --- Decisions ----------------------------------------------------------------

## Picks the most important task. Returns true if one was found.
func _choose_task() -> bool:
	if carried_coin != null:
		current_state = State.CARRYING_COIN
		return true
	if _check_for_damaged_structures():
		return true
	return _check_for_coin()


func _check_for_damaged_structures() -> bool:
	var target := _find_damaged_structure()
	if target == null:
		return false
	_release_coin()
	current_target = target
	current_state = State.MOVING_TO_STRUCTURE
	return true


func _check_for_coin() -> bool:
	var coin := _find_nearest_coin()
	if coin == null:
		return false
	if coin != current_coin:
		_release_coin()
		current_coin = coin
		coin.set_meta(CLAIM_META, self)
	current_state = State.MOVING_TO_COIN
	return true


func _go_home() -> void:
	current_state = State.RETURNING_HOME


# --- Structures ---------------------------------------------------------------

## The heart if it is damaged and in the work area, else the nearest damaged
## wall in the work area (null if there is nothing to repair)
func _find_damaged_structure() -> Node2D:
	if _is_repairable(heart_reference):
		return heart_reference

	var nearest: Node2D = null
	var shortest_distance: float = INF
	for wall in get_tree().get_nodes_in_group("walls"):
		if not _is_repairable(wall):
			continue
		var distance := horizontal_distance_to(wall.global_position)
		if distance < shortest_distance:
			shortest_distance = distance
			nearest = wall
	return nearest


## Damaged, still there and inside the work area
func _is_repairable(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	if not is_in_work_area(target.global_position):
		return false
	if target.has_node("%HealthBar"):
		return target.get_node("%HealthBar").value < target.max_health
	return false


func _apply_heal() -> void:
	if not _is_repairable(current_target):
		return
	var heal_amount := maxi(roundi(current_target.max_health * heal_percentage), 1)
	if current_target.has_method("heal"):
		current_target.heal(heal_amount)
	elif current_target.has_method("repair"):
		current_target.repair(heal_amount)


# --- Coins --------------------------------------------------------------------

func _find_nearest_coin() -> RigidBody2D:
	var nearest: RigidBody2D = null
	var shortest_distance: float = INF
	for coin in get_tree().get_nodes_in_group("coin"):
		if not _is_coin_available(coin):
			continue
		var distance := global_position.distance_to(coin.global_position)
		if distance < shortest_distance:
			shortest_distance = distance
			nearest = coin
	return nearest


## A coin can be picked up if it still exists, lies in the work area, nobody
## holds it (carried and dragged coins are frozen) and no other worker is
## already walking to it.
func _is_coin_available(coin) -> bool:
	if coin == null or not is_instance_valid(coin) or not coin.is_inside_tree():
		return false
	if coin.is_queued_for_deletion() or coin.freeze or coin.get_parent() is BaseFoxling:
		return false
	if not is_in_work_area(coin.global_position):
		return false
	if coin.has_meta(CLAIM_META):
		var claimer = coin.get_meta(CLAIM_META)
		if claimer != self and is_instance_valid(claimer) and claimer.current_coin == coin:
			return false
	return true


func _release_coin() -> void:
	if current_coin != null and is_instance_valid(current_coin) \
			and current_coin.has_meta(CLAIM_META) and current_coin.get_meta(CLAIM_META) == self:
		current_coin.remove_meta(CLAIM_META)
	current_coin = null


func _pick_up_coin(coin: RigidBody2D) -> void:
	if carried_coin != null or not _is_coin_available(coin):
		return
	_release_coin()
	carried_coin = coin

	# Disable physics on the coin, the player can't grab it out of our paws
	carried_coin.freeze = true
	carried_coin.gravity_scale = 0
	carried_coin.input_pickable = false
	if carried_coin.has_node("CollisionShape2D"):
		carried_coin.get_node("CollisionShape2D").disabled = true

	carried_coin.reparent(self, false)
	carried_coin.global_position = coin_position.global_position
	carried_coin.visible = true

	current_state = State.CARRYING_COIN


func _deposit_coin() -> void:
	var coin := carried_coin
	carried_coin = null
	if is_instance_valid(coin):
		coin_deposited.emit(coin)  # main._coin_entered_heart counts coin.value
		if not coin.is_queued_for_deletion():
			coin.queue_free()
	if not _choose_task():
		_go_home()


func cleanup() -> void:
	_release_coin()
	current_target = null
	if carried_coin and is_instance_valid(carried_coin):
		carried_coin.reparent(game_world)
		carried_coin.freeze = false
		carried_coin.gravity_scale = 1
		carried_coin.input_pickable = true
		if carried_coin.has_node("CollisionShape2D"):
			carried_coin.get_node("CollisionShape2D").disabled = false
		carried_coin = null

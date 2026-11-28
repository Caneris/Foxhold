extends BaseFoxling
class_name WorkerFoxling
## Worker foxling - economy and repair. Priorities:
## 1. a carried coin is always brought to the heart first
## 2. damaged structures are repaired (heart first, then the nearest wall in range)
## 3. coins in range are collected
## 4. otherwise return home / patrol
## Repairing is free but slow (heal_percentage every heal_cooldown seconds).

signal coin_deposited(coin)

# Detection (one area sees coins, walls and the heart)
@export var detection_radius: float = 50.0
## Horizontal distance to the heart's center at which a carried coin is deposited
@export var deposit_distance: float = 30.0

# Repair parameters
@export var heal_percentage: float = 0.1  # 10% of max health per heal tick
@export var heal_cooldown: float = 1.0    # Heal every second
## Horizontal distance to a structure's center at which repairing starts
@export var heal_range: float = 70.0

@onready var detection_area: Area2D = $DetectionArea
@onready var detection_shape: CollisionShape2D = $DetectionArea/CollisionShape2D
@onready var coin_position: Marker2D = $CoinPosition

enum State { IDLE, MOVING_TO_COIN, CARRYING_COIN, MOVING_TO_STRUCTURE, REPAIRING, RETURNING_HOME }
var current_state: State = State.IDLE

# Coin tracking
var current_coin: RigidBody2D = null
var carried_coin: RigidBody2D = null
var available_coins: Array = []

# Structure tracking
var current_target: Node2D = null
var available_structures: Array = []
var heart_reference: Node2D = null
var heal_timer: float = 0.0

## Coin meta key: the worker that is walking to this coin (so two workers never
## chase the same coin)
const CLAIM_META := &"claimed_by_worker"


func _on_foxling_ready() -> void:
	heart_reference = get_tree().current_scene.get_node("%Heart")

	detection_shape.shape.radius = detection_radius
	detection_area.body_entered.connect(_on_detection_area_body_entered)
	detection_area.body_exited.connect(_on_detection_area_body_exited)
	detection_area.area_entered.connect(_on_detection_area_area_entered)
	detection_area.area_exited.connect(_on_detection_area_area_exited)

	add_to_group("workers")


func _process_state(delta: float) -> void:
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
		# taken by the player / another worker, or gone
		available_coins.erase(current_coin)
		_release_coin()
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

	if not _is_damaged_structure(current_target):
		# repaired, or removed while we worked: look for the next task
		current_target = null
		if not _choose_task():
			_go_home()
		return

	heal_timer -= delta
	if heal_timer <= 0.0:
		_apply_heal()
		heal_timer = heal_cooldown


# --- Decisions ----------------------------------------------------------------

## Picks the most important task (repair before coins). Returns true if one was found.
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

## Heart first (like the builder before: wherever it is), then the nearest
## damaged wall in range
func _find_damaged_structure() -> Node2D:
	if _is_damaged_structure(heart_reference):
		return heart_reference

	var nearest: Node2D = null
	var shortest_distance: float = INF
	for structure in available_structures:
		if not _is_damaged_structure(structure):
			continue
		var distance := global_position.distance_to(structure.global_position)
		if distance < shortest_distance:
			shortest_distance = distance
			nearest = structure
	return nearest


func _is_damaged_structure(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	if target.has_node("%HealthBar"):
		return target.get_node("%HealthBar").value < target.max_health
	return false


func _apply_heal() -> void:
	if not _is_damaged_structure(current_target):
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
	for coin in available_coins:
		if not _is_coin_available(coin):
			continue
		var distance := global_position.distance_to(coin.global_position)
		if distance < shortest_distance:
			shortest_distance = distance
			nearest = coin
	return nearest


## A coin can be picked up if it still exists, nobody holds it (carried and
## dragged coins are frozen) and no other worker is already walking to it.
func _is_coin_available(coin) -> bool:
	if coin == null or not is_instance_valid(coin) or not coin.is_inside_tree():
		return false
	if coin.is_queued_for_deletion() or coin.freeze or coin.get_parent() is BaseFoxling:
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
	available_coins.erase(coin)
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


# --- Detection ----------------------------------------------------------------

func _on_detection_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("coin"):
		if body not in available_coins:
			available_coins.append(body)
	elif body.is_in_group("walls") and body not in available_structures:
		available_structures.append(body)


func _on_detection_area_body_exited(body: Node2D) -> void:
	available_coins.erase(body)
	available_structures.erase(body)
	# a coin we walk to just left the range: _state_moving_to_coin keeps
	# following it while it is still available (it might only be rolling)


func _on_detection_area_area_entered(area: Area2D) -> void:
	if area == heart_reference or area.is_in_group("heart") or area.is_in_group("walls"):
		if area not in available_structures:
			available_structures.append(area)


func _on_detection_area_area_exited(area: Area2D) -> void:
	available_structures.erase(area)
	if area == current_target and area != heart_reference:
		current_target = null
		_go_home()


func cleanup() -> void:
	_release_coin()
	current_target = null
	available_structures.clear()
	if carried_coin and is_instance_valid(carried_coin):
		carried_coin.reparent(game_world)
		carried_coin.freeze = false
		carried_coin.gravity_scale = 1
		carried_coin.input_pickable = true
		if carried_coin.has_node("CollisionShape2D"):
			carried_coin.get_node("CollisionShape2D").disabled = false
		carried_coin = null

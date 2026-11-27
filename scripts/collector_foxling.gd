extends BaseFoxling
class_name CollectorFoxling
## Collector foxling - patrols and collects coins to deposit at heart

signal coin_deposited(coin)

# Detection
@export var detection_radius: float = 50.0
## Horizontal distance to the heart's center at which a carried coin is deposited
@export var deposit_distance: float = 30.0
@onready var detection_area: Area2D = $DetectionArea
@onready var detection_shape: CollisionShape2D = $DetectionArea/CollisionShape2D
@onready var coin_position: Marker2D = $CoinPosition

# Collector-specific state
enum State { IDLE, MOVING_TO_COIN, RETURNING_HOME, DEPOSITING_COIN }
var current_state: State = State.IDLE

# Coin tracking
var current_coin: RigidBody2D
var carried_coin: RigidBody2D
var available_coin: Array = []
var heart_position: Vector2


func _on_foxling_ready() -> void:
	heart_position = get_tree().current_scene.get_node("%Heart").global_position
	
	# Set up detection area
	detection_shape.shape.radius = detection_radius
	detection_area.body_entered.connect(_on_detection_area_body_entered)
	detection_area.body_exited.connect(_on_detection_area_body_exited)
	
	add_to_group("collectors")


func _process_state(delta: float) -> void:
	match current_state:
		State.IDLE:
			_state_idle(delta)
		State.MOVING_TO_COIN:
			_state_moving_to_coin(delta)
		State.RETURNING_HOME:
			_state_returning_home(delta)
		State.DEPOSITING_COIN:
			_state_depositing_coin(delta)


func _state_idle(delta: float) -> void:
	patrol(delta)
	_check_for_coin()


func _state_moving_to_coin(delta: float) -> void:
	# Check if coin still exists
	if current_coin == null or not is_instance_valid(current_coin):
		current_state = State.RETURNING_HOME
		current_coin = null
		return
	
	# Coin was taken in the meantime (other collector / player drag)
	if not _is_coin_available(current_coin):
		available_coin.erase(current_coin)
		current_coin = null
		current_state = State.RETURNING_HOME
		return
	
	move_towards(current_coin.global_position, delta)
	
	# Close enough to pick up
	if global_position.distance_to(current_coin.global_position) < 10.0:
		_pick_up_coin()


func _state_returning_home(delta: float) -> void:
	_check_for_coin()
	
	if return_home(delta):
		current_state = State.IDLE


func _state_depositing_coin(delta: float) -> void:
	if carried_coin == null or not is_instance_valid(carried_coin):
		carried_coin = null
		current_state = State.RETURNING_HOME
		return
	
	move_towards(heart_position, delta)
	
	# Close enough to deposit. Horizontal distance only: the heart's center is
	# ~70 px above the floor, so the 2D distance never dropped below 30 and the
	# collector got stuck at the heart forever.
	if horizontal_distance_to(heart_position) < deposit_distance:
		_deposit_coin()


func _check_for_coin() -> void:
	if available_coin.size() > 0 and carried_coin == null:
		var nearest_coin = _find_nearest_coin()
		if nearest_coin != null:
			current_coin = nearest_coin
			current_state = State.MOVING_TO_COIN


func _pick_up_coin() -> void:
	var nearest_coin = _find_nearest_coin()
	if nearest_coin == null or carried_coin != null:
		return
	
	carried_coin = nearest_coin
	current_coin = null
	
	# Disable physics on the coin
	carried_coin.freeze = true
	carried_coin.gravity_scale = 0
	if carried_coin.has_node("CollisionShape2D"):
		carried_coin.get_node("CollisionShape2D").disabled = true
	
	# Reparent coin to foxling
	if carried_coin.get_parent():
		carried_coin.get_parent().remove_child(carried_coin)
	add_child(carried_coin)
	carried_coin.global_position = coin_position.global_position
	carried_coin.visible = true
	
	current_state = State.DEPOSITING_COIN


func _deposit_coin() -> void:
	var coin := carried_coin
	carried_coin = null
	if is_instance_valid(coin):
		coin_deposited.emit(coin)
		coin.queue_free()
	current_state = State.RETURNING_HOME


func _find_nearest_coin() -> RigidBody2D:
	if available_coin.is_empty():
		return null
	
	var nearest_coin: RigidBody2D = null
	var shortest_distance: float = INF
	
	for coin in available_coin:
		if not _is_coin_available(coin):
			continue
		
		var distance = global_position.distance_to(coin.global_position)
		if distance < shortest_distance:
			shortest_distance = distance
			nearest_coin = coin
	
	return nearest_coin


## A coin can be picked up if it still exists and nobody holds it
## (carried coins are frozen, dragged coins are frozen too).
func _is_coin_available(coin) -> bool:
	if coin == null or not is_instance_valid(coin) or not coin.is_inside_tree():
		return false
	if coin.freeze or coin.get_parent() is BaseFoxling:
		return false
	return true


func _on_detection_area_body_entered(body: Node) -> void:
	if body.is_in_group("coin") and body not in available_coin:
		available_coin.append(body)


func _on_detection_area_body_exited(body: Node) -> void:
	if body in available_coin:
		available_coin.erase(body)
	if body == current_coin:
		current_coin = null
		current_state = State.RETURNING_HOME


# collector_foxling.gd
func cleanup() -> void:
	if carried_coin and is_instance_valid(carried_coin):
		# carried_coin.reparent(get_tree().current_scene)
		carried_coin.reparent(game_world)
		carried_coin.freeze = false
		carried_coin.gravity_scale = 1
		if carried_coin.has_node("CollisionShape2D"):
			carried_coin.get_node("CollisionShape2D").disabled = false
		carried_coin = null
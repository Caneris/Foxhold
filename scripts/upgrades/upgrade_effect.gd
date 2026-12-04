class_name UpgradeEffect
extends Node
## Base class of the effect upgrade cards. UpgradeManager creates one node per
## effect card (as its own child, so it is gone with the main scene on restart)
## the first time the card is taken; further stacks only raise `stacks`.
## Subclasses connect to GameEvents in _connect_events() and call report()
## whenever they did something.

## At most this many triggers per second (protects against runaway chains)
const MAX_TRIGGERS_PER_SECOND: int = 10

signal triggered(effect: UpgradeEffect)

## The card this effect belongs to (title / rarity for the UI)
var upgrade: UpgradeData
## The main scene (coins, click charges, walls)
var main: Node
var stacks: int = 1
## Run statistics (game over menu)
var trigger_count: int = 0
## Damage / gold / HP the effect produced
var total_value: float = 0.0

var _window_time: float = 0.0
var _window_triggers: int = 0


func _ready() -> void:
	_connect_events()


## Virtual: connect to the GameEvents signals here
func _connect_events() -> void:
	pass


func _process(delta: float) -> void:
	_window_time += delta
	if _window_time >= 1.0:
		_window_time = 0.0
		_window_triggers = 0


## Whether the effect may trigger now. Uses up one trigger of the current
## second, so call it only right before the effect really happens.
func can_trigger() -> bool:
	if _window_triggers >= MAX_TRIGGERS_PER_SECOND:
		return false
	_window_triggers += 1
	return true


## Counts one trigger, adds its value to the statistics, emits triggered
func report(value: float) -> void:
	trigger_count += 1
	total_value += value
	triggered.emit(self)


## Virtual: one line for the run statistics, e.g. "Interest: +96 gold"
func get_stat_line() -> String:
	return "%s: triggered %d×" % [_title(), trigger_count]


## Nearest living enemy (slime or bird) within max_range, excluding instance IDs in `exclude`
func find_nearest_enemy(at: Vector2, max_range: float, exclude: Dictionary = {}) -> Node2D:
	var best: Node2D = null
	var best_dist := max_range * max_range
	# birds are in both groups: exclude / dedupe makes doubles harmless
	for group in [&"enemy", &"birds"]:
		for node in get_tree().get_nodes_in_group(group):
			if exclude.has(node.get_instance_id()) or not node is Node2D:
				continue
			if node.get("is_dead") or not node.has_method("take_damage"):
				continue
			var dist: float = at.distance_squared_to(node.global_position)
			if dist <= best_dist:
				best_dist = dist
				best = node
	return best


## All living enemies (slimes and birds) within radius, excluding instance IDs in `exclude`
func find_enemies_in_radius(at: Vector2, radius: float, exclude: Dictionary = {}) -> Array[Node2D]:
	var results: Array[Node2D] = []
	var seen := exclude.duplicate()
	var max_dist_sq := radius * radius
	for group in [&"enemy", &"birds"]:
		for node in get_tree().get_nodes_in_group(group):
			var id := node.get_instance_id()
			if seen.has(id) or not node is Node2D:
				continue
			if node.get("is_dead") or not node.has_method("take_damage"):
				continue
			if at.distance_squared_to(node.global_position) <= max_dist_sq:
				seen[id] = true
				results.append(node as Node2D)
	return results


## Helper to fetch an enemy's StatusEffects component (works for BaseEnemy and BirdEnemy)
static func get_enemy_status(enemy: Node) -> StatusEffects:
	if enemy == null:
		return null
	var s = enemy.get("status")
	if s is StatusEffects:
		return s as StatusEffects
	return enemy.get_node_or_null("StatusEffects") as StatusEffects


func _title() -> String:
	return upgrade.title if upgrade else String(name)


## 1340 -> "1,340"
static func format_number(value: float) -> String:
	var text := str(roundi(value))
	var negative := text.begins_with("-")
	if negative:
		text = text.substr(1)
	var i := text.length() - 3
	while i > 0:
		text = text.insert(i, ",")
		i -= 3
	return ("-" if negative else "") + text

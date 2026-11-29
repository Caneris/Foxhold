extends UpgradeEffect
## Ricochet: a thrower arrow hit jumps to the nearest other enemy within
## BOUNCE_RANGE for BOUNCE_FACTOR of the damage. One jump per stack (chain).
## Bounces have the source &"bounce" and never trigger Ricochet again: the
## whole chain runs here.

const BOUNCE_RANGE: float = 80.0
const BOUNCE_FACTOR: float = 0.5
const NUMBER_COLOR := Color(0.55, 0.85, 1.0)


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)


func _on_enemy_hit(enemy: Node, amount: float, source: StringName) -> void:
	if source != &"thrower" or not enemy is Node2D:
		return
	var hit_ids := {enemy.get_instance_id(): true}
	var from := enemy as Node2D
	var next := _find_nearest(from.global_position, hit_ids)
	if next == null or not can_trigger():
		return

	var damage := amount * BOUNCE_FACTOR
	var total := 0.0
	for i in stacks:
		if next == null:
			break
		hit_ids[next.get_instance_id()] = true
		DamageNumber.spawn(next.get("game_world"), next.global_position, damage, NUMBER_COLOR)
		next.take_damage(damage, &"bounce")
		total += damage
		from = next
		next = _find_nearest(from.global_position, hit_ids)
	report(total)


## Nearest living enemy (slime or bird) within BOUNCE_RANGE that was not hit yet
func _find_nearest(at: Vector2, exclude: Dictionary) -> Node2D:
	var best: Node2D = null
	var best_dist := BOUNCE_RANGE * BOUNCE_RANGE
	# birds are in both groups: exclude makes doubles harmless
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


func get_stat_line() -> String:
	return "%s: %s damage" % [_title(), format_number(total_value)]

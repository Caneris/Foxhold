extends UpgradeEffect
## Ricochet: a archer arrow hit jumps to the nearest other enemy within
## BOUNCE_RANGE for BOUNCE_FACTOR of the damage. One jump per stack (chain).
## Bounces have the source &"bounce" and never trigger Ricochet again: the
## whole chain runs here.

const BOUNCE_RANGE: float = 80.0
const BOUNCE_FACTOR: float = 0.5
const NUMBER_COLOR := Color(0.55, 0.85, 1.0)


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)


func _on_enemy_hit(enemy: Node, amount: float, source: StringName) -> void:
	if source != &"archer" or not enemy is Node2D:
		return
	var hit_ids := {enemy.get_instance_id(): true}
	var from := enemy as Node2D
	var next := find_nearest_enemy(from.global_position, BOUNCE_RANGE, hit_ids)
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
		next = find_nearest_enemy(from.global_position, BOUNCE_RANGE, hit_ids)
	report(total)


func get_stat_line() -> String:
	return "%s: %s damage" % [_title(), format_number(total_value)]

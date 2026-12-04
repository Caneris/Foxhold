extends UpgradeEffect
## Blitz-Klick: click hits chain lightning to 1 other enemy within 80 px for
## 50% damage (source &"lightning"). +1 jump per stack.
## Lightning hits do not re-trigger click elements (no infinite chains).

@export var chain_range: float = 80.0
@export var damage_factor: float = 0.5
const NUMBER_COLOR := Color(0.95, 0.9, 0.35)


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)


func _on_enemy_hit(enemy: Node, amount: float, source: StringName) -> void:
	if source != &"click" or not enemy is Node2D:
		return
	var hit_ids := {enemy.get_instance_id(): true}
	var from := enemy as Node2D
	var next := find_nearest_enemy(from.global_position, chain_range, hit_ids)
	if next == null or not can_trigger():
		return

	var damage := amount * damage_factor
	var total := 0.0
	for i in stacks:
		if next == null:
			break
		hit_ids[next.get_instance_id()] = true
		DamageNumber.spawn(next.get("game_world"), next.global_position, damage, NUMBER_COLOR)
		next.take_damage(damage, &"lightning")
		total += damage
		from = next
		next = find_nearest_enemy(from.global_position, chain_range, hit_ids)
	report(total)


func get_stat_line() -> String:
	return "%s: %s lightning damage" % [_title(), format_number(total_value)]

extends UpgradeEffect
## Überladung (Combo: Glut-Klick + Blitz-Klick): burning enemies hit by
## lightning spread &"burn" to all other enemies within 40 px.

@export var spread_radius: float = 40.0


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)


func _on_enemy_hit(enemy: Node, _amount: float, source: StringName) -> void:
	if source != &"lightning" or not enemy is Node2D:
		return
	if not is_instance_valid(enemy):
		return
	var status := get_enemy_status(enemy)
	if status == null or not status.has(&"burn"):
		return

	var burn_data := status.get_effect(&"burn")
	var remaining: float = float(burn_data.get("remaining", 0.0))
	var strength: float = float(burn_data.get("strength", 0.0))
	var tick_interval: float = float(burn_data.get("tick_interval", StatusEffects.DEFAULT_BURN_TICK_INTERVAL))
	if remaining <= 0.0 or strength <= 0.0:
		return

	var targets := find_enemies_in_radius((enemy as Node2D).global_position, spread_radius, {enemy.get_instance_id(): true})
	if targets.is_empty() or not can_trigger():
		return

	var spread_count := 0
	for target in targets:
		var target_status := get_enemy_status(target)
		if target_status == null:
			continue
		target_status.apply(&"burn", remaining, strength, &"fire", tick_interval)
		spread_count += 1
	if spread_count > 0:
		report(float(spread_count))


func get_stat_line() -> String:
	return "%s: spread burn %d×" % [_title(), roundi(total_value)]

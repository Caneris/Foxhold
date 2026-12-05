extends UpgradeEffect
## Thorn Heart: an enemy that hits the heart loses MAX_HEALTH_FRACTION_PER_STACK
## of its max health per stack (source &"thorns"). A share instead of a fixed
## value, so the card keeps up with the enemy health growing every wave.
## Only melee attackers are hit: ranged projectiles pass themselves as the
## attacker (no take_damage), so they never trigger it.

const MAX_HEALTH_FRACTION_PER_STACK: float = 0.25
const NUMBER_COLOR := Color(0.6, 1.0, 0.45)


func _connect_events() -> void:
	GameEvents.heart_damaged.connect(_on_heart_damaged)


func _on_heart_damaged(_amount: float, attacker: Node) -> void:
	if attacker == null or not is_instance_valid(attacker) or not attacker is Node2D:
		return
	if attacker.get("is_dead") or not attacker.has_method("take_damage") \
			or not attacker.has_method("get_max_health"):
		return
	if not can_trigger():
		return
	var damage: float = attacker.get_max_health() * MAX_HEALTH_FRACTION_PER_STACK * stacks
	DamageNumber.spawn(attacker.get("game_world"), attacker.global_position, damage, NUMBER_COLOR)
	attacker.take_damage(damage, &"thorns")
	report(damage)


func get_stat_line() -> String:
	return "%s: %s damage reflected" % [_title(), format_number(total_value)]

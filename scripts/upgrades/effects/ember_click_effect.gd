extends UpgradeEffect
## Glut-Klick: click hits apply &"burn" for 3 s (2 ticks/s, 15% click damage
## per tick, source &"fire"). Each extra stack adds +1 s burn duration.

@export var base_duration: float = 3.0
@export var duration_per_stack: float = 1.0
@export var tick_interval: float = 0.5
@export var damage_factor: float = 0.15


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)


func _on_enemy_hit(enemy: Node, amount: float, source: StringName) -> void:
	if source == &"fire":
		report(amount)
		return
	if source != &"click" or not is_instance_valid(enemy) or enemy.get("is_dead"):
		return
	var status := get_enemy_status(enemy)
	if status == null or not can_trigger():
		return
	var duration := base_duration + float(stacks - 1) * duration_per_stack
	var tick_damage := amount * damage_factor
	status.apply(&"burn", duration, tick_damage, &"fire", tick_interval)


func get_stat_line() -> String:
	return "%s: %s fire damage" % [_title(), format_number(total_value)]

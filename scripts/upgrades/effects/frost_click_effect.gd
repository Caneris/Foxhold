extends UpgradeEffect
## Frost-Klick: click hits apply &"chill", slowing enemies by 35% for 2 s.
## Each extra stack adds +10% slow strength (capped at 60%).

@export var duration: float = 2.0
@export var base_slow: float = 0.35
@export var slow_per_stack: float = 0.10
@export var max_slow: float = 0.60


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)


func _on_enemy_hit(enemy: Node, _amount: float, source: StringName) -> void:
	if source != &"click" or not is_instance_valid(enemy) or enemy.get("is_dead"):
		return
	var status := get_enemy_status(enemy)
	if status == null or not can_trigger():
		return
	var strength := minf(base_slow + float(stacks - 1) * slow_per_stack, max_slow)
	status.apply(&"chill", duration, strength, &"click")
	report(1.0)


func get_stat_line() -> String:
	return "%s: chilled %d×" % [_title(), trigger_count]

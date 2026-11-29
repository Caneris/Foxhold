extends UpgradeEffect
## Bulwark: after every wave each intact wall gets +HP_PER_STACK max health per
## stack and heals by the same amount.

const HP_PER_STACK: int = 2


func _connect_events() -> void:
	GameEvents.wave_completed.connect(_on_wave_completed)


func _on_wave_completed(_wave_number: int) -> void:
	if main == null or not "wall_array" in main:
		return
	var amount := HP_PER_STACK * stacks
	var total := 0
	for wall in main.wall_array:
		if is_instance_valid(wall) and not wall.is_destroyed and not wall.is_queued_for_deletion():
			wall.add_max_health(amount)
			total += amount
	if total > 0 and can_trigger():
		report(total)


func get_stat_line() -> String:
	return "%s: +%s wall HP" % [_title(), format_number(total_value)]

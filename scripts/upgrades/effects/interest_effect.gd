extends UpgradeEffect
## Interest: after every wave +RATE of the current gold, at most
## MAX_PER_STACK per stack.

const RATE: float = 0.15
const MAX_PER_STACK: int = 30


func _connect_events() -> void:
	GameEvents.wave_completed.connect(_on_wave_completed)


func _on_wave_completed(_wave_number: int) -> void:
	if main == null or not main.has_method("update_coin_count"):
		return
	var gold: int = mini(floori(main.coin_count * RATE), MAX_PER_STACK * stacks)
	if gold <= 0 or not can_trigger():
		return
	main.update_coin_count(gold)
	report(gold)


func get_stat_line() -> String:
	return "%s: +%s gold" % [_title(), format_number(total_value)]

extends UpgradeEffect
## Momentum: a kill by a click refunds one click charge (never above the
## maximum). Only click kills count, so Ricochet/Thorn kills don't trigger it.


func _connect_events() -> void:
	GameEvents.enemy_killed.connect(_on_enemy_killed)


func _on_enemy_killed(_enemy: Node, source: StringName) -> void:
	if source != &"click" or main == null or not "click_charges" in main:
		return
	var charges: ClickCharges = main.click_charges
	if charges.charges >= charges.get_max_charges() or not can_trigger():
		return
	var refunded := charges.refund(1)
	if refunded > 0:
		report(refunded)


func get_stat_line() -> String:
	var n := roundi(total_value)
	return "%s: %s charge%s refunded" % [_title(), format_number(n), "" if n == 1 else "s"]

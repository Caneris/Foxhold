extends UpgradeEffect
## Schockfrost (Combo: Frost-Klick + Blitz-Klick): lightning damage dealt to a
## chilled enemy is doubled.

@export var bonus_multiplier: float = 1.0
const NUMBER_COLOR := Color(0.5, 0.95, 1.0)

var _applying_bonus: bool = false


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)


func _on_enemy_hit(enemy: Node, amount: float, source: StringName) -> void:
	if _applying_bonus or source != &"lightning":
		return
	if not is_instance_valid(enemy) or enemy.get("is_dead"):
		return
	var status := get_enemy_status(enemy)
	if status == null or not status.has(&"chill"):
		return
	if not can_trigger():
		return

	var bonus := amount * bonus_multiplier
	_applying_bonus = true
	if enemy is Node2D:
		DamageNumber.spawn(enemy.get("game_world"), (enemy as Node2D).global_position, bonus, NUMBER_COLOR)
	enemy.take_damage(bonus, &"lightning")
	_applying_bonus = false
	report(bonus)


func get_stat_line() -> String:
	return "%s: +%s bonus damage" % [_title(), format_number(total_value)]

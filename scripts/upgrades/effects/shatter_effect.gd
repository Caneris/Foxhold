extends UpgradeEffect
## Zerspringen (Combo: Frost-Klick + Glut-Klick): fire damage hitting a chilled
## enemy removes &"chill" and immediately deals AoE damage (40 px, 100% click
## damage, source &"shatter").

@export var shatter_radius: float = 40.0
@export var damage_factor: float = 1.0
const NUMBER_COLOR := Color(0.85, 0.95, 1.0)


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)


func _on_enemy_hit(enemy: Node, _amount: float, source: StringName) -> void:
	if source != &"fire" or not enemy is Node2D:
		return
	if not is_instance_valid(enemy):
		return
	var status := get_enemy_status(enemy)
	if status == null or not status.has(&"chill"):
		return
	if not can_trigger():
		return

	status.remove(&"chill")
	var center := (enemy as Node2D).global_position
	var damage := float(GameManager.player_stats.click_damage) * damage_factor
	var targets := find_enemies_in_radius(center, shatter_radius)
	var total := 0.0
	for target in targets:
		if not is_instance_valid(target) or target.get("is_dead"):
			continue
		DamageNumber.spawn(target.get("game_world"), target.global_position, damage, NUMBER_COLOR)
		target.take_damage(damage, &"shatter")
		total += damage
	report(total)


func get_stat_line() -> String:
	return "%s: %s shatter damage" % [_title(), format_number(total_value)]

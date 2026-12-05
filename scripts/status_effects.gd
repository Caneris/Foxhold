class_name StatusEffects
extends Node
## Reusable status-effect component for enemies (BaseEnemy).
## Tracks timed effects such as &"slow", &"chill", &"burn" and the enemies'
## own buff &"warcry" (strength = damage factor, speed_mult = speed factor).

signal effect_applied(id: StringName)
signal effect_ended(id: StringName)

const MIN_SPEED_MULTIPLIER: float = 0.2
const DEFAULT_BURN_TICK_INTERVAL: float = 0.5
const SLOW_EFFECT_IDS: Array[StringName] = [&"slow", &"chill"]
const VISUAL_EFFECT_IDS: Array[StringName] = [&"chill", &"burn"]
## Buffs: strength is a damage factor (> 1), "speed_mult" a speed factor (> 1)
const BUFF_EFFECT_IDS: Array[StringName] = [&"warcry"]
const FIRE_NUMBER_COLOR := Color(1.0, 0.55, 0.2)

## id (StringName) -> {remaining: float, strength: float, tick_timer: float, tick_interval: float, source: StringName, speed_mult: float}
var _effects: Dictionary = {}
## Application order (most recent last) for resolving visual tint priority
var _order: Array[StringName] = []
## Effect ids this host ignores (set from EnemyStats.immune_effects)
var immune_effects: Array[StringName] = []


## Applies or refreshes a status effect. If already active, refreshes duration
## (never shortening a longer remaining duration) and keeps max(old, new) strength.
## speed_mult: speed factor of a buff (BUFF_EFFECT_IDS), 1.0 for all others.
func apply(id: StringName, duration: float, strength: float, source: StringName = &"other", tick_interval: float = 0.0, speed_mult: float = 1.0) -> void:
	if duration <= 0.0 or id in immune_effects:
		return
	var interval := tick_interval
	if id == &"burn" and interval <= 0.0:
		interval = DEFAULT_BURN_TICK_INTERVAL

	if _effects.has(id):
		var data: Dictionary = _effects[id]
		data["remaining"] = maxf(float(data["remaining"]), duration)
		data["strength"] = maxf(float(data["strength"]), strength)
		data["source"] = source
		data["speed_mult"] = maxf(float(data.get("speed_mult", 1.0)), speed_mult)
		if interval > 0.0:
			data["tick_interval"] = interval
	else:
		_effects[id] = {
			"remaining": duration,
			"strength": strength,
			"tick_timer": interval,
			"tick_interval": interval,
			"source": source,
			"speed_mult": speed_mult,
		}

	_order.erase(id)
	_order.append(id)
	effect_applied.emit(id)


## Removes an active effect immediately (e.g. Shatter consuming &"chill")
func remove(id: StringName) -> bool:
	if not _effects.has(id):
		return false
	_effects.erase(id)
	_order.erase(id)
	effect_ended.emit(id)
	return true


func has(id: StringName) -> bool:
	return _effects.has(id)


func get_effect(id: StringName) -> Dictionary:
	return _effects.get(id, {})


## Product of all active slow effects (clamped to [MIN_SPEED_MULTIPLIER, 1.0])
## times the speed factor of active buffs
func get_speed_multiplier() -> float:
	var mult := 1.0
	for id in SLOW_EFFECT_IDS:
		if _effects.has(id):
			var slow_strength := clampf(float(_effects[id]["strength"]), 0.0, 1.0)
			mult *= (1.0 - slow_strength)
	mult = clampf(mult, MIN_SPEED_MULTIPLIER, 1.0)
	for id in BUFF_EFFECT_IDS:
		if _effects.has(id):
			mult *= maxf(float(_effects[id].get("speed_mult", 1.0)), 1.0)
	return mult


## Product of the damage factors of all active buffs (1.0 without a buff)
func get_damage_multiplier() -> float:
	var mult := 1.0
	for id in BUFF_EFFECT_IDS:
		if _effects.has(id):
			mult *= maxf(float(_effects[id]["strength"]), 1.0)
	return mult


## Most recently applied effect that defines a visual tint, or &"" if none
func get_latest_visual_effect() -> StringName:
	for i in range(_order.size() - 1, -1, -1):
		var id := _order[i]
		if id in VISUAL_EFFECT_IDS and _effects.has(id):
			return id
	return &""


func _physics_process(delta: float) -> void:
	if _effects.is_empty():
		return
	var host := get_parent()
	if host == null or host.get("is_dead"):
		return

	var ids := _effects.keys()
	for id in ids:
		if not _effects.has(id):
			continue
		var data: Dictionary = _effects[id]
		var interval: float = float(data["tick_interval"])
		if interval > 0.0 and float(data["strength"]) > 0.0:
			data["tick_timer"] = float(data["tick_timer"]) - delta
			while float(data["tick_timer"]) <= 0.0 and float(data["remaining"]) > 0.0:
				data["tick_timer"] = float(data["tick_timer"]) + interval
				var dmg: float = float(data["strength"])
				var src: StringName = data["source"]
				if host.has_method("take_damage"):
					if host is Node2D and src == &"fire":
						DamageNumber.spawn(host.get("game_world"), host.global_position, dmg, FIRE_NUMBER_COLOR)
					host.take_damage(dmg, src)
				if not is_instance_valid(host) or host.get("is_dead"):
					return
				# An event listener (e.g. Shatter) might have removed this effect
				if not _effects.has(id):
					break

		if not _effects.has(id):
			continue
		data["remaining"] = float(data["remaining"]) - delta
		if float(data["remaining"]) <= 0.0:
			_effects.erase(id)
			_order.erase(id)
			effect_ended.emit(id)

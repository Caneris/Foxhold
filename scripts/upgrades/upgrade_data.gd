class_name UpgradeData
extends Resource
## One upgrade card of the roguelite card choice. The base class changes one
## numeric field of PlayerStats (ADD or MULTIPLY). Effect cards set
## effect_script instead (stat stays empty): UpgradeManager then creates an
## UpgradeEffect node that reacts to GameEvents.

enum Rarity { COMMON, RARE, EPIC }
enum Operation { ADD, MULTIPLY }

@export var id: StringName
@export var title: String
@export_multiline var description: String
@export var icon: Texture2D
@export var rarity: Rarity = Rarity.COMMON
## How often this card can be taken per run (0 = unlimited)
@export var max_stacks: int = 5
## Card IDs the player must already own before this card can be offered
@export var requires: Array[StringName] = []

@export_group("Effect")
## Script extending UpgradeEffect. Set = effect card (stat is ignored).
@export var effect_script: Script

@export_group("Stat change")
## Field name in PlayerStats
@export var stat: StringName
@export var operation: Operation = Operation.ADD
@export var amount: float = 0.0
## Optional clamp, e.g. archer_accuracy max 1.0 (ignored if min == max)
@export var clamp_min: float = 0.0
@export var clamp_max: float = 0.0


## Virtual: subclasses can override this for special effects later.
func apply(stats: PlayerStats) -> void:
	# effect cards change no stat, UpgradeManager creates their effect node
	if is_effect() or not is_valid(stats):
		return
	var current = stats.get(stat)
	var value : float = float(current)
	match operation:
		Operation.ADD:
			value += amount
		Operation.MULTIPLY:
			value *= amount
	if not is_equal_approx(clamp_min, clamp_max):
		value = clampf(value, clamp_min, clamp_max)
	# keep the field's type (int fields are rounded)
	if typeof(current) == TYPE_INT:
		stats.set(stat, roundi(value))
	else:
		stats.set(stat, value)


## Whether this card can be applied to stats. Reports a broken card with its id.
func is_valid(stats: PlayerStats) -> bool:
	if is_effect():
		if not effect_script.can_instantiate():
			push_error("Upgrade '%s': effect_script cannot be instantiated" % id)
			return false
		return true
	for property in stats.get_property_list():
		if property.name == String(stat):
			if property.type == TYPE_INT or property.type == TYPE_FLOAT:
				return true
			push_error("Upgrade '%s': PlayerStats.%s is not a number" % [id, stat])
			return false
	push_error("Upgrade '%s': PlayerStats has no field '%s'" % [id, stat])
	return false


## Effect card (UpgradeEffect node) instead of a stat change
func is_effect() -> bool:
	return effect_script != null


## Whether all required prerequisite cards have been taken at least once
func meets_requirements(taken: Dictionary) -> bool:
	for req_id in requires:
		if int(taken.get(req_id, 0)) <= 0:
			return false
	return true


## Display name of a rarity (shown on the cards)
static func get_rarity_name(value: Rarity) -> String:
	match value:
		Rarity.RARE:
			return "Rare"
		Rarity.EPIC:
			return "Epic"
	return "Common"

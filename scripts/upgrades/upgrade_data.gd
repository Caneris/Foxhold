class_name UpgradeData
extends Resource
## One upgrade card of the roguelite card choice. The base class changes one
## numeric field of PlayerStats (ADD or MULTIPLY). Cards with special effects
## become subclasses that override apply() (and is_valid() if needed).

enum Rarity { COMMON, RARE, EPIC }
enum Operation { ADD, MULTIPLY }

@export var id: StringName
@export var title: String
@export_multiline var description: String
@export var icon: Texture2D
@export var rarity: Rarity = Rarity.COMMON
## How often this card can be taken per run (0 = unlimited)
@export var max_stacks: int = 5

@export_group("Stat change")
## Field name in PlayerStats
@export var stat: StringName
@export var operation: Operation = Operation.ADD
@export var amount: float = 0.0
## Optional clamp, e.g. thrower_accuracy max 1.0 (ignored if min == max)
@export var clamp_min: float = 0.0
@export var clamp_max: float = 0.0


## Virtual: subclasses can override this for special effects later.
func apply(stats: PlayerStats) -> void:
	if not is_valid(stats):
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
	for property in stats.get_property_list():
		if property.name == String(stat):
			if property.type == TYPE_INT or property.type == TYPE_FLOAT:
				return true
			push_error("Upgrade '%s': PlayerStats.%s is not a number" % [id, stat])
			return false
	push_error("Upgrade '%s': PlayerStats has no field '%s'" % [id, stat])
	return false


## Display name of a rarity (German, shown on the cards)
static func get_rarity_name(value: Rarity) -> String:
	match value:
		Rarity.RARE:
			return "Selten"
		Rarity.EPIC:
			return "Episch"
	return "Gewöhnlich"

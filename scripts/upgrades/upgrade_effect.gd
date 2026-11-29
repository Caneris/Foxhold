class_name UpgradeEffect
extends Node
## Base class of the effect upgrade cards. UpgradeManager creates one node per
## effect card (as its own child, so it is gone with the main scene on restart)
## the first time the card is taken; further stacks only raise `stacks`.
## Subclasses connect to GameEvents in _connect_events() and call report()
## whenever they did something.

## At most this many triggers per second (protects against runaway chains)
const MAX_TRIGGERS_PER_SECOND: int = 10

signal triggered(effect: UpgradeEffect)

## The card this effect belongs to (title / rarity for the UI)
var upgrade: UpgradeData
## The main scene (coins, click charges, walls)
var main: Node
var stacks: int = 1
## Run statistics (game over menu)
var trigger_count: int = 0
## Damage / gold / HP the effect produced
var total_value: float = 0.0

var _window_time: float = 0.0
var _window_triggers: int = 0


func _ready() -> void:
	_connect_events()


## Virtual: connect to the GameEvents signals here
func _connect_events() -> void:
	pass


func _process(delta: float) -> void:
	_window_time += delta
	if _window_time >= 1.0:
		_window_time = 0.0
		_window_triggers = 0


## Whether the effect may trigger now. Uses up one trigger of the current
## second, so call it only right before the effect really happens.
func can_trigger() -> bool:
	if _window_triggers >= MAX_TRIGGERS_PER_SECOND:
		return false
	_window_triggers += 1
	return true


## Counts one trigger, adds its value to the statistics, emits triggered
func report(value: float) -> void:
	trigger_count += 1
	total_value += value
	triggered.emit(self)


## Virtual: one line for the run statistics, e.g. "Interest: +96 gold"
func get_stat_line() -> String:
	return "%s: triggered %d×" % [_title(), trigger_count]


func _title() -> String:
	return upgrade.title if upgrade else String(name)


## 1340 -> "1,340"
static func format_number(value: float) -> String:
	var text := str(roundi(value))
	var negative := text.begins_with("-")
	if negative:
		text = text.substr(1)
	var i := text.length() - 3
	while i > 0:
		text = text.insert(i, ",")
		i -= 3
	return ("-" if negative else "") + text

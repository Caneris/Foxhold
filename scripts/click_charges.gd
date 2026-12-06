extends Node
class_name ClickCharges
## Click attacks cost charges: clicking stays a support, the foxlings are the
## main defence. One charge per click on an enemy, charges refill one by one
## over time up to the maximum. Maximum and recharge time come from
## GameManager.player_stats (read every frame, so upgrades apply at once).
## Enemies ask main.try_use_click_charge() before they take click damage.

signal charges_changed(current: int, maximum: int)
## A click was made without a charge left (for feedback)
signal charge_denied

## Also let clicks on items (coins) cost a charge (coins can only be clicked
## during a wave, in the build phase they fly to the heart on their own).
## Off: only attacks cost.
@export var item_pickup_costs_charge: bool = true

var charges: int = 0
## Seconds the next charge has already been recharging
var recharge_progress: float = 0.0


func _ready() -> void:
	# deferred: GameManager resets the player stats in main's _ready (after ours)
	reset.call_deferred()


func reset() -> void:
	charges = get_max_charges()
	recharge_progress = 0.0
	charges_changed.emit(charges, get_max_charges())


func get_max_charges() -> int:
	return maxi(GameManager.player_stats.max_click_charges, 0)


func get_charge_time() -> float:
	return maxf(GameManager.player_stats.click_charge_time, 0.01)


## 0..1 progress of the charge that is refilling right now
func get_recharge_ratio() -> float:
	if charges >= get_max_charges():
		return 0.0
	return clampf(recharge_progress / get_charge_time(), 0.0, 1.0)


func _process(delta: float) -> void:
	var maximum := get_max_charges()
	if charges >= maximum:
		if charges > maximum: # maximum was lowered
			charges = maximum
			charges_changed.emit(charges, maximum)
		recharge_progress = 0.0
		return

	recharge_progress += delta
	var charge_time := get_charge_time()
	var changed := false
	while recharge_progress >= charge_time and charges < maximum:
		recharge_progress -= charge_time
		charges += 1
		changed = true
	if charges >= maximum:
		recharge_progress = 0.0
	if changed:
		charges_changed.emit(charges, maximum)


## Gives charges back (never above the maximum). Returns how many were added.
func refund(amount: int = 1) -> int:
	var maximum := get_max_charges()
	var added := clampi(maximum - charges, 0, maxi(amount, 0))
	if added <= 0:
		return 0
	charges += added
	if charges >= maximum:
		recharge_progress = 0.0
	charges_changed.emit(charges, maximum)
	return added


## Uses one charge. Returns false (and emits charge_denied) if none is left.
func try_use() -> bool:
	if charges <= 0:
		charge_denied.emit()
		return false
	charges -= 1
	charges_changed.emit(charges, get_max_charges())
	return true

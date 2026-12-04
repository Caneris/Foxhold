class_name UpgradeManager
extends Node
## Roguelite card choice: every upgrade_every_n_waves completed waves the player
## is offered choices_per_offer different cards and takes exactly one. The cards
## change GameManager.player_stats (a fresh copy per run). Lives in the main
## scene (not an autoload), so the cards taken reset with every new run.
## main.gd shows the choice screen and calls choose() / skip_offer().

## A card was applied to GameManager.player_stats
signal upgrade_applied(upgrade: UpgradeData)
## The current offer is over (a card was chosen or the offer was skipped)
signal offer_finished
## An effect card was taken for the first time (its node now exists)
signal effect_added(effect: UpgradeEffect)

@export var pool: UpgradePool
## Offer cards after every n-th completed wave (2 = after wave 2, 4, 6, ...)
@export var upgrade_every_n_waves: int = 2
@export var choices_per_offer: int = 3
## Relative chance of each rarity when a card is drawn
@export var rarity_weights: Dictionary = {
	UpgradeData.Rarity.COMMON: 70,
	UpgradeData.Rarity.RARE: 25,
	UpgradeData.Rarity.EPIC: 5,
}

## Card id -> how often it was taken in this run
var taken: Dictionary = {}
## Card id -> UpgradeEffect node of the effect cards taken in this run
var effects: Dictionary = {}


func _ready() -> void:
	# Veterans card: knights get stronger after every wave
	GameEvents.wave_completed.connect(_on_wave_completed)
	# report broken cards right away instead of when they are picked
	if pool == null:
		push_error("UpgradeManager: no upgrade pool set")
		return
	var ids := {}
	for upgrade in pool.upgrades:
		if upgrade == null:
			push_error("UpgradeManager: empty entry in the upgrade pool")
			continue
		if ids.has(upgrade.id):
			push_error("UpgradeManager: duplicate upgrade id '%s'" % upgrade.id)
		ids[upgrade.id] = true
		upgrade.is_valid(GameManager.player_stats)


## Veterans: knight_damage_mult grows by knight_veteran_rate per completed
## wave (compounds, 0 = card not taken)
func _on_wave_completed(_wave_number: int) -> void:
	var stats := GameManager.player_stats
	if stats.knight_veteran_rate > 0.0:
		stats.knight_damage_mult *= 1.0 + stats.knight_veteran_rate


## Whether cards are offered after this many completed waves
func should_offer(completed_waves: int) -> bool:
	if upgrade_every_n_waves <= 0 or completed_waves <= 0:
		return false
	return completed_waves % upgrade_every_n_waves == 0


func get_stacks(upgrade: UpgradeData) -> int:
	return taken.get(upgrade.id, 0)


## Whether the card can still be taken in this run (max_stacks 0 = unlimited, plus `requires`)
func is_available(upgrade: UpgradeData) -> bool:
	if upgrade.max_stacks > 0 and get_stacks(upgrade) >= upgrade.max_stacks:
		return false
	return upgrade.meets_requirements(taken)


## Draws up to choices_per_offer different available cards, weighted by rarity.
## Returns fewer if fewer are available (empty: skip the offer).
func draw_choices() -> Array[UpgradeData]:
	var candidates: Array[UpgradeData] = []
	if pool:
		for upgrade in pool.get_available(taken):
			if _get_weight(upgrade) > 0.0:
				candidates.append(upgrade)

	var choices: Array[UpgradeData] = []
	while choices.size() < choices_per_offer and not candidates.is_empty():
		var picked := _pick_weighted(candidates)
		choices.append(picked)
		candidates.erase(picked)  # no duplicates within one offer
	return choices


## Applies the card to the run's player stats and finishes the offer
func choose(upgrade: UpgradeData) -> void:
	upgrade.apply(GameManager.player_stats)
	taken[upgrade.id] = get_stacks(upgrade) + 1
	if upgrade.is_effect():
		_add_effect_stack(upgrade)
	print("Upgrade taken: %s (%d)" % [upgrade.id, taken[upgrade.id]])
	upgrade_applied.emit(upgrade)
	offer_finished.emit()


## Ends an offer without a card (e.g. nothing left to offer)
func skip_offer() -> void:
	offer_finished.emit()


## First stack: creates the effect node (child of this manager, so it is freed
## with the main scene on restart). Further stacks only raise its stacks.
func _add_effect_stack(upgrade: UpgradeData) -> void:
	var effect: UpgradeEffect = effects.get(upgrade.id)
	if effect:
		effect.stacks += 1
		return
	effect = upgrade.effect_script.new() as UpgradeEffect
	if effect == null:
		push_error("Upgrade '%s': effect_script does not extend UpgradeEffect" % upgrade.id)
		return
	effect.name = "Effect_" + String(upgrade.id)
	effect.upgrade = upgrade
	effect.main = get_parent()
	effects[upgrade.id] = effect
	add_child(effect)
	effect_added.emit(effect)


## One statistics line per effect card taken in this run (game over menu)
func get_effect_stat_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	for id in effects:
		lines.append(effects[id].get_stat_line())
	return lines


## "id ×n" lines of all cards taken in this run (debug label)
func get_taken_summary() -> String:
	var lines: PackedStringArray = []
	for id in taken:
		lines.append("%s ×%d" % [id, taken[id]])
	return "\n".join(lines)


func _get_weight(upgrade: UpgradeData) -> float:
	return float(rarity_weights.get(upgrade.rarity, 0))


func _pick_weighted(candidates: Array[UpgradeData]) -> UpgradeData:
	var total := 0.0
	for upgrade in candidates:
		total += _get_weight(upgrade)
	var roll := randf() * total
	for upgrade in candidates:
		roll -= _get_weight(upgrade)
		if roll < 0.0:
			return upgrade
	return candidates.back()

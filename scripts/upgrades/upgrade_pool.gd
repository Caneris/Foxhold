class_name UpgradePool
extends Resource
## All upgrade cards that can be offered (one .tres per card in
## res://Resources/upgrades/). Listed explicitly instead of loading a folder
## with DirAccess, which is unreliable in exported builds.

@export var upgrades: Array[UpgradeData] = []


## Returns all cards in the pool whose stack limit and `requires` are satisfied
func get_available(taken: Dictionary) -> Array[UpgradeData]:
	var result: Array[UpgradeData] = []
	for upgrade in upgrades:
		if upgrade == null:
			continue
		if upgrade.max_stacks > 0 and int(taken.get(upgrade.id, 0)) >= upgrade.max_stacks:
			continue
		if not upgrade.meets_requirements(taken):
			continue
		result.append(upgrade)
	return result

class_name CostData
extends Resource
## All prices of the game. The single source is res://Resources/cost_data.tres
## (referenced by main.tscn); the defaults below mirror that file.
##
## price = base_cost * (1 + count_growth) ^ n_bought * (1 + inflation_rate) ^ (wave - 1)
## n_bought is the number of purchases of this item in the running round
## (main.gd counts them). Items in flat_cost_items always cost the base price.

@export var base_costs : Dictionary = {
	"House": 30,
	"Knight_Foxling": 20,
	"Worker_Foxling": 30,
	"Thrower_Foxling": 30,
	"House_Upgrade": 30,
	"Wall": 50,
	"Upgrade_Wall": 30,
	"Repair_Wall": 20,
	"Heal": 10,
	"Destroy_Wall": 0,
	"Destroy_House": 0,
	"Click_Upgrade": 40,
}

## Extra cost per wave (0 = off, kept as an option)
@export var inflation_rate : float = 0.0
## Extra cost per unit of the same item already bought (0.35 = +35 %)
@export var count_growth : float = 0.35
## Items with their own count_growth instead of the default
@export var count_growth_overrides : Dictionary = {
	"Click_Upgrade": 0.28,
}
## Items whose price never grows with the number bought
@export var flat_cost_items : Array[String] = [
	"Heal", "Repair_Wall", "Destroy_Wall", "Destroy_House",
]


func get_count_growth(item_name: String) -> float:
	return count_growth_overrides.get(item_name, count_growth)


## Price of the next unit of item_name in the given wave, n_bought units of it
## having been bought before. growth_mult scales the item's count growth
## (e.g. the Fox Factory card: 0 = the price never grows).
func get_cost(item_name: String, wave: int, n_bought: int = 0, growth_mult: float = 1.0) -> int:
	var multiplier : float = (1.0 + inflation_rate) ** (maxi(wave, 1) - 1)
	if not item_name in flat_cost_items:
		multiplier *= (1.0 + get_count_growth(item_name) * growth_mult) ** maxi(n_bought, 0)
	return roundi(base_costs.get(item_name, 0) * multiplier)

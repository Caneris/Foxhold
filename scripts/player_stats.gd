class_name PlayerStats
extends Resource
## Upgradable player values in one place. Later roguelite upgrades only have to
## change a number here (GameManager.player_stats, a fresh copy per round).
## Systems read the values every time they need them, so a change applies at once.

@export_group("Click charges")
## Maximum number of stored click charges
@export var max_click_charges: int = 5
## Seconds to recharge one click charge
@export var click_charge_time: float = 0.8

@export_group("Thrower foxlings")
## 1 = (almost) always hits, 0 = very inaccurate
@export_range(0.0, 1.0) var thrower_accuracy: float = 0.6

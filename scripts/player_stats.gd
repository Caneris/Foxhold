class_name PlayerStats
extends Resource
## Upgradable player values in one place. Later roguelite upgrades only have to
## change a number here (GameManager.player_stats, a fresh copy per round).
## Systems read the values every time they need them, so a change applies at once.

@export_group("Clicks")
## Damage of one click on an enemy (all enemy types, see click_damage_multiplier).
## Raised by the "Click +1" upgrade in the heart menu.
@export var click_damage: int = 3
## Maximum number of stored click charges
@export var max_click_charges: int = 5
## Seconds to recharge one click charge
@export var click_charge_time: float = 0.8

@export_group("Thrower foxlings")
## 1 = (almost) always hits, 0 = very inaccurate
@export_range(0.0, 1.0) var thrower_accuracy: float = 0.6

@export_group("Worker foxlings")
## Half width of a worker's work area around its house (horizontal). Workers
## ignore damaged structures and coins outside of it. Kept small on purpose,
## meant to grow with upgrades.
@export var worker_work_radius: float = 100.0

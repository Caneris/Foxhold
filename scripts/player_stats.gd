class_name PlayerStats
extends Resource
## Upgradable player values in one place. Later roguelite upgrades only have to
## change a number here (GameManager.player_stats, a fresh copy per round).
## Systems read the values every time they need them, so a change applies at once.

## Upper limit of crit_chance, however many crit cards are taken
const MAX_CRIT_CHANCE: float = 0.5

@export_group("Clicks")
## Damage of one click on an enemy (all enemy types, see click_damage_multiplier).
## Raised by the "Click +1" upgrade in the heart menu.
@export var click_damage: int = 3
## Maximum number of stored click charges
@export var max_click_charges: int = 5
## Seconds to recharge one click charge
@export var click_charge_time: float = 0.8
## Chance of a click to be a critical hit (never above MAX_CRIT_CHANCE)
@export var crit_chance: float = 0.05
## Damage factor of a critical click
@export var crit_mult: float = 2.0

@export_group("Knight foxlings")
## Multiplies the knights' damage per hit
@export var knight_damage_mult: float = 1.0
## Divides the knights' attack_cooldown (2.0 = twice as many attacks)
@export var knight_attack_speed_mult: float = 1.0
## After every completed wave knight_damage_mult *= 1 + knight_veteran_rate
## (Veterans card, compounds)
@export var knight_veteran_rate: float = 0.0
## Knight purchase count the knight price is computed with (Fox Factory card:
## the price stops rising when the card is taken). -1 = not frozen.
@export var knight_price_frozen_at: int = -1

@export_group("Archer foxlings")
## 1 = (almost) always hits, 0 = very inaccurate
@export_range(0.0, 1.0) var archer_accuracy: float = 0.8
## Multiplies the damage of the archer projectiles
@export var archer_damage_mult: float = 1.0

@export_group("Worker foxlings")
## Half width of a worker's work area around its house (horizontal). Workers
## ignore damaged structures and coins outside of it. Kept small on purpose,
## meant to grow with upgrades.
@export var worker_work_radius: float = 100.0

@export_group("Economy")
## Multiplies the value of dropped coins (rounded up, at least 1)
@export var coin_value_mult: float = 1.0
## Multiplies the price of houses and walls (rounded up). Not heal or click upgrades.
@export var build_cost_mult: float = 1.0
## Coins still lying in the world when a wave ends fly to the heart on their
## own and count this share of their value (sum rounded at the end). Collecting
## them during the wave (click, workers) is worth more. Magnet card: 1.0.
@export var end_of_wave_coin_factor: float = 0.5

@export_group("Heart")
## Added to the heart's max health (the heart applies it, see heart.sync_max_health)
@export var heart_max_health_bonus: float = 0.0

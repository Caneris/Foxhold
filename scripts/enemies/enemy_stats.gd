class_name EnemyStats
extends Resource
## Data of one enemy type: values, abilities and look. A new enemy is a new
## .tres in Resources/enemies/ plus its SpriteFrames, no new script.
## The behaviour comes from `scene` (ground or ranged enemy); abilities are
## switched on by the fields below.

enum Tier { BASIC, MEDIUM, ELITE, BOSS }
## Coarser grouping for the wave preview (one row each)
enum PreviewTier { SIMPLE, STRONG, ELITE, BOSS }

@export var id: StringName
@export var display_name: String
@export var tier: Tier = Tier.BASIC
## Behaviour scene (ground_enemy or ranged_enemy .tscn)
@export var scene: PackedScene
## Animations: idle, walk, attack, attack2, throw, block, rage, warcry, death (hurt is built but not played)
@export var sprite_frames: SpriteFrames
## Shown in the debug output and as a fallback icon
@export var icon: Texture2D
## Colours of the death burst (hard steps: set the Gradient's interpolation
## to Constant); empty = the preset's (scenes/vfx/death_burst.tscn)
@export var death_colors: Gradient

@export_group("Values")
## Health in wave 1 (the spawner scales it with hp_growth_rate)
@export var max_health: int = 16
@export var speed: float = 80.0
@export var attack_damage: int = 1
## Reach of the sight ray in front of the body centre (melee)
@export var attack_range: float = 6.0
## Frame of the "attack" (ranged: ranged_animation) animation on which the damage is dealt
@export var attack_hit_frame: int = 3
## Frame of the "attack2" animation on which the damage is dealt
@export var attack2_hit_frame: int = 3
## Seconds of idle between two attacks (after the attack animation)
@export var attack_pause: float = 0.5
## Factor on the damage to walls only (bosses: 2.0)
@export var structure_damage_mult: float = 1.0
## Value of the dropped coin (does not grow with the wave)
@export var coin_value: int = 8
## Factor on the player's click damage
@export var click_damage_multiplier: float = 1.0

@export_group("Spawn")
@export var min_wave: int = 1
## 0 = no limit
@export var max_wave: int = 0
## Relative chance among the unlocked basic and medium enemies
@export var spawn_weight: float = 1.0
## Pack size: several enemies from the same spawn point right after each other
@export var group_size: int = 1

@export_group("Abilities")
## Every n-th click is blocked (0 = never). Foxling damage is never blocked.
@export var block_every_n_clicks: int = 0
## Every n-th attack is a heavy one (0 = never): "attack2" (or a slow "attack"
## if there is none) with twice the damage
@export var heavy_attack_every: int = 0
## Animation used against the heart instead of "attack" (empty = "attack")
@export var heart_attack_animation: StringName = &""
## Gold taken from the player per hit on the heart (thief). Dropped again on death.
@export var steal_gold_per_hit: int = 0

@export_subgroup("Ranged")
## > 0: ranged attacker, stops this far from the heart/wall and throws/shoots
@export var ranged_range: float = 0.0
@export var ranged_interval: float = 2.0
## Random +- spread of ranged_range per enemy, so ranged enemies don't stack on one pixel
@export var ranged_range_spread: float = 0.0
## Animation of the ranged attack (hit frame: attack_hit_frame)
@export var ranged_animation: StringName = &"attack"
## Where the projectile leaves, relative to the feet (facing right)
@export var muzzle_offset: Vector2 = Vector2(7, -18)
@export var projectile_scene: PackedScene

@export_subgroup("Rage")
## Health share below which the enemy enrages once (0 = never)
@export var rage_threshold: float = 0.0
@export var rage_speed_mult: float = 1.6
## Factor on the time between attacks while enraged (0.7 = 43 % faster)
@export var rage_attack_interval_mult: float = 0.7

@export_subgroup("Warcry")
## Seconds between two war cries (0 = no war cry)
@export var warcry_interval: float = 0.0
## Seconds after spawning until the first war cry
@export var warcry_first_delay: float = 2.0
@export var warcry_radius: float = 90.0
@export var warcry_duration: float = 4.0
@export var warcry_speed_mult: float = 1.3
@export var warcry_damage_mult: float = 1.5

@export_subgroup("")
## StatusEffects ids that are ignored (e.g. &"burn")
@export var immune_effects: Array[StringName] = []

@export_group("Look")
## Body box (feet on its bottom edge, the enemy's origin is the feet point)
@export var body_size: Vector2 = Vector2(12, 14)
@export var body_offset: Vector2 = Vector2.ZERO
## Click area = body box grown by this on every side
@export var click_padding: float = 3.0
## Position of the (centred) sprite relative to the feet point
@export var sprite_offset: Vector2 = Vector2(0, -15)
## y of the health bar above the feet point
@export var health_bar_offset_y: float = -20.0
@export var scale: float = 1.0


## The wave preview row this enemy is counted in
func get_preview_tier() -> PreviewTier:
	return preview_tier_of(tier)


static func preview_tier_of(p_tier: Tier) -> PreviewTier:
	match p_tier:
		Tier.BASIC:
			return PreviewTier.SIMPLE
		Tier.ELITE:
			return PreviewTier.ELITE
		Tier.BOSS:
			return PreviewTier.BOSS
		_:
			return PreviewTier.STRONG


func is_elite() -> bool:
	return tier == Tier.ELITE


func is_boss() -> bool:
	return tier == Tier.BOSS

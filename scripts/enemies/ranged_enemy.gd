extends GroundEnemy
class_name RangedEnemy
## Stops EnemyStats.ranged_range (+- ranged_range_spread) in front of the
## first intact wall or the heart and throws a projectile (from Muzzle) every
## ranged_interval seconds, released on the hit frame (attack_hit_frame) of
## EnemyStats.ranged_animation. Used by the Axe Thrower (spinning axes).

@onready var muzzle: Marker2D = %Muzzle

var _muzzle_x: float
## This enemy's ranged range (rolled once from ranged_range and its spread)
var _ranged_range: float = 0.0


func _on_enemy_ready() -> void:
	super._on_enemy_ready()
	# no random melee range: the ray length is the ranged range
	if stats and stats.ranged_range > 0.0:
		var anim := _get_ranged_animation()
		attack_interval = maxf(stats.ranged_interval, _get_animation_length(anim) if _has_animation(anim) else 0.0)
		_ranged_range = stats.ranged_range + randf_range(-stats.ranged_range_spread, stats.ranged_range_spread)
		muzzle.position = stats.muzzle_offset * stats.scale
	_muzzle_x = absf(muzzle.position.x)
	_update_flip()


func _get_ranged_animation() -> StringName:
	return stats.ranged_animation if stats and not stats.ranged_animation.is_empty() else &"attack"


func _get_sight_range() -> float:
	return _ranged_range if _ranged_range > 0.0 else attack_range


func _update_flip() -> void:
	super._update_flip()
	if muzzle:
		muzzle.position.x = _muzzle_x * facing


func _choose_attack(target: Node2D) -> void:
	super._choose_attack(target)
	if stats and stats.ranged_range > 0.0:
		_attack_anim = _get_ranged_animation()
		_attack_hit_frame = stats.attack_hit_frame
		_heavy_attack = false
		pending_damage = roundi(attack_damage * get_damage_multiplier())


func _on_attack_hit(target: Node2D, damage: int) -> void:
	if stats == null or stats.projectile_scene == null:
		super._on_attack_hit(target, damage)
		return
	var projectile := stats.projectile_scene.instantiate() as EnemyProjectile
	projectile.damage = damage
	projectile.shooter = self
	projectile.structure_damage_mult = stats.structure_damage_mult
	# the projectile grows with its thrower (EnemyStats.scale)
	projectile.scale = Vector2.ONE * stats.scale
	game_world.add_child(projectile)
	projectile.global_position = muzzle.global_position
	projectile.launch(_get_target_point(target))


## Middle of the target's collision shape (the heart's origin may sit elsewhere)
func _get_target_point(target: Node2D) -> Vector2:
	for child in target.get_children():
		if child is CollisionShape2D:
			return Vector2(child.global_position.x, muzzle.global_position.y)
	return Vector2(target.global_position.x, muzzle.global_position.y)

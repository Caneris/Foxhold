extends Area2D
class_name EnemyProjectile
## Projectile of ranged enemies. Flies straight at its target point
## and damages the first heart or intact wall it touches. It passes itself as
## the attacker, so Thorn Heart (which needs an enemy) does not trigger.
## Not clickable. Frees itself on a hit or after `lifetime`.

@export var speed: float = 140.0
@export var lifetime: float = 3.0
## One-shot effect at the hit point (optional)
@export var impact_scene: PackedScene

var damage: int = 1
var structure_damage_mult: float = 1.0
## The enemy that fired it (may be freed while the projectile flies).
## Untyped on purpose: is_instance_valid must run before any typed access.
var shooter = null
var velocity: Vector2 = Vector2.ZERO
var _has_hit: bool = false


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	get_tree().create_timer(lifetime, false).timeout.connect(queue_free)


func launch(target_point: Vector2) -> void:
	var dir := (target_point - global_position).normalized()
	if dir.is_zero_approx():
		dir = Vector2.RIGHT
	velocity = dir * speed


func _physics_process(delta: float) -> void:
	position += velocity * delta


func _on_area_entered(area: Area2D) -> void:
	if _has_hit:
		return
	var is_wall := area.is_in_group("wall") or area.is_in_group("walls")
	if not (area.is_in_group("heart") or is_wall) or not area.has_method("take_damage"):
		return
	if is_wall and (area.get("is_destroyed") or area.get("placing")):
		return
	_has_hit = true
	var amount := roundi(damage * structure_damage_mult) if is_wall else damage
	area.take_damage(amount, self)
	_spawn_impact()
	queue_free()


func _spawn_impact() -> void:
	if impact_scene == null:
		return
	var impact := impact_scene.instantiate() as Node2D
	get_parent().add_child(impact)
	# the flame rises from the floor (the shooter's feet line)
	var floor_y: float = shooter.global_position.y if is_instance_valid(shooter) else global_position.y
	impact.global_position = Vector2(global_position.x, floor_y)

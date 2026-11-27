extends Area2D
class_name ThrowerProjectile
## Projectile thrown by ThrowerFoxling. Damages birds only and removes itself on
## hit, when it touches the floor or when its lifetime runs out.

@export var lifetime: float = 3.0

var velocity: Vector2 = Vector2.ZERO
var fall_gravity: float = 150.0
var damage: int = 2
var has_hit: bool = false


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	get_tree().create_timer(lifetime, false).timeout.connect(queue_free)


func _physics_process(delta: float) -> void:
	velocity.y += fall_gravity * delta
	position += velocity * delta
	rotation += 10.0 * delta


func _on_area_entered(area: Area2D) -> void:
	if has_hit:
		return
	# Enemy layer also contains the slimes' click areas: only birds count
	if area is BirdEnemy and not area.is_dead:
		has_hit = true
		area.take_damage(damage)
		queue_free()


func _on_body_entered(_body: Node2D) -> void:
	# Floor
	if has_hit:
		return
	has_hit = true
	queue_free()

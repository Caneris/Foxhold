extends Area2D

@export var fall_speed: float = 150.0
@export var damage: float = 2.0
@export var splat_scene: PackedScene
## Safety net: poop that hits nothing is removed after this many seconds
@export var lifetime: float = 5.0

var has_hit: bool = false

func _ready() -> void:
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	get_tree().create_timer(lifetime, false).timeout.connect(queue_free)

func _physics_process(delta: float) -> void:
	position.y += fall_speed * delta

func _on_area_entered(area: Area2D) -> void:
	if has_hit:
		return
	if area.is_in_group("heart"):
		has_hit = true
		area.take_damage(damage)
		_spawn_splat()
		queue_free()

func _on_body_entered(_body: Node2D) -> void:
	# Missed the heart and hit the floor: splat and clean up
	if has_hit:
		return
	has_hit = true
	_spawn_splat()
	queue_free()

func _spawn_splat() -> void:
	if splat_scene:
		var splat = splat_scene.instantiate()
		# Add to the same parent (GameWorld inside the SubViewport), not to the
		# main scene root, which lives outside the SubViewport
		get_parent().add_child(splat)
		splat.global_position = global_position
		splat.emitting = true
		splat.finished.connect(splat.queue_free)

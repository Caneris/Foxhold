extends BaseEnemy
class_name SlimeEnemy
## Ground enemy that walks toward Heart/Walls and attacks them.

@onready var sight: RayCast2D = $Sight

var pending_damage: int = 0
# Structure that receives the damage of the current attack animation
var attack_target: Node2D = null
# Last non-zero direction toward the heart (used when exactly on the heart's x)
var facing: float = 1.0

const MIN_ATTACK_RANGE: float = 2.0


func _on_enemy_ready() -> void:
	# Randomize attack range slightly (never zero or negative, the ray would
	# otherwise have no length or point away from the heart)
	attack_range = maxf(attack_range + randfn(0, 2), MIN_ATTACK_RANGE)
	
	# Setup sight raycast
	sight.collide_with_areas = true
	# Also detect the heart/wall when the ray starts inside it
	sight.hit_from_inside = true
	
	# Calculate attack interval from animation
	if animated_sprite.sprite_frames.has_animation("attack"):
		var frame_count = animated_sprite.sprite_frames.get_frame_count("attack")
		var fps = animated_sprite.sprite_frames.get_animation_speed("attack")
		attack_interval = frame_count / fps
	
	# Connect animation signals
	animated_sprite.animation_finished.connect(_on_animation_finished)
	animated_sprite.frame_changed.connect(_on_animation_frame_changed)


func _process_movement(delta: float) -> void:
	if not is_instance_valid(heart_node):
		return
	
	var to_heart := heart_node.global_position - global_position
	if not is_zero_approx(to_heart.x):
		facing = signf(to_heart.x)
	var dir := Vector2(facing, 0)
	
	var col := _find_blocking_structure(dir)
	
	if col:
		velocity.x = 0.0
		_try_attack(delta, col)
	else:
		velocity.x = dir.x * get_effective_speed()
	
	move_and_slide()


## Returns the heart or an intact wall in front of (or overlapping) the slime.
## Destroyed walls are skipped so the heart behind them is still detected.
func _find_blocking_structure(dir: Vector2) -> Node2D:
	# Already touching the heart (e.g. pushed into it): attack it directly
	if click_area.overlaps_area(heart_node):
		return heart_node
	
	sight.target_position = dir * attack_range
	sight.clear_exceptions()
	var result: Node2D = null
	for i in 4:
		sight.force_raycast_update()
		var col := sight.get_collider()
		if col == null:
			break
		if col.is_in_group("heart"):
			result = col
			break
		if col.is_in_group("wall") or col.is_in_group("walls"):
			if col.is_destroyed:
				sight.add_exception(col)
				continue
			result = col
			break
		break
	sight.clear_exceptions()
	return result


func _try_attack(delta: float, target: Node2D) -> void:
	if attack_cooldown <= 0.0:
		attack_cooldown = attack_interval
		animated_sprite.play("attack")
		pending_damage = attack_damage
		attack_target = target
	else:
		attack_cooldown -= delta


func _on_animation_frame_changed() -> void:
	if animated_sprite.animation == "attack" and animated_sprite.frame == 7 and pending_damage > 0:
		if is_instance_valid(attack_target) and attack_target.has_method("take_damage"):
			attack_target.take_damage(pending_damage, self)
		pending_damage = 0
		attack_target = null


func _on_animation_finished() -> void:
	if animated_sprite.animation == "attack":
		animated_sprite.play("default")
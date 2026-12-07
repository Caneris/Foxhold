extends BaseEnemy
class_name GroundEnemy
## Walks toward the heart, stops at the heart or an intact wall and attacks it.
## Damage lands on the hit frame of the attack animation (EnemyStats
## attack_hit_frame for "attack", attack2_hit_frame for "attack2").
## Also hosts the abilities any enemy type can have through its EnemyStats:
## heavy attack, gold theft at the heart, rage and war cry.
## Animations: walk, idle, attack, attack2, block, rage, warcry, death.
## Hits never interrupt the walk: they only flash the sprite (no hurt animation).
## A missing animation falls back to walk.

const MIN_ATTACK_RANGE: float = 2.0
## Highest point of the sight ray above the feet
const MAX_SIGHT_HEIGHT: float = 10.0
## Animations that deal damage on their hit frame
const ATTACK_ANIMATIONS: Array[StringName] = [&"attack", &"attack2", &"throw"]
## Animations during which the enemy stands still and nothing interrupts them
const BUSY_ANIMATIONS: Array[StringName] = [&"rage", &"warcry"]
## Reaction to a blocked click: the enemy blocks on the spot (walking on in
## the block pose would slide it over the floor), faster than in the sheet
const REACTION_ANIMATIONS: Array[StringName] = [&"block"]
const REACTION_SPEED: float = 2.0
## One-shot animations that a base animation (walk, idle) never cuts off
const ONE_SHOT_ANIMATIONS: Array[StringName] = [&"attack", &"attack2", &"throw", &"block", &"rage", &"warcry"]
## A heavy attack without its own "attack2" plays "attack" this much slower
const HEAVY_FALLBACK_SPEED: float = 0.7
## Flash at the start of a heavy attack
const HEAVY_FLASH := Color(1.0, 0.45, 0.45, 1.0)
## Tint of an enraged enemy (while no status tint is active)
const RAGE_TINT := Color(1.0, 0.7, 0.7, 1.0)
## Colour of the "-3" when a thief steals gold
const STOLEN_GOLD_COLOR := Color("ffcd75")

@onready var sight: RayCast2D = $Sight

var pending_damage: int = 0
# Structure that receives the damage of the current attack animation
var attack_target: Node2D = null
# Last non-zero direction toward the heart (used when exactly on the heart's x)
var facing: float = 1.0
## Name of the movement animation
var move_animation: StringName = &"walk"

# Animation and hit frame of the current attack
var _attack_anim: StringName = &"attack"
var _attack_hit_frame: int = 3
# Attacks started so far (for heavy_attack_every)
var _attack_count: int = 0
# The current attack is a heavy one (heavy_attack_every)
var _heavy_attack: bool = false
var _enraged: bool = false
var _rage_pending: bool = false
var _warcry_timer: float = 0.0


func _on_enemy_ready() -> void:
	# Randomize attack range slightly (never zero or negative, the ray would
	# otherwise have no length or point away from the heart)
	attack_range = maxf(attack_range + randfn(0, 2), MIN_ATTACK_RANGE)

	# Setup sight raycast at the lower body (the heart and walls stand on the floor)
	sight.collide_with_areas = true
	# Also detect the heart/wall when the ray starts inside it
	sight.hit_from_inside = true
	sight.position = Vector2(0.0, -minf(body_shape.shape.get_rect().size.y / 2.0, MAX_SIGHT_HEIGHT))

	attack_interval = _get_attack_interval()
	if stats and stats.warcry_interval > 0.0:
		_warcry_timer = stats.warcry_first_delay

	# Connect animation signals
	animated_sprite.animation_finished.connect(_on_animation_finished)
	animated_sprite.frame_changed.connect(_on_animation_frame_changed)

	# Face the heart from the start (pack sprites look to the right)
	if is_instance_valid(heart_node):
		var dx := heart_node.global_position.x - global_position.x
		if not is_zero_approx(dx):
			facing = signf(dx)
	_update_flip()
	_play(move_animation)


## Seconds from one attack start to the next: animation plus a short idle
func _get_attack_interval() -> float:
	var interval := 1.0
	if _has_animation(&"attack"):
		interval = _get_animation_length(&"attack")
	return interval + (stats.attack_pause if stats else 0.5)


func _get_animation_length(anim: StringName) -> float:
	var frames := animated_sprite.sprite_frames
	var fps := frames.get_animation_speed(anim)
	if fps <= 0.0:
		return 0.0
	var total := 0.0
	for i in frames.get_frame_count(anim):
		total += frames.get_frame_duration(anim, i)
	return total / fps


func _process_movement(delta: float) -> void:
	if not is_instance_valid(heart_node):
		return

	var to_heart := heart_node.global_position - global_position
	if not is_zero_approx(to_heart.x):
		facing = signf(to_heart.x)
	_update_flip()

	if _warcry_timer > 0.0:
		_warcry_timer -= delta
	# rage and war cry wait for a running attack (its hit frame must not be skipped)
	if not _is_attacking() and not _is_busy():
		if _rage_pending:
			_rage_pending = false
			_start_busy_animation(&"rage")
		elif stats and stats.warcry_interval > 0.0 and _warcry_timer <= 0.0:
			_warcry_timer = stats.warcry_interval
			_start_busy_animation(&"warcry")
	if _is_busy():
		velocity.x = 0.0
		attack_cooldown = maxf(attack_cooldown - delta, 0.0)
		move_and_slide()
		return

	var dir := Vector2(facing, 0)
	var col := _find_blocking_structure(dir)

	if col:
		velocity.x = 0.0
		_try_attack(delta, col)
	else:
		# the attack swing and a flinch are finished before walking on
		velocity.x = 0.0 if _is_attacking() or _is_reacting() else dir.x * get_effective_speed()
		attack_cooldown = maxf(attack_cooldown - delta, 0.0)
		if not _is_attacking():
			_play_base(move_animation)

	move_and_slide()


func _update_flip() -> void:
	animated_sprite.flip_h = facing < 0.0


## Range of the sight ray (ranged enemies look further)
func _get_sight_range() -> float:
	return attack_range


## Returns the heart or an intact wall in front of (or overlapping) the enemy.
## Destroyed walls are skipped so the heart behind them is still detected.
func _find_blocking_structure(dir: Vector2) -> Node2D:
	# Already touching the heart (e.g. pushed into it): attack it directly
	if click_area.overlaps_area(heart_node):
		return heart_node

	sight.target_position = dir * _get_sight_range()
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
			# destroyed (also while being rebuilt), or finished while this
			# enemy stood inside it (walks on, see wall.lets_pass)
			if col.is_destroyed or (col.has_method("lets_pass") and col.lets_pass(self)):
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
		attack_target = target
		_attack_count += 1
		_choose_attack(target)
		_start_attack()
	else:
		attack_cooldown -= delta
		if not _is_attacking():
			_play_base(&"idle")


## Sets the animation, hit frame and damage of the next attack on target
func _choose_attack(target: Node2D) -> void:
	_attack_anim = &"attack"
	_attack_hit_frame = stats.attack_hit_frame if stats else 3
	var damage := float(attack_damage)
	_heavy_attack = stats != null and stats.heavy_attack_every > 0 and _attack_count % stats.heavy_attack_every == 0
	if stats:
		if _heavy_attack:
			damage *= 2.0
			_attack_anim = &"attack2"
		elif target.is_in_group("heart") and not stats.heart_attack_animation.is_empty():
			_attack_anim = stats.heart_attack_animation
		if _attack_anim == &"attack2":
			_attack_hit_frame = stats.attack2_hit_frame
	pending_damage = roundi(damage * get_damage_multiplier())


func _start_attack() -> void:
	if not _has_animation(_attack_anim) and _attack_anim != &"attack" and _has_animation(&"attack"):
		# e.g. a heavy attack without "attack2": a slower "attack" on its hit frame
		_attack_anim = &"attack"
		_attack_hit_frame = stats.attack_hit_frame if stats else 3
		animated_sprite.play(_attack_anim, HEAVY_FALLBACK_SPEED if _heavy_attack else 1.0)
	elif _has_animation(_attack_anim):
		animated_sprite.play(_attack_anim)
	else:
		# no attack animation: deal the damage at once
		_deal_pending_damage()
		return
	if _heavy_attack:
		_flash(HEAVY_FLASH)


func _is_attacking() -> bool:
	return animated_sprite.animation in ATTACK_ANIMATIONS and animated_sprite.is_playing()


## A click reaction (block) is playing: stand still
func _is_reacting() -> bool:
	return animated_sprite.animation in REACTION_ANIMATIONS and animated_sprite.is_playing()


## Rage or war cry is playing: stand still
func _is_busy() -> bool:
	return animated_sprite.animation in BUSY_ANIMATIONS and animated_sprite.is_playing()


func _on_animation_frame_changed() -> void:
	if is_dead:
		return
	if animated_sprite.animation == _attack_anim and animated_sprite.frame == _get_hit_frame() and pending_damage > 0:
		_deal_pending_damage()


## Hit frame clamped to the animation (a too large value would never hit)
func _get_hit_frame() -> int:
	var count := animated_sprite.sprite_frames.get_frame_count(_attack_anim)
	return clampi(_attack_hit_frame, 0, maxi(count - 1, 0))


func _deal_pending_damage() -> void:
	if is_instance_valid(attack_target) and not _is_destroyed_structure(attack_target):
		_on_attack_hit(attack_target, pending_damage)
	pending_damage = 0
	attack_target = null


## Melee hit. Override for other attacks (ranged enemies throw a projectile).
func _on_attack_hit(target: Node2D, damage: int) -> void:
	if target.has_method("take_damage"):
		target.take_damage(get_structure_damage(target, damage), self)
	if target.is_in_group("heart"):
		_steal_gold()


## Thief: takes gold from the player (never below 0) and drops it on death
func _steal_gold() -> void:
	if stats == null or stats.steal_gold_per_hit <= 0 or not main_scene.has_method("steal_coins"):
		return
	var stolen: int = main_scene.steal_coins(stats.steal_gold_per_hit)
	if stolen <= 0:
		return
	stolen_coins += stolen
	DamageNumber.spawn(game_world, get_hit_point(), -stolen, STOLEN_GOLD_COLOR)


## Damage against target: walls get structure_damage_mult
func get_structure_damage(target: Node, damage: int) -> int:
	if stats and (target.is_in_group("wall") or target.is_in_group("walls")):
		return roundi(damage * stats.structure_damage_mult)
	return damage


func _is_destroyed_structure(target: Node) -> bool:
	return target.get("is_destroyed") == true and not target.is_in_group("heart")


func _on_animation_finished() -> void:
	if is_dead:
		return
	var anim := animated_sprite.animation
	if anim in ATTACK_ANIMATIONS:
		# the hit frame may have been skipped (e.g. very short animation)
		if pending_damage > 0:
			_deal_pending_damage()
		_play(&"idle" if velocity.x == 0.0 else move_animation)
	elif anim == &"warcry":
		_war_cry()
		_play(&"idle")
	elif anim == &"rage":
		_play(&"idle")
	elif anim in REACTION_ANIMATIONS:
		_play(move_animation)


func _on_damaged(_amount: float, _source: StringName) -> void:
	_check_rage() # the hit flash itself comes from BaseEnemy.take_damage (Juice.flash)


func _on_blocked() -> void:
	_play_reaction(&"block")


## Rage: the first time the health drops below rage_threshold, faster for the
## rest of its life (the rage animation follows once a running attack is done)
func _check_rage() -> void:
	if _enraged or stats == null or stats.rage_threshold <= 0.0:
		return
	if get_health() >= get_max_health() * stats.rage_threshold:
		return
	_enraged = true
	_rage_pending = true
	speed *= stats.rage_speed_mult
	attack_interval *= stats.rage_attack_interval_mult
	_update_tint()


func _get_own_tint() -> Color:
	return RAGE_TINT if _enraged else Color.WHITE


## Plays rage / war cry (standing still); without the animation the war cry
## takes effect at once
func _start_busy_animation(anim: StringName) -> void:
	if _has_animation(anim):
		animated_sprite.play(anim)
	elif anim == &"warcry":
		_war_cry()


## War cry: buffs every living enemy in warcry_radius (itself too). A new war
## cry refreshes the buff, it never stacks.
func _war_cry() -> void:
	if stats == null:
		return
	Sfx.play(&"bo03")
	var radius_sq: float = stats.warcry_radius * stats.warcry_radius
	for node in get_tree().get_nodes_in_group("enemy"):
		var other := node as BaseEnemy
		if other == null or other.is_dead or other.status == null:
			continue
		if global_position.distance_squared_to(other.global_position) > radius_sq:
			continue
		other.status.apply(&"warcry", stats.warcry_duration, stats.warcry_damage_mult,
				&"warcry", 0.0, stats.warcry_speed_mult)


## Short flash on self_modulate (skipped while the war cry glow uses it)
func _flash(color: Color) -> void:
	if _warcry_tween:
		return
	var tween := create_tween()
	tween.tween_property(animated_sprite, "self_modulate", color, 0.08)
	tween.tween_property(animated_sprite, "self_modulate", Color.WHITE, 0.2)


## Short one-shot animation (block) that never cuts off an attack (its
## hit frame would be skipped), rage or war cry, and does not restart while it
## already plays. Returns true if it plays now.
func _play_reaction(anim: StringName) -> bool:
	if is_dead or _is_attacking() or _is_busy() or not _has_animation(anim):
		return false
	if animated_sprite.animation == anim and animated_sprite.is_playing():
		return true
	animated_sprite.play(anim, REACTION_SPEED)
	return true


## Plays a looping base animation (walk, idle) unless a one-shot animation
## (attack, block, ...) is still running.
func _play_base(anim: StringName) -> void:
	var current := animated_sprite.animation
	if animated_sprite.is_playing() and current in ONE_SHOT_ANIMATIONS:
		return
	_play(anim)


## Plays anim, falling back to the movement animation and then walk
func _play(anim: StringName) -> void:
	var chosen := anim
	if not _has_animation(chosen):
		chosen = move_animation if _has_animation(move_animation) else &"walk"
	if not _has_animation(chosen):
		return
	if animated_sprite.animation != chosen or not animated_sprite.is_playing():
		animated_sprite.play(chosen)


func _has_animation(anim: StringName) -> bool:
	return animated_sprite.sprite_frames != null and animated_sprite.sprite_frames.has_animation(anim)

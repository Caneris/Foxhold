extends Node
## Game feel ("juice") autoload "Juice": damage number styling, squash & stretch,
## hit flash, screenshake and hitstop. All tuning values live here, callers only
## pass what differs per call site.
##
## Rule for every effect: kill the running tween of the same effect on the same
## node, reset the value to its base, then start again. Otherwise fast repeated
## calls fight each other and leave nodes stretched or tinted.
##
## Pixel-perfect: the world renders at 640x360 with snapped transforms, so all
## offsets and drifts are rounded to whole pixels, and scale effects always end
## exactly on the node's base scale and position.
##
## Autoload is the scene scenes/juice.tscn (not this script), so switches and
## tuning values can be set in its inspector before playing. Values changed
## there override the defaults below.
##
## Must be registered after GameEvents (connects to its signals in _ready).

#region Switches
@export_group("Switches")
## Master switch: false turns every effect off.
@export var enabled: bool = true
@export var damage_numbers_enabled: bool = true
@export var squash_enabled: bool = true
## Squash enemies on foxling/projectile hits too (off: too busy with many foxlings).
@export var squash_on_foxling_hits: bool = false
@export var flash_enabled: bool = true
@export var shake_enabled: bool = true
@export var hitstop_enabled: bool = true
## Collected coins: pop, rising pitch, heart pulse, "+n" at the heart
@export var coin_juice_enabled: bool = true
#endregion

#region Damage numbers (step 2)
@export_group("Damage numbers")
const NUMBER_FONT: Font = preload("res://fonts/Minecraft.ttf")
## Minecraft.ttf is only sharp at 8 or 16.
const NUMBER_FONT_SIZE: int = 8
const NUMBER_FONT_SIZE_CRIT: int = 16
const NUMBER_OUTLINE_SIZE: int = 2
const NUMBER_OUTLINE_COLOR := Color.BLACK

# Sweetie 16 palette
const COLOR_YELLOW := Color("#ffcd75")
const COLOR_ORANGE := Color("#ef7d57")
const COLOR_RED := Color("#b13e53")
const COLOR_WHITE := Color("#f4f4f4")
const COLOR_LIGHT_BLUE := Color("#73eff7")

## Total lifetime of a number in seconds.
@export var number_lifetime: float = 0.6
## Pixels the number rises over its lifetime.
@export var number_rise: float = 12.0
## Random sideways drift range in pixels (sign is random too).
@export var number_drift_min: float = 3.0
@export var number_drift_max: float = 6.0
## Pop: start scale shrinks to 1.0 in number_pop_duration (TRANS_BACK, EASE_OUT).
@export var number_pop_duration: float = 0.12
@export var number_pop_normal: float = 1.6
@export var number_pop_strong: float = 1.8
@export var number_pop_kill: float = 2.0
## Effect card numbers (DamageNumber.spawn) and "BLOCK".
@export var number_pop_effect: float = 1.4
## Critical clicks: font NUMBER_FONT_SIZE_CRIT, colour by the usual rules.
@export var number_pop_crit: float = 1.8
## A click hit counts as strong at this fraction of the enemy's max health.
@export var strong_hit_fraction: float = 0.3
#endregion

#region Squash & stretch (step 3)
@export_group("Squash & stretch")
@export var squash_enemy_amount := Vector2(1.2, 0.8)
@export var squash_enemy_duration: float = 0.15
@export var squash_building_amount := Vector2(1.3, 0.7)
@export var squash_building_duration: float = 0.25
## Foxling spawn "pop out": starts at spawn_start, overshoots to spawn_overshoot, ends at (1, 1).
@export var squash_spawn_start := Vector2(0.6, 1.4)
@export var squash_spawn_overshoot := Vector2(1.2, 0.85)
@export var squash_spawn_duration: float = 0.25
## Share of the duration spent going into the squash; the rest springs back.
@export var squash_in_ratio: float = 0.35
#endregion

#region Hit flash (step 4)
@export_group("Hit flash")
@export var flash_duration: float = 0.1
## A new flash while the old one is still above this value is shorter and weaker,
## so enemies under many foxlings flicker instead of staying white.
@export var flash_busy_threshold: float = 0.5
@export var flash_busy_strength: float = 0.7
@export var flash_busy_duration: float = 0.05
#endregion

#region Screenshake (step 5)
@export_group("Screenshake")
@export var shake_kill_click: float = 0.25
@export var shake_kill_elite: float = 0.3
@export var shake_kill_boss: float = 0.6
## Every critical click (adds to a kill shake)
@export var shake_crit: float = 0.15
## Heart hit trauma = clamp(amount / max_health * factor, min, max)
@export var shake_heart_factor: float = 5.0
@export var shake_heart_min: float = 0.1
@export var shake_heart_max: float = 0.6
## No new heart shake within this many (real) seconds after the last one.
@export var shake_heart_cooldown: float = 0.4
#endregion

#region Hitstop (step 6)
@export_group("Hitstop")
## Engine.time_scale while frozen.
@export var hitstop_time_scale: float = 0.05
## Elite kills: 0 = no hitstop (the shake hides a short freeze, the boss keeps it special)
@export var hitstop_elite: float = 0.0
@export var hitstop_boss: float = 0.2
## Critical click that kills; 0 = none (like elites, a short freeze gets lost in the shake)
@export var hitstop_crit_kill: float = 0.0
## Real seconds after a hitstop ends in which a new one is reduced.
@export var hitstop_cooldown: float = 0.3
## Hitstop length during the cooldown; 0 = none.
@export var hitstop_during_cooldown: float = 0.0

@export_group("Coins")
## Scale of a coin's pop when it is collected (back to 1 in coin_pop_duration)
@export var coin_pop_scale: float = 1.4
@export var coin_pop_duration: float = 0.1
## Pickup sound (empty = silent, the pitch mechanic still runs)
@export var coin_sound: AudioStream
## Coins within this many seconds of the previous one raise the pitch
@export var coin_combo_window: float = 0.4
@export var coin_pitch_step: float = 0.06
@export var coin_pitch_max: float = 1.6
## Players of the pickup sound (fast coins do not cut each other off)
@export var coin_sound_voices: int = 4
## Heart squash when a coin flies in
@export var coin_heart_pulse_amount := Vector2(1.1, 0.9)
@export var coin_heart_pulse_duration: float = 0.12
## Small "+value" at the heart for every coin collected by hand
@export var coin_heart_number_enabled: bool = true
## The "+n" labels at the heart come one after another, at most one every
## coin_label_interval s (coins arriving meanwhile are summed up in the next
## one), and rise coin_label_rise px in coin_label_lifetime s, so they never
## pile up unreadably
## (steady rise: two labels are rise / lifetime * interval px apart, keep that
## above the font height of 8 px)
@export var coin_label_interval: float = 0.25
@export var coin_label_rise: float = 40.0
@export var coin_label_lifetime: float = 0.9
## Little hop up before the flight (anticipation), px and seconds. Keep the
## time >= coin_pop_duration: the stretch starts after the pop.
@export var coin_hop_height: float = 6.0
@export var coin_hop_duration: float = 0.12
## Vertical stretch while flying: +coin_stretch_max at coin_stretch_full_speed
## px/s vertical speed (narrower by half as much). Only vertical, so the pixel
## art never rotates; the drop into the heart is vertical anyway.
@export var coin_stretch_max: float = 0.3
@export var coin_stretch_full_speed: float = 700.0
## Sparkle trail: one pixel every coin_sparkle_spacing px of flight, fades in
## coin_sparkle_lifetime s and sinks coin_sparkle_sink px; some are white
@export var coin_sparkle_spacing: float = 8.0
@export var coin_sparkle_lifetime: float = 0.3
@export var coin_sparkle_sink: float = 3.0
@export_range(0.0, 1.0) var coin_sparkle_white_chance: float = 0.25
@export_group("")
#endregion


# Time.get_ticks_msec() before which heart hits don't shake (cooldown)
var _next_heart_shake_msec: int = 0
var _hitstop_active: bool = false
# Time.get_ticks_msec() until which a new hitstop counts as "during cooldown"
var _hitstop_cooldown_until_msec: int = 0
var _coin_players: Array[AudioStreamPlayer] = []
var _coin_next_player: int = 0
var _coin_pitch: float = 1.0
var _coin_last_msec: int = -100000


func _ready() -> void:
	# Hitstop must be able to restore the time scale, and the shake to keep
	# running, regardless of pause state.
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameEvents.enemy_hit.connect(_on_enemy_hit)
	GameEvents.enemy_killed.connect(_on_enemy_killed)
	GameEvents.heart_damaged.connect(_on_heart_damaged)
	for i in maxi(coin_sound_voices, 1):
		var player := AudioStreamPlayer.new()
		player.name = "CoinVoice%d" % i
		add_child(player)
		_coin_players.append(player)


## Styles a number label (font, outline, colour) and plays its animation: pop
## from pop_start down to 1, rise, random sideways drift, fade out in the second
## half of the lifetime, then frees it. Call once the label is in the tree, with
## its position set to the point the number is centred on (parent-local).
## With damage_numbers_enabled off it only rises and fades (no pop, no drift).
## rise / lifetime < 0: number_rise / number_lifetime. steady: rise at a
## constant speed (labels shown one after another keep their distance;
## the default eases out, so a later label would catch up with an earlier one).
func pop_number(label: Label, color: Color, pop_start: float, font_size: int = NUMBER_FONT_SIZE,
		rise: float = -1.0, lifetime: float = -1.0, steady: bool = false) -> void:
	if rise < 0.0:
		rise = number_rise
	if lifetime < 0.0:
		lifetime = number_lifetime
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	label.add_theme_font_override("font", NUMBER_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", NUMBER_OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", NUMBER_OUTLINE_SIZE)
	label.reset_size()
	label.position = (label.position - label.size / 2.0).round()
	label.pivot_offset_ratio = Vector2(0.5, 0.5)

	var juicy := _is_on(damage_numbers_enabled)
	var start := label.position
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", start.y - roundf(rise), lifetime) \
			.set_trans(Tween.TRANS_LINEAR if steady else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if juicy:
		label.scale = Vector2.ONE * pop_start
		tween.tween_property(label, "scale", Vector2.ONE, number_pop_duration) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var drift := randf_range(number_drift_min, number_drift_max) * (1.0 if randf() < 0.5 else -1.0)
		tween.tween_property(label, "position:x", start.x + roundf(drift), lifetime) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var fade_time := lifetime / 2.0
	tween.tween_property(label, "modulate:a", 0.0, fade_time).set_delay(lifetime - fade_time) \
			.set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


## Squash & stretch: scales target to base_scale * amount, then springs back.
## bottom_offset: distance from the node origin down to its bottom edge (unscaled,
## positive = down) for nodes not pivoted at the feet, keeps the bottom on the ground.
## Scales are relative to the node's base scale, which is stored on the first
## call (meta), so fast repeated calls never let the node drift.
func squash(target: Node2D, amount: Vector2 = Vector2(1.3, 0.7), duration: float = 0.2, bottom_offset: float = 0.0) -> void:
	var in_time := duration * squash_in_ratio
	_play_scale(target, Vector2.ONE, [amount, Vector2.ONE], [in_time, duration - in_time],
			[Tween.TRANS_QUAD, Tween.TRANS_BACK], bottom_offset)


## "Pop out" of a spawning node: starts thin and tall (squash_spawn_start),
## overshoots wide (squash_spawn_overshoot), settles on its base scale.
func pop_in(target: Node2D, bottom_offset: float = 0.0) -> void:
	var half := squash_spawn_duration / 2.0
	_play_scale(target, squash_spawn_start, [squash_spawn_overshoot, Vector2.ONE], [half, half],
			[Tween.TRANS_QUAD, Tween.TRANS_BACK], bottom_offset)


## Collected coin: scale pop of its sprite and the pickup sound, whose pitch
## rises with every coin inside coin_combo_window (back to 1 after a pause)
func coin_pickup(sprite: Node2D) -> void:
	if not _is_on(coin_juice_enabled):
		return
	if is_instance_valid(sprite) and _is_on(squash_enabled):
		var half := coin_pop_duration / 2.0
		_play_scale(sprite, Vector2.ONE, [Vector2.ONE * coin_pop_scale, Vector2.ONE], [half, half],
				[Tween.TRANS_QUAD, Tween.TRANS_QUAD], 0.0)
	var now := Time.get_ticks_msec()
	if now - _coin_last_msec <= int(coin_combo_window * 1000.0):
		_coin_pitch = minf(_coin_pitch + coin_pitch_step, coin_pitch_max)
	else:
		_coin_pitch = 1.0
	_coin_last_msec = now
	if coin_sound == null or _coin_players.is_empty():
		return
	var player := _coin_players[_coin_next_player]
	_coin_next_player = (_coin_next_player + 1) % _coin_players.size()
	player.stream = coin_sound
	player.pitch_scale = _coin_pitch
	player.play()


## Seconds of the hop before a coin's flight (0 with the coin juice off)
func get_coin_hop_time() -> float:
	return coin_hop_duration if _is_on(coin_juice_enabled) and coin_hop_height > 0.0 else 0.0


## One sparkle of a flying coin's trail: a 1 px (sometimes 2 px) square in
## yellow or white at pos (global, whole pixels, ±2 px), sinking and fading
func coin_sparkle(parent: Node, pos: Vector2) -> void:
	if not _is_on(coin_juice_enabled) or parent == null or not is_instance_valid(parent):
		return
	var dot := ColorRect.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var white := randf() < coin_sparkle_white_chance
	dot.color = COLOR_WHITE if white else COLOR_YELLOW
	var px := 2.0 if randf() < 0.3 else 1.0
	dot.size = Vector2(px, px)
	dot.z_index = 4 # below the coin (5)
	parent.add_child(dot)
	var at := (pos + Vector2(randi_range(-2, 2), randi_range(-2, 2))).round()
	dot.global_position = at
	var tween := dot.create_tween().set_parallel()
	tween.tween_method(func(y: float) -> void: dot.global_position.y = roundf(y),
			at.y, at.y + coin_sparkle_sink, coin_sparkle_lifetime)
	tween.tween_property(dot, "modulate:a", 0.0, coin_sparkle_lifetime).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(dot.queue_free)


## Current pitch of the coin pickup sound (1 = no combo)
func get_coin_pitch() -> float:
	return _coin_pitch


## Small squash of the heart sprite when a coin flies in (never stacks: the
## running one is restarted)
func coin_heart_pulse(heart_sprite: Node2D) -> void:
	if not _is_on(coin_juice_enabled):
		return
	squash(heart_sprite, coin_heart_pulse_amount, coin_heart_pulse_duration)


## Squash used for buildings (placed, upgraded): squash_building_amount and
## _duration, bottom kept on the ground.
func squash_building(sprite: AnimatedSprite2D) -> void:
	squash(sprite, squash_building_amount, squash_building_duration, sprite_bottom_offset(sprite))


## Distance from an AnimatedSprite2D's origin down to the bottom of its current
## frame (unscaled), for the bottom_offset of squash/pop_in.
func sprite_bottom_offset(sprite: AnimatedSprite2D) -> float:
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(sprite.animation):
		return 0.0
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return 0.0
	var h := float(tex.get_height())
	return sprite.offset.y + (h / 2.0 if sprite.centered else h)


## Stops a running squash, puts the node back on its stored base and forgets
## it. Call before changing a node's scale or position for good (e.g. the
## house sprite moving when it becomes a tree house).
func forget_base(target: Node2D) -> void:
	if not target.has_meta(&"juice_base_scale"):
		return
	var tween: Tween = target.get_meta(&"juice_squash_tween") if target.has_meta(&"juice_squash_tween") else null
	if tween:
		tween.kill()
	target.scale = target.get_meta(&"juice_base_scale")
	target.position = target.get_meta(&"juice_base_pos")
	target.remove_meta(&"juice_base_scale")
	target.remove_meta(&"juice_base_pos")
	target.remove_meta(&"juice_squash_tween")


## Kills the node's running scale tween, resets it to its base, then tweens the
## scale (relative to base) from start through keys. Ends exactly on the base.
## keys: Vector2 factors, times: seconds per key, transitions: Tween.TransitionType per key.
func _play_scale(target: Node2D, start: Vector2, keys: Array, times: Array,
		transitions: Array, bottom_offset: float) -> void:
	if not _is_on(squash_enabled) or not is_instance_valid(target):
		return
	if not target.has_meta(&"juice_base_scale"):
		target.set_meta(&"juice_base_scale", target.scale)
		target.set_meta(&"juice_base_pos", target.position)
	var base_scale: Vector2 = target.get_meta(&"juice_base_scale")
	var base_pos: Vector2 = target.get_meta(&"juice_base_pos")
	var old: Tween = target.get_meta(&"juice_squash_tween") if target.has_meta(&"juice_squash_tween") else null
	if old:
		old.kill()

	var apply := func(factor: Vector2) -> void:
		target.scale = base_scale * factor
		if bottom_offset != 0.0:
			# keep the bottom edge where it was: shift by what the scale took away
			target.position.y = base_pos.y + roundf(bottom_offset * (base_scale.y - target.scale.y))
	apply.call(start)

	var tween := target.create_tween()
	var from: Vector2 = start
	for i in keys.size():
		tween.tween_method(apply, from, keys[i], times[i]) \
				.set_trans(transitions[i]).set_ease(Tween.EASE_OUT)
		from = keys[i]
	tween.tween_callback(func() -> void:
		target.scale = base_scale
		target.position = base_pos)
	target.set_meta(&"juice_squash_tween", tween)


## White hit flash through the "flash" uniform of shaders/outline.gdshader.
## target needs its own ShaderMaterial with that shader (never shared, or every
## node using it flashes). duration < 0 = flash_duration. A flash arriving while
## the previous one is still above flash_busy_threshold is shorter and weaker.
func flash(target: CanvasItem, strength: float = 1.0, duration: float = -1.0) -> void:
	if not _is_on(flash_enabled) or not is_instance_valid(target):
		return
	var mat := target.material as ShaderMaterial
	if mat == null:
		return
	if duration < 0.0:
		duration = flash_duration
	if target.has_meta(&"juice_flash_tween"):
		(target.get_meta(&"juice_flash_tween") as Tween).kill()
	var current: Variant = mat.get_shader_parameter(&"flash")
	if current != null and float(current) > flash_busy_threshold:
		strength = minf(strength, flash_busy_strength)
		duration = flash_busy_duration
	mat.set_shader_parameter(&"flash", strength) # visible this frame, not the next
	var tween := target.create_tween()
	tween.tween_method(func(value: float) -> void: mat.set_shader_parameter(&"flash", value),
			strength, 0.0, duration)
	target.set_meta(&"juice_flash_tween", tween)


## Adds trauma (0..1) to the camera shake (camera.gd, group "camera").
## Offset size and decay are set on the camera (camera.gd, group "Shake").
func shake(trauma: float) -> void:
	if not _is_on(shake_enabled) or trauma <= 0.0:
		return
	get_tree().call_group("camera", "shake", trauma)


## Freezes the game briefly (Engine.time_scale), then restores GameManager.debug_time_scale.
## Never nested; within hitstop_cooldown after the last one it is shortened to
## hitstop_during_cooldown (0 = skipped). Skipped while paused or a menu is open.
## The timer runs on real time and also while paused, so the time scale is
## always restored (pause, game over or scene change during a hitstop).
func hitstop(duration: float = 0.05) -> void:
	if not _is_on(hitstop_enabled) or _hitstop_active or duration <= 0.0 or _is_menu_open():
		return
	if Time.get_ticks_msec() < _hitstop_cooldown_until_msec:
		duration = hitstop_during_cooldown
		if duration <= 0.0:
			return
	_hitstop_active = true
	Engine.time_scale = hitstop_time_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = GameManager.debug_time_scale # 1.0 outside debug mode
	_hitstop_active = false
	_hitstop_cooldown_until_msec = Time.get_ticks_msec() + int(hitstop_cooldown * 1000.0)


func _is_menu_open() -> bool:
	if get_tree().paused or GameManager.state != GameManager.GameState.PLAYING:
		return true
	for node in get_tree().get_nodes_in_group("menu"):
		if node is CanvasItem and (node as CanvasItem).is_visible_in_tree():
			return true
	return false


func _is_on(effect_switch: bool) -> bool:
	return enabled and effect_switch


## Critical clicks (BaseEnemy.last_hit_was_crit is only set while the hit is applied)
func _on_enemy_hit(enemy: Node, _amount: float, source: StringName) -> void:
	if source != &"click" or not enemy.get("last_hit_was_crit"):
		return
	shake(shake_crit)
	if enemy.has_method("get_health") and enemy.get_health() <= 0.0:
		hitstop(hitstop_crit_kill)


## Boss and elite kills shake from any source, normal enemies only when the
## player's click killed them (foxling kills of normal enemies never shake).
func _on_enemy_killed(enemy: Node, source: StringName) -> void:
	var stats: EnemyStats = enemy.get("stats") if is_instance_valid(enemy) else null
	if stats and stats.is_boss():
		shake(shake_kill_boss)
		hitstop(hitstop_boss)
	elif stats and stats.is_elite():
		shake(shake_kill_elite)
		hitstop(hitstop_elite)
	elif source == &"click":
		shake(shake_kill_click)


## Heart hits shake by their share of the heart's max health, at most once per
## shake_heart_cooldown (real time), so many small hits don't shake nonstop.
func _on_heart_damaged(amount: float, _attacker: Node) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_heart_shake_msec:
		return
	var heart := get_tree().get_first_node_in_group("heart")
	var max_health: float = heart.get("max_health") if heart else 0.0
	if max_health <= 0.0 or amount <= 0.0:
		return
	_next_heart_shake_msec = now + int(shake_heart_cooldown * 1000.0)
	shake(clampf(amount / max_health * shake_heart_factor, shake_heart_min, shake_heart_max))

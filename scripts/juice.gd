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
## Particle bursts (burst()): false = none at all
@export var particles_enabled: bool = true
## Deaths: strong flash, knockback, death burst, coins out of the blow with a
## pop and dust on landing
@export var death_juice_enabled: bool = true
#endregion

#region Particles
@export_group("Particles")
## At most this many bursts alive at once; further ones are skipped (sweeps
## over many coins, many foxling kills).
@export var max_active_bursts: int = 40
## Click sparks: at most one burst per enemy every this many (real) seconds,
## so holding the button doesn't carpet the enemy (crits always spark)
@export var click_sparks_min_interval: float = 0.06
## Sparks fly away from the heart within ±spread degrees (ground enemies;
## flying ones spark all around)
@export var click_sparks_spread: float = 90.0
@export var click_sparks_crit_mult: float = 2.5
@export var click_sparks_block_mult: float = 0.6
## Dust of a spawning foxling (buildings: 1.0)
@export var dust_foxling_mult: float = 0.75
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
const COLOR_DARK := Color("#1a1c2c")
const COLOR_PURPLE := Color("#5d275d")
const COLOR_RED := Color("#b13e53")
const COLOR_ORANGE := Color("#ef7d57")
const COLOR_YELLOW := Color("#ffcd75")
const COLOR_LIGHT_GREEN := Color("#a7f070")
const COLOR_GREEN := Color("#38b764")
const COLOR_DARK_GREEN := Color("#257179")
const COLOR_DARK_BLUE := Color("#29366f")
const COLOR_BLUE := Color("#3b5dc9")
const COLOR_SKY := Color("#41a6f6")
const COLOR_LIGHT_BLUE := Color("#73eff7")
const COLOR_WHITE := Color("#f4f4f4")
const COLOR_LIGHT_GREY := Color("#94b0c2")
const COLOR_GREY := Color("#566c86")
const COLOR_DARK_GREY := Color("#333c57")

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
@export_range(-40.0, 12.0, 0.5) var coin_sound_volume_db: float = -6.0
## Coins within this many seconds of the previous one raise the pitch
@export var coin_combo_window: float = 0.4
@export var coin_pitch_step: float = 0.06
@export var coin_pitch_max: float = 1.6
## Players of the pickup sound (fast coins do not cut each other off)
@export var coin_sound_voices: int = 4
## Minimum real seconds between two coin pickup sounds (prevents stacking on sweeps)
@export var coin_sound_min_interval: float = 0.06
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
## Glitter burst when a coin is picked up and (smaller, coin_heart_glitter_mult)
## when it reaches the heart; at most one of each every coin_glitter_min_interval
## (real) seconds, so sweeps sparkle without flickering
@export var coin_glitter_min_interval: float = 0.04
@export var coin_heart_glitter_mult: float = 0.5
## Punch of the HUD coin counter (top left) when gold is credited: scale peak
## coin_punch_scale_small, from coin_punch_big_amount coins coin_punch_scale_big;
## the coin icon follows coin_punch_icon_delay s later and lights up
## (modulate coin_punch_icon_flash, > 1 = brighter)
@export var coin_punch_scale_small: float = 1.2
@export var coin_punch_scale_big: float = 1.4
@export var coin_punch_big_amount: int = 20
@export var coin_punch_duration: float = 0.15
@export var coin_punch_icon_delay: float = 0.03
@export var coin_punch_icon_flash := Color(1.6, 1.6, 1.6)

@export_group("Death")
## Flash of the killing blow (longer than the hit flash, never shortened)
@export var death_flash_duration: float = 0.15
## Corpse slides knockback_distance px away from the heart in
## knockback_duration s and hops knockback_hop px (elite / boss: times mult)
@export var knockback_distance: float = 8.0
@export var knockback_duration: float = 0.18
@export var knockback_hop: float = 4.0
@export var knockback_elite_mult: float = 1.5
@export var knockback_boss_mult: float = 0.5
## Death burst size: elite, boss, normal enemies killed by foxlings (calmer)
@export var death_particles_elite_mult: float = 1.8
@export var death_particles_boss_mult: float = 3.0
@export var death_particles_foxling_mult: float = 0.6
## Dropped coin: sideways speed away from the heart, upward speed (px/s)
@export var coin_drop_speed_x_min: float = 20.0
@export var coin_drop_speed_x_max: float = 110.0
@export var coin_drop_speed_y_min: float = 250.0
@export var coin_drop_speed_y_max: float = 350.0
## Pop of a dropped coin: scale start -> overshoot -> 1 in coin_drop_pop_duration
@export var coin_drop_pop_start: float = 0.6
@export var coin_drop_pop_overshoot: float = 1.2
@export var coin_drop_pop_duration: float = 0.2
## Dust where a coin lands (factor of the dust preset, half width in px)
@export var coin_land_dust_mult: float = 0.3
@export var coin_land_dust_half_width: float = 3.0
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

## Particle presets for burst(): one CPUParticles2D scene each (tune them in
## their inspector, scenes/vfx/)
const BURST_PRESETS: Dictionary[StringName, PackedScene] = {
	&"click": preload("res://scenes/vfx/click_sparks.tscn"),
	&"dust": preload("res://scenes/vfx/build_dust.tscn"),
	&"coin_glitter": preload("res://scenes/vfx/coin_glitter.tscn"),
	&"death": preload("res://scenes/vfx/death_burst.tscn"),
	&"card_burst": preload("res://scenes/vfx/card_burst.tscn"),
}
# White 1x1 texture for every burst: a particle is then exactly scale_amount px
var _particle_texture: ImageTexture
var _active_bursts: Array[CPUParticles2D] = []
var _coin_glitter_last_msec: int = -100000
var _coin_heart_glitter_last_msec: int = -100000
var _crit_sparks_ramp: Gradient
var _block_sparks_ramp: Gradient


func _ready() -> void:
	var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	_particle_texture = ImageTexture.create_from_image(image)
	_crit_sparks_ramp = ramp([COLOR_WHITE, COLOR_YELLOW, COLOR_WHITE])
	_block_sparks_ramp = ramp([COLOR_WHITE, COLOR_LIGHT_BLUE, COLOR_SKY])
	# Hitstop must be able to restore the time scale, and the shake to keep
	# running, regardless of pause state.
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameEvents.enemy_hit.connect(_on_enemy_hit)
	GameEvents.enemy_killed.connect(_on_enemy_killed)
	GameEvents.heart_damaged.connect(_on_heart_damaged)
	for i in maxi(coin_sound_voices, 1):
		var player := AudioStreamPlayer.new()
		player.name = "CoinVoice%d" % i
		player.bus = Sfx.BUS_SFX
		player.volume_db = coin_sound_volume_db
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
	if now - _coin_last_msec < int(coin_sound_min_interval * 1000.0):
		return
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


## Glitter burst of a coin at pos: picked up, or at_heart (arrived, smaller).
## At most one of each kind every coin_glitter_min_interval.
func coin_glitter(pos: Vector2, at_heart: bool = false) -> void:
	if not _is_on(coin_juice_enabled):
		return
	var now := Time.get_ticks_msec()
	var last := _coin_heart_glitter_last_msec if at_heart else _coin_glitter_last_msec
	if now - last < int(coin_glitter_min_interval * 1000.0):
		return
	if burst(&"coin_glitter", _game_world(), pos,
			{amount_mult = coin_heart_glitter_mult} if at_heart else {}) == null:
		return
	if at_heart:
		_coin_heart_glitter_last_msec = now
	else:
		_coin_glitter_last_msec = now


## Gold credited: punch of the HUD coin counter and (a bit later) its icon,
## bigger from coin_punch_big_amount coins
func coin_punch(amount: int, label: Control, icon: Control) -> void:
	if not _is_on(coin_juice_enabled) or amount <= 0:
		return
	var peak := coin_punch_scale_big if amount >= coin_punch_big_amount else coin_punch_scale_small
	ui_punch(label, peak, coin_punch_duration, COLOR_YELLOW)
	ui_punch(icon, peak, coin_punch_duration, coin_punch_icon_flash, coin_punch_icon_delay)


## UI punch: scale to scale_peak around the centre and back (TRANS_BACK), the
## colour flashes to color and back. Labels change their font colour (a
## modulate would only multiply the theme colour), other controls modulate
## (values > 1 brighten). A running punch on the same control is killed and
## reset first, so fast repeats always end exactly on scale 1 and white. Runs
## through hitstops (ignores the time scale). delay: seconds before it starts.
func ui_punch(target: Control, scale_peak: float = 1.3, duration: float = 0.15,
		color: Color = COLOR_YELLOW, delay: float = 0.0) -> void:
	if not enabled or not is_instance_valid(target):
		return
	var label := target as Label
	if target.has_meta(&"juice_punch_tween"):
		(target.get_meta(&"juice_punch_tween") as Tween).kill()
	target.scale = Vector2.ONE
	target.modulate = Color.WHITE
	if label:
		label.remove_theme_color_override(&"font_color")
	# centre pivot (pivot_offset adds to the ratio: keep a custom one as it is)
	if target.pivot_offset == Vector2.ZERO:
		target.pivot_offset_ratio = Vector2(0.5, 0.5)

	var tween := target.create_tween().set_ignore_time_scale(true)
	target.set_meta(&"juice_punch_tween", tween)
	if delay > 0.0:
		tween.tween_interval(delay)
	var base_color := label.get_theme_color(&"font_color") if label else Color.WHITE
	tween.tween_callback(func() -> void:
		target.scale = Vector2.ONE * scale_peak
		if label:
			label.add_theme_color_override(&"font_color", color)
		else:
			target.modulate = color)
	tween.set_parallel()
	tween.chain().tween_property(target, "scale", Vector2.ONE, duration) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if label:
		tween.tween_method(func(c: Color) -> void: label.add_theme_color_override(&"font_color", c),
				color, base_color, duration).set_ease(Tween.EASE_IN)
	else:
		tween.tween_property(target, "modulate", Color.WHITE, duration).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(func() -> void:
		target.scale = Vector2.ONE
		target.modulate = Color.WHITE
		if label:
			label.remove_theme_color_override(&"font_color"))


## Death of an enemy (after its kill logic): strong flash, knockback away from
## the heart (dir_x), death burst. Sizes by tier; normal enemies killed by
## foxlings (source not &"click") burst calmer.
func enemy_death(enemy: BaseEnemy, dir_x: float, source: StringName) -> void:
	if not _is_on(death_juice_enabled) or not is_instance_valid(enemy):
		return
	var stats := enemy.stats
	flash(enemy.animated_sprite, 1.0, death_flash_duration, true)
	var distance_mult := 1.0
	var particles_mult := 1.0
	if stats and stats.is_boss():
		distance_mult = knockback_boss_mult
		particles_mult = death_particles_boss_mult
	elif stats and stats.is_elite():
		distance_mult = knockback_elite_mult
		particles_mult = death_particles_elite_mult
	elif source != &"click":
		particles_mult = death_particles_foxling_mult
	var bounds := Vector2(-INF, INF)
	if enemy.main_scene and enemy.main_scene.has_method(&"get_build_bounds"):
		bounds = enemy.main_scene.get_build_bounds()
	knockback(enemy, enemy.animated_sprite, dir_x, knockback_distance * distance_mult, knockback_hop, bounds)
	var options := {amount_mult = particles_mult, direction = Vector2(dir_x, -1.0)}
	if stats and stats.death_colors:
		options[&"color_ramp"] = stats.death_colors
	burst(&"death", _game_world(), enemy.get_hit_point(), options)


## Pushes body distance px along dir_x (whole pixels, eases out, x kept within
## bounds = (min, max) global x) while visual hops hop px up and lands exactly
## on its base. For bodies whose physics no longer moves them (dead enemies).
## Tweens live on the nodes and die with them.
func knockback(body: Node2D, visual: Node2D, dir_x: float, distance: float, hop: float,
		bounds: Vector2 = Vector2(-INF, INF)) -> void:
	if not is_instance_valid(body) or dir_x == 0.0:
		return
	var start_x := body.global_position.x
	var end_x := clampf(start_x + signf(dir_x) * distance, bounds.x, bounds.y)
	var slide := body.create_tween()
	slide.tween_method(func(x: float) -> void: body.global_position.x = roundf(x),
			start_x, end_x, knockback_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if hop <= 0.0 or not is_instance_valid(visual):
		return
	var base_y := visual.position.y
	var half := knockback_duration / 2.0
	var set_y := func(y: float) -> void: visual.position.y = roundf(y)
	var jump := visual.create_tween()
	jump.tween_method(set_y, base_y, base_y - hop, half).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	jump.tween_method(set_y, base_y - hop, base_y, half).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	jump.tween_callback(func() -> void: visual.position.y = base_y)


## Launch velocity of a coin dropped by a dying enemy: out of the blow
## (dir_x away from the heart) and up
func coin_drop_velocity(dir_x: float) -> Vector2:
	var x := randf_range(coin_drop_speed_x_min, coin_drop_speed_x_max) * signf(dir_x)
	return Vector2(x, -randf_range(coin_drop_speed_y_min, coin_drop_speed_y_max))


## Pop of a freshly dropped coin's sprite
func coin_drop_pop(sprite: Node2D) -> void:
	if not _is_on(death_juice_enabled):
		return
	var half := coin_drop_pop_duration / 2.0
	_play_scale(sprite, Vector2.ONE * coin_drop_pop_start,
			[Vector2.ONE * coin_drop_pop_overshoot, Vector2.ONE], [half, half],
			[Tween.TRANS_QUAD, Tween.TRANS_BACK], 0.0)


## Little dust where a coin lands (sprite: the coin's sprite, bottom edge)
func coin_land_dust(sprite: AnimatedSprite2D) -> void:
	if not _is_on(death_juice_enabled) or not is_instance_valid(sprite):
		return
	var bottom := sprite.global_position + Vector2(0, sprite_bottom_offset(sprite) * absf(sprite.global_scale.y))
	burst(&"dust", _game_world(), bottom + Vector2(0, -1),
			{amount_mult = coin_land_dust_mult, extents = Vector2(coin_land_dust_half_width, 0.5)})


## Small squash of the heart sprite when a coin flies in (never stacks: the
## running one is restarted)
func coin_heart_pulse(heart_sprite: Node2D) -> void:
	if not _is_on(coin_juice_enabled):
		return
	squash(heart_sprite, coin_heart_pulse_amount, coin_heart_pulse_duration)


## One-shot particle burst of a preset (BURST_PRESETS) at pos (global, rounded
## to whole pixels), added to parent and freed when done. Returns the burst, or
## null when particles are off, the preset is unknown or max_active_bursts are
## alive (then it is skipped).
## options (all optional):
##   amount_mult: float     particle count factor (at least 1 particle)
##   direction: Vector2     main direction (spread stays the preset's)
##   spread: float          spread in degrees (overrides the preset)
##   color_ramp: Gradient   overrides the preset's ramp
##   z_index: int           overrides the preset's (sparks and death 12: above the
##                          enemies (EnemyContainer 10), coin glitter 6, dust 3)
##   extents: Vector2       rectangle emission with these half extents
##   velocity_mult: float   factor on the preset's start velocity
## Pixel size = the preset's scale_amount (1 = 1 px with the 1x1 texture).
## Inherits the parent's process mode (pauses with the game) and slows down in
## a hitstop like everything else.
func burst(preset: StringName, parent: Node, pos: Vector2, options: Dictionary = {}) -> CPUParticles2D:
	if not _is_on(particles_enabled) or parent == null or not is_instance_valid(parent):
		return null
	if _active_bursts.size() >= max_active_bursts:
		return null
	var scene: PackedScene = BURST_PRESETS.get(preset)
	if scene == null:
		push_warning("Juice.burst: unknown preset %s" % preset)
		return null
	var particles := scene.instantiate() as CPUParticles2D
	particles.texture = _particle_texture
	# set everything before the emission starts (amount restarts the particles)
	if options.has(&"amount_mult"):
		particles.amount = maxi(1, roundi(particles.amount * float(options[&"amount_mult"])))
	if options.has(&"direction"):
		var dir: Vector2 = options[&"direction"]
		if dir != Vector2.ZERO:
			particles.direction = dir.normalized()
	if options.has(&"spread"):
		particles.spread = float(options[&"spread"])
	if options.has(&"color_ramp"):
		particles.color_ramp = options[&"color_ramp"]
	if options.has(&"z_index"):
		particles.z_index = int(options[&"z_index"])
	if options.has(&"extents"):
		particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		particles.emission_rect_extents = options[&"extents"]
	if options.has(&"velocity_mult"):
		var mult := float(options[&"velocity_mult"])
		particles.initial_velocity_min *= mult
		particles.initial_velocity_max *= mult

	parent.add_child(particles)
	particles.global_position = pos.round()
	_active_bursts.append(particles)
	particles.tree_exiting.connect(func() -> void: _active_bursts.erase(particles))
	particles.finished.connect(particles.queue_free)
	# safety net in case finished never comes; dies with the burst
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = particles.lifetime * 2.0 + 0.5
	timer.timeout.connect(particles.queue_free)
	particles.add_child(timer)
	timer.start()
	particles.restart()
	return particles


## Sparks of a click on enemy at its hit point, away from the heart. crit:
## more and yellow-white; blocked: fewer and light blue. At most one burst per
## enemy every click_sparks_min_interval (crits always).
func click_sparks(enemy: Node2D, crit: bool = false, blocked: bool = false) -> void:
	if not _is_on(particles_enabled) or not is_instance_valid(enemy):
		return
	var now := Time.get_ticks_msec()
	if not crit and now < int(enemy.get_meta(&"juice_sparks_next_msec", 0)):
		return
	enemy.set_meta(&"juice_sparks_next_msec", now + int(click_sparks_min_interval * 1000.0))
	var options := {}
	if enemy is GroundEnemy:
		# facing points to the heart; slightly up so gravity arcs them nicely
		options[&"direction"] = Vector2(-(enemy as GroundEnemy).facing, -0.3)
		options[&"spread"] = click_sparks_spread
	if crit:
		options[&"amount_mult"] = click_sparks_crit_mult
		options[&"color_ramp"] = _crit_sparks_ramp
	elif blocked:
		options[&"amount_mult"] = click_sparks_block_mult
		options[&"color_ramp"] = _block_sparks_ramp
	var at: Vector2 = enemy.call(&"get_hit_point") if enemy.has_method(&"get_hit_point") else enemy.global_position
	burst(&"click", _game_world(), at, options)


## Dust along the bottom edge of a building or foxling sprite, as wide as its
## current frame (placed, upgraded, standing again, spawned)
func build_dust(sprite: AnimatedSprite2D, amount_mult: float = 1.0) -> void:
	if not _is_on(particles_enabled) or not is_instance_valid(sprite) or sprite.sprite_frames == null \
			or not sprite.sprite_frames.has_animation(sprite.animation):
		return
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return
	var w := float(tex.get_width())
	var center_x := sprite.offset.x + (0.0 if sprite.centered else w / 2.0)
	var bottom := sprite.to_global(Vector2(center_x, sprite_bottom_offset(sprite)))
	var half_width := roundf(w / 2.0 * absf(sprite.global_scale.x))
	burst(&"dust", _game_world(), bottom + Vector2(0, -1),
			{amount_mult = amount_mult, extents = Vector2(half_width, 0.5)})


# GameWorld of the running main scene (world bursts go there, not into the
# node that triggers them, which may be freed or moved)
func _game_world() -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null(^"%GameWorld") if scene else null


## Gradient with hard colour steps (constant interpolation), colours evenly
## spread, for burst()'s color_ramp option.
func ramp(colors: Array[Color]) -> Gradient:
	var gradient := Gradient.new()
	gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets := PackedFloat32Array()
	for i in colors.size():
		offsets.append(float(i) / colors.size())
	gradient.offsets = offsets
	gradient.colors = PackedColorArray(colors)
	return gradient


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
## the previous one is still above flash_busy_threshold is shorter and weaker,
## unless force (death flash).
func flash(target: CanvasItem, strength: float = 1.0, duration: float = -1.0, force: bool = false) -> void:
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
	if not force and current != null and float(current) > flash_busy_threshold:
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

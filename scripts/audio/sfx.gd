extends Node
## Central sound manager (autoload "Sfx", scene scenes/sfx.tscn).
## Registered after GameEvents and before Juice.
##
## Plays sounds by StringName ID using one AudioStreamPlayer per SfxDef
## (max_polyphony handles voice limiting automatically). Missing or empty
## streams stay silent without errors.

const BUS_MASTER: StringName = &"Master"
const BUS_SFX: StringName = &"SFX"
const BUS_UI: StringName = &"UI"
const BUS_MUSIC: StringName = &"Music"
const BUS_AMBIENCE: StringName = &"Ambience"

const SETTINGS_PATH: String = "user://settings.cfg"
const SETTINGS_SECTION_AUDIO: String = "audio"
const SETTINGS_KEY_SFX_VOLUME: String = "sfx_volume"
const DEFAULT_SFX_VOLUME_PERCENT: float = 100.0

@export var sounds: Array[SfxDef] = []

var sfx_volume_percent: float = DEFAULT_SFX_VOLUME_PERCENT

var _defs: Dictionary[StringName, SfxDef] = {}
var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _last_play_msec: Dictionary[StringName, int] = {}
var _warned_unknown_ids: Dictionary[StringName, bool] = {}


func _ready() -> void:
	# UI sounds must keep playing while the game tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	_build_players()
	_connect_events()


func _connect_events() -> void:
	GameEvents.enemy_hit.connect(_on_enemy_hit)
	GameEvents.enemy_killed.connect(_on_enemy_killed)
	GameEvents.wall_damaged.connect(_on_wall_damaged)
	GameEvents.heart_damaged.connect(_on_heart_damaged)
	GameEvents.wave_completed.connect(_on_wave_completed)


func _on_enemy_hit(enemy: Node, _amount: float, source: StringName) -> void:
	if source != &"click":
		return
	if is_instance_valid(enemy) and enemy.get("last_hit_was_crit"):
		play(&"kp03")
	else:
		play(&"kp02")


func _on_enemy_killed(enemy: Node, _source: StringName) -> void:
	var stats: EnemyStats = enemy.get("stats") if is_instance_valid(enemy) else null
	if stats and stats.is_boss():
		play(&"bo04")
	elif stats and stats.is_elite():
		play(&"ge02", 0.85)
	else:
		play(&"ge02")


func _on_wall_damaged(_wall: Node, _amount: float, _attacker: Node) -> void:
	play(&"ge03")


func _on_heart_damaged(_amount: float, _attacker: Node) -> void:
	play(&"he01")


func _on_wave_completed(_wave_number: int) -> void:
	play(&"we02")


func _build_players() -> void:
	for def in sounds:
		if def == null or def.id == &"":
			continue
		_defs[def.id] = def
		_last_play_msec[def.id] = -1000000
		if def.stream == null:
			print_verbose("Sfx: '%s' has no stream assigned (silent)." % def.id)
		var player := AudioStreamPlayer.new()
		player.name = "Sfx_%s" % String(def.id)
		player.stream = def.stream
		player.bus = def.bus
		player.volume_db = def.volume_db
		player.max_polyphony = maxi(def.max_voices, 1)
		add_child(player)
		_players[def.id] = player


## Plays the sound with the given ID. Optional pitch_scale multiplies with any
## AudioStreamRandomizer pitch variation. Silently ignored if stream is empty
## or called faster than min_interval (real time, unaffected by hitstop).
func play(id: StringName, pitch_scale: float = 1.0) -> void:
	var def: SfxDef = _defs.get(id)
	if def == null:
		if OS.is_debug_build() and not _warned_unknown_ids.has(id):
			_warned_unknown_ids[id] = true
			push_warning("Sfx.play: unknown sound ID '%s'" % id)
		return
	if def.stream == null:
		return
	var player: AudioStreamPlayer = _players.get(id)
	if player == null:
		return
	var now: int = Time.get_ticks_msec()
	var min_ms: int = int(def.min_interval * 1000.0)
	if min_ms > 0 and now - _last_play_msec[id] < min_ms:
		return
	_last_play_msec[id] = now
	player.pitch_scale = pitch_scale
	player.play()


## Sets bus volume as linear 0..1 (mutes the bus at 0 to avoid residual audio).
func set_bus_volume_linear(bus: StringName, value: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	var clamped: float = clampf(value, 0.0, 1.0)
	AudioServer.set_bus_volume_linear(idx, clamped)
	AudioServer.set_bus_mute(idx, clamped <= 0.0)


## Returns bus volume as linear 0..1 (0 if muted or unknown).
func get_bus_volume_linear(bus: StringName) -> float:
	var idx: int = AudioServer.get_bus_index(bus)
	if idx < 0 or AudioServer.is_bus_mute(idx):
		return 0.0
	return AudioServer.get_bus_volume_linear(idx)


## Sets SFX bus volume in percent (0..100) and applies it immediately.
func set_sfx_volume_percent(percent: float) -> void:
	sfx_volume_percent = clampf(percent, 0.0, 100.0)
	set_bus_volume_linear(BUS_SFX, sfx_volume_percent / 100.0)


## Loads audio settings from user://settings.cfg and applies them immediately.
func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		sfx_volume_percent = clampf(
			float(cfg.get_value(SETTINGS_SECTION_AUDIO, SETTINGS_KEY_SFX_VOLUME, DEFAULT_SFX_VOLUME_PERCENT)),
			0.0,
			100.0
		)
	else:
		sfx_volume_percent = DEFAULT_SFX_VOLUME_PERCENT
	set_bus_volume_linear(BUS_SFX, sfx_volume_percent / 100.0)


## Saves current audio settings to user://settings.cfg.
func save_settings() -> void:
	var cfg := ConfigFile.new()
	# Preserve other sections/keys if the file already exists.
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SETTINGS_SECTION_AUDIO, SETTINGS_KEY_SFX_VOLUME, sfx_volume_percent)
	cfg.save(SETTINGS_PATH)

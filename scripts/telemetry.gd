extends Node
## Autoload "Telemetry": balancing log of normal runs, independent of the debug
## mode. After every wave one row is appended to user://balance_log.csv, at the
## end of a run (game over, restart, main menu, closing the window) one more row
## with wave = -1 and the reached wave in the "enemies" column.
## Only in debug builds (editor runs), never in an exported game. Rows of debug
## runs have debug = 1, so test runs can be filtered out later.
##
## Wave rows count per wave (kills, gold, heart damage, effect triggers), the
## run end row counts the whole run. cards_taken always lists every card taken
## so far ("id" once per stack, separated by |).

const LOG_FILE: String = "user://balance_log.csv"
const COLUMNS: PackedStringArray = [
	"debug", "run_id", "wave", "enemies", "wave_duration_s", "heart_damage_taken",
	"heart_hp_end", "gold_earned", "gold_spent", "gold_end", "knights", "archers",
	"workers", "houses", "walls", "wall_upgrades", "click_damage", "crits", "kills_click", "kills_knight",
	"kills_archer", "kills_bounce", "kills_thorns", "kills_fire", "kills_lightning", "kills_shatter",
	"cards_taken", "effect_triggers",
]
const KILL_SOURCES: Array[StringName] = [
	&"click", &"knight", &"archer", &"bounce", &"thorns", &"fire", &"lightning", &"shatter",
]

## Switch to turn the log off (it is never written in exported builds anyway)
@export var telemetry_enabled := true

## The running main scene (null: no run is being recorded)
var _main: Node = null
var _run_id: String = ""
var _wave_running: bool = false
# per wave
var _wave: Dictionary = {}
# whole run
var _run: Dictionary = {}
# effect id -> trigger_count at the end of the last wave
var _last_triggers: Dictionary = {}


func _ready() -> void:
	GameEvents.enemy_killed.connect(_on_enemy_killed)
	GameEvents.heart_damaged.connect(_on_heart_damaged)
	GameEvents.wave_completed.connect(_on_wave_completed)


func is_active() -> bool:
	return telemetry_enabled and OS.is_debug_build()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		end_run()


func _process(delta: float) -> void:
	# game time (time scale included, pauses excluded: this node is pausable)
	if _main and _wave_running:
		_wave["duration"] += delta


## Called by main in _ready: starts recording a new run
func start_run(main: Node) -> void:
	end_run()
	if not is_active():
		return
	_main = main
	_run_id = "%d_%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]
	_wave_running = false
	_wave = _new_counters()
	_run = _new_counters()
	_last_triggers.clear()


## Called by main when a wave starts
func on_wave_started() -> void:
	if _main == null:
		return
	_wave_running = true


## Called by main for every change of the gold. Refunds (cancelled buildings,
## torn down structures) reduce the gold spent instead of counting as earned.
func record_gold(amount: int, is_refund: bool = false) -> void:
	if _main == null:
		return
	for counters in [_wave, _run]:
		if is_refund:
			counters["gold_spent"] -= amount
		elif amount > 0:
			counters["gold_earned"] += amount
		else:
			counters["gold_spent"] -= amount


## Writes the run end row (wave = -1) and stops recording. Safe to call more
## than once: only the first call after start_run writes.
func end_run() -> void:
	if _main == null:
		return
	if is_instance_valid(_main):
		# a run that ends during a wave: count the wave's time so far
		if _wave_running:
			_run["duration"] += _wave["duration"]
			_wave_running = false
		var reached: int = _main.enemy_spawner.wave_number
		_append_row(_build_row(-1, reached, _run, _get_effect_triggers(false)))
	_main = null


func _new_counters() -> Dictionary:
	var counters := {"duration": 0.0, "heart_damage": 0.0, "gold_earned": 0, "gold_spent": 0, "crits": 0}
	for source in KILL_SOURCES:
		counters["kills_" + source] = 0
	return counters


## A critical click (base_enemy.on_clicked)
func record_crit() -> void:
	if _main == null:
		return
	_wave["crits"] += 1
	_run["crits"] += 1


func _on_enemy_killed(_enemy: Node, source: StringName) -> void:
	if _main == null or not source in KILL_SOURCES:
		return
	_wave["kills_" + source] += 1
	_run["kills_" + source] += 1


func _on_heart_damaged(amount: float, _attacker: Node) -> void:
	if _main == null:
		return
	_wave["heart_damage"] += amount
	_run["heart_damage"] += amount


func _on_wave_completed(wave_number: int) -> void:
	if _main == null:
		return
	_wave_running = false
	_run["duration"] += _wave["duration"]
	# deferred: Interest, Veterans and co. react to the same signal first
	_write_wave_row.call_deferred(wave_number, _main.enemy_spawner.n_this_wave)


func _write_wave_row(wave_number: int, enemies: int) -> void:
	if _main == null or not is_instance_valid(_main):
		return
	_append_row(_build_row(wave_number, enemies, _wave, _get_effect_triggers(true)))
	_wave = _new_counters()


func _build_row(wave: int, enemies: int, counters: Dictionary, triggers: String) -> Array:
	var main := _main
	return [
		1 if GameManager.debug_mode else 0,
		_run_id,
		wave,
		enemies,
		snappedf(counters["duration"], 0.01),
		snappedf(counters["heart_damage"], 0.01),
		snappedf(main.heart.health_bar.value, 0.01),
		counters["gold_earned"],
		counters["gold_spent"],
		main.coin_count,
		_count_group(&"knights"),
		_count_group(&"archers"),
		_count_group(&"workers"),
		main.house_array.size(),
		main.wall_array.size(),
		_count_wall_upgrades(),
		GameManager.player_stats.click_damage,
		counters["crits"],
		counters["kills_click"],
		counters["kills_knight"],
		counters["kills_archer"],
		counters["kills_bounce"],
		counters["kills_thorns"],
		counters["kills_fire"],
		counters["kills_lightning"],
		counters["kills_shatter"],
		_get_cards_taken(),
		triggers,
	]


func _count_group(group: StringName) -> int:
	var n := 0
	for node in get_tree().get_nodes_in_group(group):
		if not node.is_queued_for_deletion():
			n += 1
	return n


## Sum of the levels of all walls
func _count_wall_upgrades() -> int:
	var n := 0
	for wall in _main.wall_array:
		if is_instance_valid(wall) and not wall.is_queued_for_deletion():
			n += wall.level
	return n


## "momentum|momentum|ricochet": every card id once per stack, in pick order
func _get_cards_taken() -> String:
	var ids: PackedStringArray = []
	var taken: Dictionary = _main.upgrade_manager.taken
	for id in taken:
		for i in taken[id]:
			ids.append(String(id))
	return "|".join(ids)


## "momentum:12|ricochet:40". per_wave: triggers since the last wave row.
func _get_effect_triggers(per_wave: bool) -> String:
	var parts: PackedStringArray = []
	var effects: Dictionary = _main.upgrade_manager.effects
	for id in effects:
		var effect: UpgradeEffect = effects[id]
		if not is_instance_valid(effect):
			continue
		var count: int = effect.trigger_count
		if per_wave:
			count -= _last_triggers.get(id, 0)
			_last_triggers[id] = effect.trigger_count
		parts.append("%s:%d" % [id, count])
	return "|".join(parts)


func _append_row(values: Array) -> void:
	_archive_outdated_log()
	var is_new := not FileAccess.file_exists(LOG_FILE)
	var file := FileAccess.open(LOG_FILE, FileAccess.WRITE if is_new else FileAccess.READ_WRITE)
	if file == null:
		push_warning("Telemetry: cannot open %s (error %d)" % [LOG_FILE, FileAccess.get_open_error()])
		return
	file.seek_end()
	if is_new:
		file.store_line(",".join(COLUMNS))
	var fields: PackedStringArray = []
	for value in values:
		fields.append(str(value))
	file.store_line(",".join(fields))


## A log written with other columns (older version) is renamed to
## balance_log_<unix time>.csv, so the new rows do not end up under a wrong header
func _archive_outdated_log() -> void:
	if not FileAccess.file_exists(LOG_FILE):
		return
	var file := FileAccess.open(LOG_FILE, FileAccess.READ)
	if file == null:
		return
	var header := file.get_line()
	file.close()
	if header == ",".join(COLUMNS):
		return
	var archive := LOG_FILE.get_basename() + "_%d.csv" % int(Time.get_unix_time_from_system())
	var err := DirAccess.rename_absolute(LOG_FILE, archive)
	if err != OK:
		push_warning("Telemetry: cannot archive %s (error %d)" % [LOG_FILE, err])

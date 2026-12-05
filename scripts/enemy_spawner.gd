extends Node2D
## Spawns the enemy waves. Between waves there is a build phase without time
## limit: the next wave is rolled completely at the start of the build phase
## (wave_plan) and only starts when the player presses "Start wave"
## (start_wave()). The wave preview is calculated from exactly this plan, the
## spawner only works through it and does not roll anything while spawning.

## All non-boss enemies (basic, medium, elite)
@export var enemy_pool : Array[EnemyStats] = []
## Bosses, taking turns: the 1st boss wave gets boss_pool[0], the 2nd [1], ...
@export var boss_pool : Array[EnemyStats] = []
@export var spawn_interval_min : float = 1.0
@export var spawn_interval_max : float = 1.0

@export var spawn_points_path : Array[NodePath] = []
@export var enemy_container_path : NodePath
@export var spawn_timer_one_shot : bool

var spawn_points : Array[Marker2D]
var enemy_container : Node2D
var spawn_timer : Timer

var wave_number : int = 0
var n_this_wave : int
var n_current : int = 0
var n_spawned : int = 0

@export_group("Difficulty")
## Number of enemies in wave 1
@export var n_base : int = 3
## More enemies per wave (0.12 = +12 %). Mainly sets the wave length (and the
## gold per wave): the spawn interval limits how many enemies are on the field.
@export var enemy_growth_rate : float = 0.12
## More health per wave for every enemy (0.07 = +7 %), on top of the scene's
## EnemyStats.max_health. The most sensitive balancing value: together
## with spawn_acceleration it sets the pressure per second.
@export var hp_growth_rate : float = 0.058
## Spawn interval shrinks per wave: interval = base_interval *
## max(spawn_factor_floor, (1 - spawn_acceleration) ^ (wave - 1))
@export var spawn_acceleration : float = 0.05
## Lowest speed-up factor: the base interval never shrinks below this share
## (0.25 = spawns get at most four times faster). Applied to the factor, not
## the interval, so the random spread of the base interval is kept.
@export var spawn_factor_floor : float = 0.25
## Every boss_every-th wave brings one boss (0 = never)
@export var boss_every : int = 10
## Share of the normal enemy count in a boss wave
@export var boss_wave_enemy_share : float = 0.6
## Chance for one elite per wave (from the unlocked elites, see their min_wave)
@export var elite_chance : float = 0.35
## Seconds between the members of a pack (EnemyStats.group_size)
@export var pack_spawn_interval : float = 0.25
@export_group("")

# true from start_wave() until every enemy of the wave has been spawned and killed
var wave_in_progress : bool = false
# The next (or running) wave, rolled at the start of the build phase:
# [{ "type": EnemyStats.id (String), "spawn": index in spawn_points,
#    "pack": true for the 2nd+ member of a pack (spawns right after) }, ...]
var wave_plan : Array[Dictionary] = []
# EnemyStats.id (String) -> EnemyStats, from enemy_pool and boss_pool
var _stats_by_id : Dictionary = {}

signal wave_starting
## The wave is over (or the game just started): the player may build.
## next_wave_plan is the already rolled plan of the coming wave.
signal build_phase_started(next_wave_number: int, next_wave_plan: Array[Dictionary])
signal build_phase_ended


func _ready() -> void:
	for stats in enemy_pool + boss_pool:
		if stats:
			_stats_by_id[String(stats.id)] = stats
	initiate_spawn_timer()
	initiate_node_paths()
	# deferred: main connects to our signals in its _ready, which runs after ours
	_start_build_phase.call_deferred()


func start_wave() -> void:
	if wave_in_progress:
		return
	if wave_plan.is_empty():
		prepare_next_wave()
	wave_number += 1
	n_this_wave = wave_plan.size()
	n_spawned = 0
	wave_in_progress = true
	print("n this wave: " + str(n_this_wave))
	spawn_timer.wait_time = get_spawn_interval(wave_number)
	if GameManager.debug_mode:
		var factor := get_spawn_factor(wave_number)
		print("[DEBUG] wave %d spawn factor %.2f: interval %.2f-%.2f s (avg %.2f s)" % [
			wave_number, factor, spawn_interval_min * factor, spawn_interval_max * factor,
			(spawn_interval_min + spawn_interval_max) / 2.0 * factor])
		var parts : PackedStringArray = []
		var summary := get_wave_plan_summary()
		for id in summary:
			parts.append("%s: %d" % [id, summary[id]["count"]])
		print("[DEBUG] wave %d enemies: %s" % [wave_number, ", ".join(parts)])
	build_phase_ended.emit()
	wave_starting.emit()
	spawn_timer.start()


## Rolls the complete next wave (enemy types and spawn points) into wave_plan.
## Normal enemies are drawn by spawn_weight from the unlocked basic and
## medium enemies; packs (group_size) share a spawn point and always come
## complete (the last pack may make the wave a little larger). Then maybe one
## elite, and in every boss_every-th wave one boss at the end (the normal part
## is cut to boss_wave_enemy_share).
func prepare_next_wave() -> void:
	var next_wave : int = wave_number + 1
	var n_enemies : int = roundi(n_base * (1 + enemy_growth_rate) ** (next_wave - 1))
	var boss := get_boss_for_wave(next_wave)
	if boss:
		n_enemies = maxi(roundi(n_enemies * boss_wave_enemy_share), 1)
	wave_plan.clear()

	var candidates := _get_normal_candidates(next_wave)
	while wave_plan.size() < n_enemies and not candidates.is_empty():
		var stats := _pick_weighted(candidates)
		var spawn := randi_range(0, spawn_points.size() - 1)
		# a pack always comes complete, even if the wave grows by a few enemies
		var count := maxi(stats.group_size, 1)
		for i in count:
			wave_plan.append({ "type": String(stats.id), "spawn": spawn, "pack": i > 0 })

	var elites := _get_elite_candidates(next_wave)
	if not elites.is_empty() and randf() < elite_chance:
		var elite : EnemyStats = elites.pick_random()
		# somewhere in the second half of the wave
		var at := randi_range(floori(wave_plan.size() / 2.0), wave_plan.size())
		# never inside a pack: the pack's followers would lose their leader
		while at < wave_plan.size() and wave_plan[at]["pack"]:
			at += 1
		wave_plan.insert(at, { "type": String(elite.id), "spawn": randi_range(0, spawn_points.size() - 1), "pack": false })

	if boss:
		wave_plan.append({ "type": String(boss.id), "spawn": randi_range(0, spawn_points.size() - 1), "pack": false })


## The boss of the given wave, or null (bosses take turns in boss_pool order)
func get_boss_for_wave(wave: int) -> EnemyStats:
	if boss_every <= 0 or boss_pool.is_empty() or wave <= 0 or wave % boss_every != 0:
		return null
	return boss_pool[(floori(float(wave) / boss_every) - 1) % boss_pool.size()]


func _is_unlocked(stats: EnemyStats, wave: int) -> bool:
	return stats != null and stats.min_wave <= wave and (stats.max_wave == 0 or wave <= stats.max_wave)


func _get_normal_candidates(wave: int) -> Array[EnemyStats]:
	var result : Array[EnemyStats] = []
	for stats in enemy_pool:
		if _is_unlocked(stats, wave) and not stats.is_elite() and not stats.is_boss() and stats.spawn_weight > 0.0:
			result.append(stats)
	return result


func _get_elite_candidates(wave: int) -> Array[EnemyStats]:
	var result : Array[EnemyStats] = []
	for stats in enemy_pool:
		if _is_unlocked(stats, wave) and stats.is_elite():
			result.append(stats)
	return result


func _pick_weighted(candidates: Array[EnemyStats]) -> EnemyStats:
	var total := 0.0
	for stats in candidates:
		total += stats.spawn_weight
	var roll := randf() * total
	for stats in candidates:
		roll -= stats.spawn_weight
		if roll < 0.0:
			return stats
	return candidates.back()


func get_enemy_stats(id: String) -> EnemyStats:
	return _stats_by_id.get(id)


## All enemy types in preview order (enemy_pool, then boss_pool)
func get_all_stats() -> Array[EnemyStats]:
	var result : Array[EnemyStats] = []
	for stats in enemy_pool + boss_pool:
		if stats:
			result.append(stats)
	return result


## Health of an enemy with base_health (EnemyStats.max_health) in the given wave
func get_enemy_health(base_health: int, wave: int) -> int:
	return roundi(base_health * (1.0 + hp_growth_rate) ** (maxi(wave, 1) - 1))


## Seconds between two spawns in the given wave: a random base interval from
## spawn_interval_min/max, scaled by the wave's speed-up factor
func get_spawn_interval(wave: int) -> float:
	var base_interval : float = randf_range(spawn_interval_min, spawn_interval_max)
	return base_interval * get_spawn_factor(wave)


## Speed-up factor of the given wave (1.0 in wave 1, at least spawn_factor_floor)
func get_spawn_factor(wave: int) -> float:
	return maxf(spawn_factor_floor, (1.0 - spawn_acceleration) ** (maxi(wave, 1) - 1))


## Counts the planned enemies per type and the sides they come from:
## { "goblin": { "count": 7, "left": true, "right": false }, ... }
func get_wave_plan_summary() -> Dictionary:
	var summary : Dictionary = {}
	for entry in wave_plan:
		var type : String = entry["type"]
		if not summary.has(type):
			summary[type] = { "count": 0, "left": false, "right": false }
		summary[type]["count"] += 1
		if is_left_spawn(entry["spawn"]):
			summary[type]["left"] = true
		else:
			summary[type]["right"] = true
	return summary


## Counts the planned enemies per wave preview row (EnemyStats.PreviewTier):
## { PreviewTier: { "count": 7, "left": true, "right": false }, ... }
func get_wave_tier_summary() -> Dictionary:
	var summary : Dictionary = {}
	for entry in wave_plan:
		var stats := get_enemy_stats(entry["type"])
		if stats == null:
			continue
		var tier := stats.get_preview_tier()
		if not summary.has(tier):
			summary[tier] = { "count": 0, "left": false, "right": false }
		summary[tier]["count"] += 1
		if is_left_spawn(entry["spawn"]):
			summary[tier]["left"] = true
		else:
			summary[tier]["right"] = true
	return summary


## True if the spawn point lies left of the heart (fallback: index 0 = left)
func is_left_spawn(spawn_index: int) -> bool:
	var heart := get_node_or_null("%Heart") as Node2D
	if heart and spawn_index >= 0 and spawn_index < spawn_points.size():
		return spawn_points[spawn_index].global_position.x < heart.global_position.x
	return spawn_index == 0


func initiate_spawn_timer() -> void:
	spawn_timer = Timer.new()
	add_child(spawn_timer)
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	spawn_timer.wait_time = get_spawn_interval(wave_number)
	spawn_timer.one_shot = spawn_timer_one_shot


func initiate_node_paths() -> void:
	# initiate spawn points
	for path in spawn_points_path:
		var m := get_node_or_null(path)
		if m is Marker2D:
			spawn_points.append(m)

	# initiate enemy container
	enemy_container = get_node_or_null(enemy_container_path)

func _on_spawn_timer_timeout() -> void:
	if n_spawned < n_this_wave:
		spawn_enemy(wave_plan[n_spawned])
		# the rest of a pack follows right away
		var next_is_pack : bool = n_spawned < n_this_wave and wave_plan[n_spawned].get("pack", false)
		spawn_timer.wait_time = pack_spawn_interval if next_is_pack else get_spawn_interval(wave_number)
	# Stop right after the last enemy of the wave. If the timer kept running,
	# a wave killed before the next tick would reset n_spawned and the timer
	# would start spawning the next wave during the break.
	if n_spawned >= n_this_wave:
		spawn_timer.stop()


## Spawns one entry of wave_plan (type and spawn point come from the plan)
func spawn_enemy(entry: Dictionary) -> void:
	var stats := get_enemy_stats(entry["type"])
	n_current += 1
	n_spawned += 1
	if stats == null:
		push_error("EnemySpawner: unknown enemy type %s" % entry["type"])
		_on_enemy_died()
		return
	var enemy := _create_enemy(stats, entry["spawn"])
	# connect death signal (one-shot: an enemy can only count once)
	enemy.enemy_died.connect(_on_enemy_died, CONNECT_ONE_SHOT)


## Instantiates stats' scene at the spawn point with the current wave's health
func _create_enemy(stats: EnemyStats, spawn_index: int) -> BaseEnemy:
	var enemy := stats.scene.instantiate() as BaseEnemy
	# before add_child: the enemy applies its stats in _ready
	enemy.setup(stats, get_enemy_health(stats.max_health, maxi(wave_number, 1)))
	enemy_container.add_child(enemy)
	enemy_container.move_child(enemy, 0)
	enemy.global_position = spawn_points[spawn_index].global_position
	return enemy


## Debug: spawns one enemy outside the wave count (it does not end a wave)
func debug_spawn(stats: EnemyStats, spawn_index: int) -> BaseEnemy:
	return _create_enemy(stats, clampi(spawn_index, 0, spawn_points.size() - 1))


func _on_enemy_died() -> void:
	n_current = max(n_current - 1, 0)
	var n_remaining : int = n_this_wave - n_spawned + n_current
	if wave_in_progress and n_remaining <= 0:
		print("wave complete")
		_wave_complete()


func _wave_complete() -> void:
	wave_in_progress = false
	spawn_timer.stop()
	_start_build_phase()


func _start_build_phase() -> void:
	prepare_next_wave()
	build_phase_started.emit(wave_number + 1, wave_plan)

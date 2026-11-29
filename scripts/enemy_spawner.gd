extends Node2D
## Spawns the enemy waves. Between waves there is a build phase without time
## limit: the next wave is rolled completely at the start of the build phase
## (wave_plan) and only starts when the player presses "Start wave"
## (start_wave()). The wave preview is calculated from exactly this plan, the
## spawner only works through it and does not roll anything while spawning.

const ENEMY_SLIME: String = "slime"
const ENEMY_BIRD: String = "bird"

@export var enemy_scene : PackedScene
@export var bird_scene : PackedScene
@export var bird_spawn_chance : float = 1.0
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
## max_health (slime 16, bird 8). The most sensitive balancing value: together
## with spawn_acceleration it sets the pressure per second.
@export var hp_growth_rate : float = 0.058
## Spawn interval shrinks per wave: interval = base_interval *
## max(spawn_factor_floor, (1 - spawn_acceleration) ^ (wave - 1))
@export var spawn_acceleration : float = 0.05
## Lowest speed-up factor: the base interval never shrinks below this share
## (0.25 = spawns get at most four times faster). Applied to the factor, not
## the interval, so the random spread of the base interval is kept.
@export var spawn_factor_floor : float = 0.25
@export_group("")

# true from start_wave() until every enemy of the wave has been spawned and killed
var wave_in_progress : bool = false
# The next (or running) wave, rolled at the start of the build phase:
# [{ "type": ENEMY_SLIME / ENEMY_BIRD, "spawn": index in spawn_points }, ...]
var wave_plan : Array[Dictionary] = []

signal wave_starting
## The wave is over (or the game just started): the player may build.
## next_wave_plan is the already rolled plan of the coming wave.
signal build_phase_started(next_wave_number: int, next_wave_plan: Array[Dictionary])
signal build_phase_ended


func _ready() -> void:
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
	build_phase_ended.emit()
	wave_starting.emit()
	spawn_timer.start()


## Rolls the complete next wave (enemy types and spawn points) into wave_plan.
func prepare_next_wave() -> void:
	var next_wave : int = wave_number + 1
	var n_enemies : int = roundi(n_base * (1 + enemy_growth_rate) ** (next_wave - 1))
	wave_plan.clear()
	for i in n_enemies:
		var is_bird : bool = bird_scene != null and randf() < bird_spawn_chance
		wave_plan.append({
			"type": ENEMY_BIRD if is_bird else ENEMY_SLIME,
			"spawn": randi_range(0, spawn_points.size() - 1),
		})


## Health of an enemy with base_health (from its scene) in the given wave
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
## { "slime": { "count": 7, "left": true, "right": false }, ... }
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
		spawn_timer.wait_time = get_spawn_interval(wave_number)
	# Stop right after the last enemy of the wave. If the timer kept running,
	# a wave killed before the next tick would reset n_spawned and the timer
	# would start spawning the next wave during the break.
	if n_spawned >= n_this_wave:
		spawn_timer.stop()


## Spawns one entry of wave_plan (type and spawn point come from the plan)
func spawn_enemy(entry: Dictionary) -> void:
	n_current += 1
	n_spawned += 1

	var spawn_index : int = entry["spawn"]
	var enemy: Node2D
	var is_bird : bool = entry["type"] == ENEMY_BIRD and bird_scene != null

	if is_bird:
		enemy = bird_scene.instantiate()
		var from_left := is_left_spawn(spawn_index)
		enemy.left = from_left
		enemy.right = not from_left
	else:
		enemy = enemy_scene.instantiate()

	# before add_child: the enemy reads max_health in _ready
	enemy.max_health = get_enemy_health(enemy.max_health, wave_number)
	enemy_container.add_child(enemy)
	enemy_container.move_child(enemy, 0)
	enemy.global_position = spawn_points[spawn_index].global_position

	# animate spawned enemy (default of animated sprite is "default")
	var animated_sprite := enemy.get_node_or_null("AnimatedSprite2D")
	if animated_sprite is AnimatedSprite2D:
		animated_sprite.play("default")

		# Make the sprite point towards the heart (only for ground enemies)
		# Birds handle their own sprite flipping during ASCENDING state
		if not is_bird:
			var heart = get_node_or_null("%Heart")
			if heart:
				var direction = (heart.global_position - enemy.global_position).normalized()
				animated_sprite.flip_h = direction.x >= 0

	# connect death signal (one-shot: an enemy can only count once)
	enemy.enemy_died.connect(_on_enemy_died, CONNECT_ONE_SHOT)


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

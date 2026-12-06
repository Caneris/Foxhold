"""
Autoload (GameManager) that owns the game state and all scene transitions:
MAIN_MENU -> PLAYING <-> PAUSED, PLAYING -> GAME_OVER -> MAIN_MENU or PLAYING.
From PAUSED the player can also restart or go back to the main menu.

Every round loads a fresh instance of the game scene, so coins, waves, cost
inflation, heart health, buildings, foxlings, enemies, coins on the floor and
the camera are reset without any manual cleanup. Because change_scene_to_file()
replaces the root scene, get_tree().current_scene keeps pointing to main.

DEBUG MODE (for automated test runs, e.g. through the godot_ai MCP server)
Only available in debug builds (editor runs), never in an exported game.
Turn it on in one of two ways:
  1. Command line:  godot --path . -- --debug-mode
  2. Toggle file:   create res://debug_mode.cfg (gitignored). The file may be
     empty or override values, e.g.
         [debug]
         start_coins=500
         time_scale=2.0
     Delete the file to turn the mode off again. Use this when the game is
     started from the editor (project_run cannot pass command line arguments).
While active: the main menu is skipped, the heart cannot die (no game over),
Esc does not pause, waves start on their own after debug_auto_start_delay
seconds, the round starts with debug_start_coins and Engine.time_scale is set
to debug_time_scale. Upgrade card offers pick a random card on their own after
debug_auto_pick_delay seconds (auto_pick_upgrades=false to choose by hand).
A "DEBUG" label in the top left corner lists the upgrade cards taken.
Keys: K kills all enemies, U opens an upgrade card offer at once, E spawns the
next enemy type on the left (Shift+E on the right), V spawns an elite and B a
boss (Shift on the right).
"""

extends Node

enum GameState { MAIN_MENU, PLAYING, PAUSED, GAME_OVER }

signal state_changed(new_state: GameState)

const MAIN_MENU_SCENE: String = "res://scenes/main_menu.tscn"
const GAME_SCENE: String = "res://scenes/main.tscn"

const DEBUG_CMDLINE_FLAG: String = "--debug-mode"
const DEBUG_CONFIG_FILE: String = "res://debug_mode.cfg"

## Upgradable values of the player (see PlayerStats). A fresh copy is made for
## every round so changes at runtime never touch the .tres on disk.
const DEFAULT_PLAYER_STATS: PlayerStats = preload("res://Resources/player_stats.tres")

var state: GameState = GameState.MAIN_MENU
var player_stats: PlayerStats = DEFAULT_PLAYER_STATS.duplicate()

# debug mode (see header). The single flags only matter while debug_mode is on,
# use the is_*/get_* helpers below instead of reading them directly.
var debug_mode: bool = false
var debug_skip_main_menu: bool = true
var debug_disable_game_over: bool = true
var debug_disable_pause_menu: bool = true
var debug_auto_start_waves: bool = true
var debug_auto_start_delay: float = 2.0
var debug_start_coins: int = 9990
var debug_time_scale: float = 1.0
var debug_auto_pick_upgrades: bool = true
var debug_auto_pick_delay: float = 0.5


func _ready() -> void:
	# scene transitions must work while the tree is paused (game over)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_debug_mode()


## Turns the debug mode on if requested by command line or toggle file.
func _init_debug_mode() -> void:
	if not OS.is_debug_build():
		return
	var by_cmdline := DEBUG_CMDLINE_FLAG in OS.get_cmdline_user_args()
	var by_file := FileAccess.file_exists(DEBUG_CONFIG_FILE)
	if not (by_cmdline or by_file):
		return
	debug_mode = true
	if by_file:
		_load_debug_overrides()
	Engine.time_scale = debug_time_scale
	print("[DEBUG MODE] on (cmdline: %s, file: %s)" % [by_cmdline, by_file])
	if debug_skip_main_menu:
		# the main scene is not loaded yet while autoloads run _ready
		_skip_main_menu.call_deferred()


func _load_debug_overrides() -> void:
	var config := ConfigFile.new()
	if config.load(DEBUG_CONFIG_FILE) != OK:
		return # an empty file is fine, keep the defaults
	debug_skip_main_menu = config.get_value("debug", "skip_main_menu", debug_skip_main_menu)
	debug_disable_game_over = config.get_value("debug", "disable_game_over", debug_disable_game_over)
	debug_disable_pause_menu = config.get_value("debug", "disable_pause_menu", debug_disable_pause_menu)
	debug_auto_start_waves = config.get_value("debug", "auto_start_waves", debug_auto_start_waves)
	debug_auto_start_delay = config.get_value("debug", "auto_start_delay", debug_auto_start_delay)
	debug_start_coins = config.get_value("debug", "start_coins", debug_start_coins)
	debug_time_scale = config.get_value("debug", "time_scale", debug_time_scale)
	debug_auto_pick_upgrades = config.get_value("debug", "auto_pick_upgrades", debug_auto_pick_upgrades)
	debug_auto_pick_delay = config.get_value("debug", "auto_pick_delay", debug_auto_pick_delay)


func _skip_main_menu() -> void:
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path == MAIN_MENU_SCENE:
		start_game()


func is_game_over_disabled() -> bool:
	return debug_mode and debug_disable_game_over


func is_pause_menu_disabled() -> bool:
	return debug_mode and debug_disable_pause_menu


## Seconds until the next wave starts on its own, or -1 if the player has to
## press "Start wave" (normal game).
func get_auto_start_delay() -> float:
	if debug_mode and debug_auto_start_waves:
		return maxf(debug_auto_start_delay, 0.0)
	return -1.0


## Seconds until an upgrade offer picks a random card on its own, or -1 if the
## player has to choose (normal game).
func get_auto_pick_delay() -> float:
	if debug_mode and debug_auto_pick_upgrades:
		return maxf(debug_auto_pick_delay, 0.0)
	return -1.0


## Coins at the start of a round (debug override or the scene's default).
func get_start_coins(default_coins: int) -> int:
	return debug_start_coins if debug_mode else default_coins


## Starts a new round. Also used for "Restart" from the game over menu.
func start_game() -> void:
	_change_scene(GAME_SCENE, GameState.PLAYING)


func go_to_main_menu() -> void:
	_change_scene(MAIN_MENU_SCENE, GameState.MAIN_MENU)


## Called by main when the game scene is ready (also when main.tscn is run
## directly from the editor, without going through the main menu).
func notify_game_started() -> void:
	get_tree().paused = false
	player_stats = DEFAULT_PLAYER_STATS.duplicate()
	_set_state(GameState.PLAYING)


## Pauses the running round (Esc). Returns false if the game is not running.
func pause_game() -> bool:
	if state != GameState.PLAYING:
		return false
	get_tree().paused = true
	_set_state(GameState.PAUSED)
	return true


func resume_game() -> void:
	if state != GameState.PAUSED:
		return
	get_tree().paused = false
	_set_state(GameState.PLAYING)


## Freezes the running round. Called by main when the heart is destroyed.
func trigger_game_over() -> void:
	if state == GameState.GAME_OVER or is_game_over_disabled():
		return
	get_tree().paused = true
	_set_state(GameState.GAME_OVER)


func quit_game() -> void:
	get_tree().quit()


func _change_scene(scene_path: String, new_state: GameState) -> void:
	# leaving a run (restart, main menu): log its end while main still exists
	Telemetry.end_run()
	# never carry the game over pause into the next scene
	get_tree().paused = false
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Could not load scene %s (error %d)" % [scene_path, error])
		return
	_set_state(new_state)


func _set_state(new_state: GameState) -> void:
	state = new_state
	state_changed.emit(new_state)

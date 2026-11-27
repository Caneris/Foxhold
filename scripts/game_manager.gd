"""
Autoload (GameManager) that owns the game state and all scene transitions:
MAIN_MENU -> PLAYING <-> PAUSED, PLAYING -> GAME_OVER -> MAIN_MENU or PLAYING.
From PAUSED the player can also restart or go back to the main menu.

Every round loads a fresh instance of the game scene, so coins, waves, cost
inflation, heart health, buildings, foxlings, enemies, coins on the floor and
the camera are reset without any manual cleanup. Because change_scene_to_file()
replaces the root scene, get_tree().current_scene keeps pointing to main.
"""

extends Node

enum GameState { MAIN_MENU, PLAYING, PAUSED, GAME_OVER }

signal state_changed(new_state: GameState)

const MAIN_MENU_SCENE: String = "res://scenes/main_menu.tscn"
const GAME_SCENE: String = "res://scenes/main.tscn"

var state: GameState = GameState.MAIN_MENU


func _ready() -> void:
	# scene transitions must work while the tree is paused (game over)
	process_mode = Node.PROCESS_MODE_ALWAYS


## Starts a new round. Also used for "Restart" from the game over menu.
func start_game() -> void:
	_change_scene(GAME_SCENE, GameState.PLAYING)


func go_to_main_menu() -> void:
	_change_scene(MAIN_MENU_SCENE, GameState.MAIN_MENU)


## Called by main when the game scene is ready (also when main.tscn is run
## directly from the editor, without going through the main menu).
func notify_game_started() -> void:
	get_tree().paused = false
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
	if state == GameState.GAME_OVER:
		return
	get_tree().paused = true
	_set_state(GameState.GAME_OVER)


func quit_game() -> void:
	get_tree().quit()


func _change_scene(scene_path: String, new_state: GameState) -> void:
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

"""
In this script, the main game logic is managed. Structures for the game world, 
such as houses and enemies, are created and managed. 
While house etc are managed created here, foxlings are created in the house.gd script.
However, the main script also listens to signals from the house.gd script to create foxlings
and check whether the player has enough coins to create items.
"""

extends Node

@onready var heart: Area2D = %Heart
@onready var ui_layer: CanvasLayer = $UI_Layer
@onready var ui: Control = $UI_Layer/UI
@onready var game_over_menu: Control = $UI_Layer/GameOverMenu
@onready var pause_menu: Control = $UI_Layer/PauseMenu
@onready var enemy_indicator: Control = $UI_Layer/EnemyIndicator
@onready var ui_coin_count_label: Control = $UI_Layer/UI/CoinCountLabel
@onready var ui_wave_count_label: Control = $UI_Layer/UI/TopRightInfo/WaveCountLabel
@onready var house_container: Node2D = %HouseContainer
@onready var wall_container: Node2D = %WallContainer
@onready var enemy_spawner: Node2D = %EnemySpawner
@onready var game_world: Node2D = %GameWorld
@onready var sub_viewport: SubViewport = %SubViewport
@onready var sub_viewport_container: SubViewportContainer = $SubViewportContainer
@onready var grid_overlay: Node2D = %GridOverlay
@onready var click_charges: ClickCharges = $ClickCharges
@onready var upgrade_manager: UpgradeManager = $UpgradeManager
@onready var upgrade_choice_screen: UpgradeChoiceScreen = $UI_Layer/UpgradeChoiceScreen
# camera defines the playable world bounds (floor_left / floor_right)
@onready var camera: Camera2D = $SubViewportContainer/SubViewport/GameWorld/Camera2D



## Coins at the start of a round (house 30 + first foxling 20 = 50)
@export var start_coins : int = 60
var coin_count : int = 0
var intersect_params : PhysicsPointQueryParameters2D
var n_house : int = 0
var n_wall : int = 0
var house_array : Array[Area2D] = []
var wall_array : Array[Area2D] = []


var building_scenes = {
	"House": preload("res://scenes/house.tscn"),
	"Wall": preload("res://scenes/wall.tscn")
	#"Wall": preload("res://scenes/wall.tscn")
}


# building mode and placement variables
var building_mode: bool = false
var building_preview: Area2D = null  # Changed to Area2D to match house scene root
# moving an existing structure (reuses building_mode & building_preview)
var moving_structure: Area2D = null
var moving_origin_parent: Node = null
var moving_origin_global_pos: Vector2 = Vector2.ZERO
var moving_origin_collision_layer: int = 0
var moving_origin_collision_mask: int = 0
@export var grid_size: int = 64
@export var house_floor_y: float = 233.267
var grid_dots: Array[Sprite2D] = []
# pending cost for an in-progress building preview (refunded on cancel)
var pending_build_cost: int = 0
# overlapping variables
var is_overlapping: bool = false
var overlapping_areas: Array = []
# layers a building preview must not overlap: House (5, incl. Heart) and Wall (6)
const PREVIEW_COLLISION_MASK: int = 16 | 32
# preview colors
@onready var preview_normal_color: Color = Color(1, 1, 1, 0.5)
@onready var preview_error_color: Color = Color(1, 0, 0, 0.5)

# grid dot visuals
@export var grid_dot_color: Color = Color(1, 1, 1, 0.25)
@export var grid_dot_highlight_color: Color = Color(1, 0.7, 0, 0.9)
@export var grid_dot_radius: float = 3.0

# focus variables and constants

enum FocusType { HEART, HOUSE, WALL }
var current_focus_type: FocusType = FocusType.HEART
var focusable_structures: Array = []
var old_focus_index: int = -1
var current_focus_index: int = 0
# var focused_structure: Node = null
var focus_outline_thickness: float = 1.0
var building_type : String = ""

# ui action sections
@onready var heart_action_section: Control = $UI_Layer/UI/BottomPanel/HBoxContainer/ActionSectionBackground/HeartActionSection
@onready var house_action_section: Control = $UI_Layer/UI/BottomPanel/HBoxContainer/ActionSectionBackground/HouseActionSection
@onready var wall_action_section: Control = $UI_Layer/UI/BottomPanel/HBoxContainer/ActionSectionBackground/WallActionSection

# cost data resource (single source: res://Resources/cost_data.tres)
@export var cost_data: CostData
# purchases per item in this round (cost_data key -> count). Prices grow with
# it. Tearing a building down takes its purchases back (see _refund_items).
var purchase_counts: Dictionary = {}

const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")
## Where a click damage number appears, relative to the enemy (above its health bar)
const DAMAGE_NUMBER_OFFSET := Vector2(0, -16)

# build phase: new buildings can only be placed between waves
@export_group("Build phase")
## Heal the heart / repair walls while a wave is running
@export var allow_repair_during_wave: bool = false
## Recruit foxlings while a wave is running
@export var allow_recruit_during_wave: bool = true
## Move houses and walls while a wave is running
@export var allow_move_during_wave: bool = false
@export_group("")
const BUILD_ACTIONS: Array[String] = ["House", "Wall"]
const MOVE_ACTIONS: Array[String] = ["House_Move", "Wall_Move"]
# items whose price PlayerStats.build_cost_mult scales (not heal, click upgrade...)
const BUILD_COST_MULT_ITEMS: Array[String] = ["House", "Wall"]
const REPAIR_ACTIONS: Array[String] = ["Heal", "Wall_Repair"]
# "Click_Upgrade" is in none of these lists: it can always be bought
const RECRUIT_ACTIONS: Array[String] = ["Knight_Foxling", "Worker_Foxling", "Archer_Foxling"]
# counts the build phases (and upgrade offers), so a debug auto start timer of
# an old phase is ignored
var _build_phase_id: int = 0
# an upgrade card offer is open: every action, building and the wave start wait
var upgrade_choice_open: bool = false
var _debug_label: Label

# hold to attack: holding the left mouse button keeps clicking the enemy under
# the cursor. Click charges still limit the hits, it only saves finger work.
# Coins are collected by the sweep (see "Coins"), not by these repeats.
@export_group("Hold to attack")
@export var auto_click_enabled: bool = true
## Seconds between two repeat clicks while the button is held
@export var auto_click_interval: float = 0.12
## Seconds after the press before the first repeat (a single click stays one hit)
@export var auto_click_delay: float = 0.2
@export_group("")
@export_group("Coins")
## During a wave a click on a coin (or the cursor passing over coins while the
## button is held, the sweep) sends it to the heart on an arc. Each coin costs
## a click charge (ClickCharges.item_pickup_costs_charge), the gold is credited
## when it arrives. Coins can only be collected once they have landed. Shortly
## after a wave (end_of_wave_collect_delay) the coins left lying fly to the
## heart on their own.
## Flight time of a near / far coin (scaled by the distance to the heart)
@export var coin_flight_time_min: float = 0.45
@export var coin_flight_time_max: float = 0.6
## Distance (px) from which a coin counts as far
@export var coin_flight_far_distance: float = 300.0
## Height of the arc's control point above the higher of coin and heart (it
## lies straight above the heart, so the coin drops in vertically), near / far
@export var coin_arc_height_min: float = 140.0
@export var coin_arc_height_max: float = 200.0
## Sweep: the way of the cursor since the last physics frame is checked every
## this many px, so fast mouse moves skip no coin
@export var coin_sweep_step: float = 6.0
## Seconds after the last enemy died in which the coins can still be
## collected by hand (with click charges) and by workers at full value (ends
## early once no coin is left). Then the rest flies to the heart at the wave
## end factor, and only when all are in, the wave is over (cards, build phase).
@export var end_of_wave_collect_delay: float = 2.0
## Pause after the last coin of a wave is in the heart before the card offer
## or the build phase shows (time to see the coins land and the "+n" labels;
## should be at least Juice.number_lifetime)
@export var wave_end_reveal_delay: float = 1.0
## Wave end: coins still lying fly to the heart one by one, nearest first,
## every this many seconds (PlayerStats.end_of_wave_coin_factor of their value)
@export var end_of_wave_coin_stagger: float = 0.05
## With many coins the stagger shrinks, so all of them arrive within this time
@export var end_of_wave_collect_max_duration: float = 1.5
@export_group("")
## Physics layer of the enemy click areas
const ENEMY_CLICK_MASK: int = 4
# layer of the coins' PickArea (scenes/coin.tscn), only used for picking
const COIN_PICK_MASK: int = 128
# where the "+n" of collected coins appears, relative to the heart's middle
# (above its health bar, whose top is 45 px above the middle)
const COIN_TEXT_OFFSET := Vector2(0, -58)
# next enemy type of the debug spawn key (E)
var _debug_enemy_index: int = 0
var _debug_tier_index: int = 0
var _auto_click_held: bool = false
# left button held since a press over the game world: collect coins under the
# cursor during a wave (also with auto_click_enabled off)
var _sweep_held: bool = false
var _sweep_last_pos := Vector2.ZERO
# wave end collection: coins on their way, value share, sum so far, credited
var _eow_coins: Array[RigidBody2D] = []
var _eow_factor: float = 1.0
var _eow_sum: float = 0.0
var _eow_credited: int = 0
# seconds left until the build phase collects the lying coins (pauses with the game)
var _eow_delay_left: float = 0.0
# the last enemy died, the wave is not over yet: coin phase (see
# end_of_wave_collect_delay). _wave_end_flying: the rest is flying in.
var _wave_ending: bool = false
var _wave_end_flying: bool = false
# seconds left of wave_end_reveal_delay once every coin is in (< 0 = not yet)
var _wave_end_reveal_left: float = -1.0
# "+n" labels at the heart, shown one after another (Juice.coin_label_*):
# coins arrived but not shown yet, texts waiting (summary), time to the next
var _heart_coins_pending: int = 0
var _heart_text_queue: Array[String] = []
var _heart_text_cooldown: float = 0.0
var _auto_click_timer: float = 0.0
# the "no charge" feedback was shown during this hold (only once per hold)
var _charge_denied_this_hold: bool = false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_update_auto_click_hold(event.is_pressed())
	
	# Add focus switching using input actions (the arrow keys belong to the
	# cards while an upgrade offer is open, and stay locked while placing/moving)
	if upgrade_choice_open or building_mode:
		pass
	elif Input.is_action_just_pressed("ui_left"):
		print("left pressed")
		_cycle_focus_left()
	elif Input.is_action_just_pressed("ui_right"):
		print("right pressed")
		_cycle_focus_right()

	if building_mode and event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			get_viewport().set_input_as_handled()
			_place_building()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			get_viewport().set_input_as_handled()
			_cancel_building()


func _unhandled_input(event: InputEvent) -> void:
	# debug mode: K kills every enemy (speeds up automated test runs)
	if GameManager.debug_mode and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_K:
		_debug_kill_all_enemies()
		return
	# debug mode: E spawns the next enemy type on the left, Shift+E on the right
	if GameManager.debug_mode and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_debug_spawn_next_enemy(1 if event.shift_pressed else 0)
		return
	# debug mode: V spawns an elite, B a boss (left, Shift = right)
	if GameManager.debug_mode and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_V or event.keycode == KEY_B):
		_debug_spawn_tier(event.keycode == KEY_B, 1 if event.shift_pressed else 0)
		return
	# debug mode: U opens an upgrade card offer at once
	if GameManager.debug_mode and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_U:
		if not upgrade_choice_open:
			_open_upgrade_offer()
		return
	if building_mode and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_cancel_building()
		return
	if GameManager.is_pause_menu_disabled():
		return
	# Esc opens the pause menu (closing is handled by the pause menu itself,
	# because main does not receive input while the tree is paused)
	if event.is_action_pressed("pause") and GameManager.pause_game():
		get_viewport().set_input_as_handled()
		pause_menu.open()


func _ready() -> void:
	# also covers running main.tscn directly from the editor
	GameManager.notify_game_started()

	# var vp := get_viewport()
	# vp.physics_object_picking_sort = true
	# vp.physics_object_picking_first_only = true

	grid_overlay.main = self
	enemy_indicator.sub_viewport = sub_viewport
	enemy_indicator.sub_viewport_container = sub_viewport_container
	enemy_indicator.bottom_ui_height = camera.ui_height

	# initialize coin count display
	coin_count = GameManager.get_start_coins(start_coins)
	ui_coin_count_label.text = str(coin_count)
	if GameManager.debug_mode:
		_add_debug_label()

	# roguelite upgrade cards (the player stats were reset for this run above)
	heart.sync_max_health()
	upgrade_choice_screen.get_stacks = upgrade_manager.get_stacks
	upgrade_choice_screen.effects_bar = ui.active_effects_bar
	upgrade_choice_screen.upgrade_chosen.connect(upgrade_manager.choose)
	upgrade_manager.upgrade_applied.connect(_on_upgrade_applied)
	upgrade_manager.offer_finished.connect(_on_upgrade_offer_finished)
	upgrade_manager.effect_added.connect(ui.active_effects_bar.add_effect)
	ui.action_button_pressed.connect(_on_ui_action_pressed)
	GameEvents.enemy_hit.connect(_on_enemy_hit)
	
	# build phase between the waves (the spawner starts in a build phase,
	# deferred, so these connections are in place in time)
	enemy_spawner.build_phase_started.connect(_on_build_phase_started)
	enemy_spawner.build_phase_ended.connect(_on_build_phase_ended)
	ui.start_wave_pressed.connect(_on_start_wave_pressed)

	# click charges (limited click attacks)
	ui.click_charge_display.click_charges = click_charges
	click_charges.charge_denied.connect(ui.click_charge_display.flash_denied)
	click_charges.charge_denied.connect(func() -> void: Sfx.play(&"kp05"))
	
	#intersect_params = PhysicsPointQueryParameters2D.new()
	heart.menu_item_selected.connect(_selected_menu_item)
	heart.coin_in_heart.connect(_coin_entered_heart)
	heart.heart_destroyed.connect(_on_heart_destroyed)

	# game over menu choices are handled by the GameManager (scene changes)
	game_over_menu.main_menu_pressed.connect(GameManager.go_to_main_menu)
	game_over_menu.restart_pressed.connect(GameManager.start_game)
	pause_menu.resume_pressed.connect(_on_pause_resume_pressed)
	pause_menu.restart_pressed.connect(GameManager.start_game)
	pause_menu.main_menu_pressed.connect(GameManager.go_to_main_menu)

	for node in get_tree().get_nodes_in_group("item"):
		print(node.is_in_group("item"))
		node.clicked.connect(_on_item_clicked)

	# setup focus system
	_setup_focus_system()
	_focus_structure_at_index(current_focus_index)

	# connect to enemy spawner wave starting signal
	enemy_spawner.wave_starting.connect(_on_wave_starting)

	_update_all_cost_labels()
	_update_wave_count_label()

	# balancing log of this run (editor runs only, see telemetry.gd)
	Telemetry.start_run(self)


func _process(delta: float) -> void:
	_process_heart_texts(delta)
	if building_mode and building_preview:
		_update_building_preview_position()
		# ensure grid is drawn while in building mode
		grid_overlay.queue_redraw()


func _update_building_preview_position() -> void:
	if not building_preview:
		return
	var mouse_pos = game_world.get_global_mouse_position()
	# snap preview X to grid
	var snapped_x = snap_to_grid(mouse_pos.x)
	# preview must stay inside the world (whole floor, not just the
	# 640 px of the default screen), on a grid point that keeps the
	# full building width on the floor
	var animated_sprite = building_preview.get_node("Sprite2D")
	var current_texture = animated_sprite.sprite_frames.get_frame_texture(animated_sprite.animation, animated_sprite.frame)
	var house_width = current_texture.get_size().x
	var house_scale = animated_sprite.scale.x
	var half_width = house_width * house_scale / 2.0
	var bounds := get_build_bounds()
	var min_x: float = ceil((bounds.x + half_width) / grid_size) * grid_size
	var max_x: float = floor((bounds.y - half_width) / grid_size) * grid_size
	building_preview.position.x = clampf(snapped_x, min_x, max_x)
	_refresh_preview_overlap_state()


func _notification(what: int) -> void:
	# a release outside the window may never arrive: stop holding on focus loss
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_auto_click_held = false
		_sweep_held = false


func _physics_process(delta: float) -> void:
	_process_auto_click(delta)
	_process_coin_sweep()
	if _wave_ending:
		_process_wave_end(delta)
	elif not enemy_spawner.wave_in_progress:
		# build phase: stray coins (debug spawns, dropped by a worker) fly in
		_collect_lying_coins()
	_update_cursor_world_state()


## The wave runs (enemies) or its coin phase is not over yet
func is_wave_active() -> bool:
	return enemy_spawner.wave_in_progress or _wave_ending


## Coin phase after the last enemy: end_of_wave_collect_delay seconds to
## collect by hand (ends early once no coin is left), then wave_completed
## (Interest counts the gold without the rest), the rest flies in at the wave
## end factor, and once every coin is in the wave is over.
func _process_wave_end(delta: float) -> void:
	if not _wave_end_flying:
		_eow_delay_left -= delta
		if _eow_delay_left > 0.0 and _has_pending_coins():
			return
		_eow_delay_left = 0.0
		_wave_end_flying = true
		GameEvents.wave_completed.emit(enemy_spawner.wave_number)
		_collect_lying_coins(true)
	if _wave_end_reveal_left < 0.0:
		# (and every "+n" label shown)
		if not _eow_coins.is_empty() or _has_pending_coins() or _has_heart_texts_pending():
			return
		# every coin is in: a short pause, then the cards / build phase
		_wave_end_reveal_left = wave_end_reveal_delay
	_wave_end_reveal_left -= delta
	if _wave_end_reveal_left <= 0.0:
		_finish_wave()


## Whether a coin is still lying, falling or flying to the heart (coins
## carried by workers do not count, they arrive at full value later)
func _has_pending_coins() -> bool:
	for coin in get_tree().get_nodes_in_group("coin"):
		if _is_coin_free(coin) or (is_instance_valid(coin) and coin.get("is_flying") \
				and not coin.is_queued_for_deletion()):
			return true
	return false


func _exit_tree() -> void:
	CursorManager.set_world_hover(false, false)


## Tells CursorManager what is under the cursor in the game world (enemy or
## grabbable coin = hover, no click charge during a wave = disabled). Runs in
## the physics step because of the space state queries.
func _update_cursor_world_state() -> void:
	if building_mode or upgrade_choice_open \
			or not _is_mouse_over_game_world() or _is_mouse_over_ui(ui_layer):
		CursorManager.set_world_hover(false, false)
		return
	var no_charge: bool = is_wave_active() and click_charges.charges <= 0
	var hover: bool = not no_charge and (_get_enemy_under_mouse() != null or not _get_coins_at(game_world.get_global_mouse_position()).is_empty())
	CursorManager.set_world_hover(hover, no_charge)


## Press / release of the left mouse button (from _input, before the press
## reaches the game world). Only a press over the game world starts a hold.
func _update_auto_click_hold(pressed: bool) -> void:
	if not pressed:
		_auto_click_held = false
		_sweep_held = false
		return
	var over_world := _is_mouse_over_game_world()
	_auto_click_held = auto_click_enabled and over_world
	_auto_click_timer = auto_click_delay
	_charge_denied_this_hold = false
	# (a press that places a building starts no sweep)
	_sweep_held = over_world and not building_mode
	_sweep_last_pos = game_world.get_global_mouse_position()


## Hold to attack: every auto_click_interval seconds the enemy under the cursor
## gets a click. Runs in the physics step (space state queries).
func _process_auto_click(delta: float) -> void:
	if not _auto_click_held:
		return
	# release missed (e.g. outside the window)
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_auto_click_held = false
		return
	_auto_click_timer -= delta
	if _auto_click_timer > 0.0 or not _can_auto_click():
		return
	_auto_click_timer = auto_click_interval
	var enemy: Variant = _get_enemy_under_mouse()
	if enemy:
		enemy.on_clicked()


func _can_auto_click() -> bool:
	return auto_click_enabled and enemy_spawner.wave_in_progress \
		and not building_mode and not upgrade_choice_open \
		and not get_tree().paused and not _is_mouse_over_ui(ui_layer)


## The cursor is over the game world and not over UI (bottom bar, menus, cards).
## Exact while no button is held; during a hold the GUI keeps the hover on the
## control the press started on, see _is_mouse_over_ui.
func _is_mouse_over_game_world() -> bool:
	return get_viewport().gui_get_hovered_control() == sub_viewport_container


## Whether a visible UI control that takes the mouse (stop or pass, like GUI
## picking) lies under the cursor
func _is_mouse_over_ui(node: Node) -> bool:
	for child in node.get_children():
		if child is CanvasItem and not child.visible:
			continue
		if child is Control and child.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				and child.get_global_rect().has_point(child.get_global_mouse_position()):
			return true
		if _is_mouse_over_ui(child):
			return true
	return false


## Topmost living enemy whose click area is under the cursor (same order as
## physics picking with physics_object_picking_sort: z_index, then tree order).
## Returns a BaseEnemy or null.
func _get_enemy_under_mouse() -> Node2D:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = game_world.get_global_mouse_position()
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = ENEMY_CLICK_MASK
	var hits := game_world.get_world_2d().direct_space_state.intersect_point(query, 32)
	var best: Node2D = null
	for hit in hits:
		var enemy: Node2D = _enemy_from_click_collider(hit.collider)
		if enemy == null or enemy.get("is_dead"):
			continue
		if best == null or enemy.z_index > best.z_index \
				or (enemy.z_index == best.z_index and enemy.is_greater_than(best)):
			best = enemy
	return best


## Collectable coins (PickArea with input_pickable) at a world point
func _get_coins_at(point: Vector2) -> Array[RigidBody2D]:
	var coins: Array[RigidBody2D] = []
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = COIN_PICK_MASK
	for hit in game_world.get_world_2d().direct_space_state.intersect_point(query, 8):
		var area := hit.collider as Area2D
		if area and area.input_pickable:
			var coin := area.get_parent() as RigidBody2D
			if coin and not coins.has(coin):
				coins.append(coin)
	return coins


## Sweep: while the button is held, every coin the cursor passes over is
## collected (the way since the last physics frame is sampled every
## coin_sweep_step px). Stops at the first coin without a click charge.
func _process_coin_sweep() -> void:
	if not _sweep_held:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_sweep_held = false
		return
	var to := game_world.get_global_mouse_position()
	var from := _sweep_last_pos
	_sweep_last_pos = to
	if not _can_collect_by_hand() or building_mode or upgrade_choice_open \
			or get_tree().paused or _is_mouse_over_ui(ui_layer):
		return
	var steps := maxi(ceili(from.distance_to(to) / maxf(coin_sweep_step, 1.0)), 1)
	for i in range(1, steps + 1):
		for coin in _get_coins_at(from.lerp(to, float(i) / steps)):
			if not _try_collect_coin(coin):
				return  # no click charge left


## Whether a coin can be collected now: still there, lying in the world (not
## flying, not carried by a worker) and pickable
func _is_coin_collectable(coin: Node) -> bool:
	if not _is_coin_free(coin):
		return false
	var pick := coin.get_node_or_null("PickArea") as Area2D
	return pick != null and pick.input_pickable


## A coin in the world that nobody has: not flying, not carried by a worker
## (it may still be in the air)
func _is_coin_free(coin: Node) -> bool:
	if coin == null or not is_instance_valid(coin) or coin.is_queued_for_deletion() \
			or not coin.is_inside_tree():
		return false
	return not coin.get("is_flying") and not coin.get_parent() is BaseFoxling


## Coins can be collected by hand during a wave and in the short time after it
## (end_of_wave_collect_delay), later they fly to the heart on their own
func _can_collect_by_hand() -> bool:
	return enemy_spawner.wave_in_progress or (_wave_ending and not _wave_end_flying)


## Collects a coin by click or sweep during a wave: uses a click charge, then
## sends it to the heart (in the build phase coins fly there on their own).
## Returns false if it cannot be collected (no charge, gone, already flying).
func _try_collect_coin(coin: RigidBody2D) -> bool:
	if not _can_collect_by_hand() or not _is_coin_collectable(coin):
		return false
	if click_charges.item_pickup_costs_charge and not try_use_click_charge():
		return false
	_send_coin_to_heart(coin)
	return true


## Visible middle of the heart, where collected coins fly to
func _get_coin_target() -> Vector2:
	return heart.animated_sprite.global_position.round()


## Starts the flight of a coin to the heart (pop, sound); credited on arrival
func _send_coin_to_heart(coin: RigidBody2D) -> void:
	coin.collected.connect(_on_coin_arrived, CONNECT_ONE_SHOT)
	_launch_coin(coin)


## Flight of a coin to the heart: time and arc from its distance, pop and
## sound when the arc starts (after delay)
func _launch_coin(coin: RigidBody2D, delay: float = 0.0) -> void:
	var target := _get_coin_target()
	var far := clampf(coin.global_position.distance_to(target) / maxf(coin_flight_far_distance, 1.0), 0.0, 1.0)
	coin.flight_started.connect(func(c: RigidBody2D) -> void:
		Juice.coin_pickup(c.sprite)
		Juice.coin_glitter(c.global_position), CONNECT_ONE_SHOT)
	coin.collect_to(target, lerpf(coin_flight_time_min, coin_flight_time_max, far),
			lerpf(coin_arc_height_min, coin_arc_height_max, far), delay)


## Build phase: every coin lying in the world flies to the heart on its own,
## free, nearest first, staggered. Checked every physics frame of the build
## phase, so coins dropped after the wave ended (the last enemy's coin, a coin
## a worker lets fall when its house is torn down) are collected too. They count end_of_wave_coin_factor of their
## value (read now, the Magnet card changes it). Coins carried by workers are
## delivered as usual at full value.
## all_coins: also coins still in the air (next wave starts now)
func _collect_lying_coins(all_coins: bool = false) -> void:
	var coins: Array[RigidBody2D] = []
	for node in get_tree().get_nodes_in_group("coin"):
		if node is RigidBody2D and (_is_coin_collectable(node) or (all_coins and _is_coin_free(node))):
			coins.append(node)
	if coins.is_empty():
		return
	var target := _get_coin_target()
	coins.sort_custom(func(a: RigidBody2D, b: RigidBody2D) -> bool:
		return a.global_position.distance_squared_to(target) < b.global_position.distance_squared_to(target))
	# a new batch reads the factor now (Magnet card); coins found while one is
	# still flying (dropped a moment later) join it
	if _eow_coins.is_empty():
		_eow_factor = maxf(GameManager.player_stats.end_of_wave_coin_factor, 0.0)
		_eow_sum = 0.0
		_eow_credited = 0
	var stagger := end_of_wave_coin_stagger
	if coins.size() > 1:
		var room := maxf(end_of_wave_collect_max_duration - coin_flight_time_max - Juice.get_coin_hop_time(), 0.0)
		stagger = minf(stagger, room / float(coins.size() - 1))
	for i in coins.size():
		var coin := coins[i]
		_eow_coins.append(coin)
		coin.collected.connect(_on_end_of_wave_coin_arrived, CONNECT_ONE_SHOT)
		_launch_coin(coin, stagger * i)


## A wave end coin reached the heart: whole coins of the running sum are
## credited, the rest is rounded with the last coin (then the summary shows)
func _on_end_of_wave_coin_arrived(coin: Variant) -> void:
	var index := _eow_coins.find(coin)
	if index < 0:
		return
	_eow_coins.remove_at(index)
	if is_instance_valid(coin):
		_eow_sum += coin.value * _eow_factor
		Juice.coin_heart_pulse(heart.animated_sprite)
		Juice.coin_glitter(_get_coin_target(), true)
		if not coin.is_queued_for_deletion():
			coin.queue_free()
	var last := _eow_coins.is_empty()
	var whole: int = roundi(_eow_sum) if last else floori(_eow_sum + 0.0001)
	if whole > _eow_credited:
		update_coin_count(whole - _eow_credited)
		_eow_credited = whole
	if last:
		_show_end_of_wave_summary()


## "+6 (50%)" above the heart: what the coins left lying brought (the pixel
## font has no "½")
func _show_end_of_wave_summary() -> void:
	if _eow_credited <= 0:
		return
	var text := "+%d" % _eow_credited
	if _eow_factor < 1.0:
		text += " (%d%%)" % roundi(_eow_factor * 100.0)
	_heart_text_queue.append(text)


## Credits the wave end coins still on their way at once (next wave starts)
func _finish_end_of_wave_collection() -> void:
	for coin in _eow_coins.duplicate():
		_on_end_of_wave_coin_arrived(coin)
	_eow_coins.clear()


## A collected coin reached the heart: heart pulse, "+value", credit
func _on_coin_arrived(coin: RigidBody2D) -> void:
	if not is_instance_valid(coin) or coin.is_queued_for_deletion():
		return
	Juice.coin_heart_pulse(heart.animated_sprite)
	Juice.coin_glitter(_get_coin_target(), true)
	if Juice.coin_heart_number_enabled and Juice.coin_juice_enabled and Juice.enabled:
		_heart_coins_pending += coin.value
	_coin_entered_heart(coin)


## "+n" labels at the heart one after another: the coins arrived since the
## last label in one, then waiting texts (wave end summary)
func _process_heart_texts(delta: float) -> void:
	_heart_text_cooldown -= delta
	if _heart_text_cooldown > 0.0 or not _has_heart_texts_pending():
		return
	_heart_text_cooldown = Juice.coin_label_interval
	if _heart_coins_pending > 0:
		_spawn_heart_text("+%d" % _heart_coins_pending, Juice.COLOR_YELLOW)
		_heart_coins_pending = 0
	else:
		_spawn_heart_text(_heart_text_queue.pop_front(), Juice.COLOR_YELLOW, Juice.number_pop_strong)


func _has_heart_texts_pending() -> bool:
	return _heart_coins_pending > 0 or not _heart_text_queue.is_empty()


## Small text above the heart (collected coins), rises like the coin labels
func _spawn_heart_text(text: String, color: Color, pop_start: float = Juice.number_pop_effect) -> void:
	var label := Label.new()
	label.text = text
	label.z_index = 50
	game_world.add_child(label)
	label.position = game_world.to_local(heart.animated_sprite.global_position + COIN_TEXT_OFFSET).round()
	Juice.pop_number(label, color, pop_start, Juice.NUMBER_FONT_SIZE,
			Juice.coin_label_rise, Juice.coin_label_lifetime, true)


func _enemy_from_click_collider(collider: Object) -> Node2D:
	# the click area sits under Visual: its owner is the enemy scene's root
	if collider is Area2D:
		var enemy := (collider as Area2D).owner as BaseEnemy
		if enemy and enemy.click_area == collider:
			return enemy
	return null


func _debug_kill_all_enemies() -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.has_method("die"):
			enemy.die()


## Debug: spawns the next type of enemy_pool + boss_pool (cyclic) at spawn
## point 0 (left) or 1 (right). Outside the wave count.
func _debug_spawn_next_enemy(spawn_index: int) -> void:
	var all_stats: Array[EnemyStats] = enemy_spawner.get_all_stats()
	if all_stats.is_empty():
		return
	var stats := all_stats[_debug_enemy_index % all_stats.size()]
	_debug_enemy_index += 1
	enemy_spawner.debug_spawn(stats, spawn_index)
	print("[DEBUG] spawned %s (%s) %s" % [stats.display_name, stats.id, "right" if spawn_index == 1 else "left"])


## Debug: spawns the next elite (boss = false) or boss type (cyclic) at spawn
## point 0 (left) or 1 (right). Outside the wave count.
func _debug_spawn_tier(boss: bool, spawn_index: int) -> void:
	var matching: Array[EnemyStats] = []
	for stats in enemy_spawner.get_all_stats():
		if (boss and stats.is_boss()) or (not boss and stats.is_elite()):
			matching.append(stats)
	if matching.is_empty():
		return
	var stats := matching[_debug_tier_index % matching.size()]
	_debug_tier_index += 1
	enemy_spawner.debug_spawn(stats, spawn_index)
	print("[DEBUG] spawned %s (%s) %s" % [stats.display_name, stats.id, "right" if spawn_index == 1 else "left"])


## Small "DEBUG" hint in the top left corner while the debug mode is active
func _add_debug_label() -> void:
	var label := Label.new()
	label.name = "DebugLabel"
	label.text = "DEBUG"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(1, 0.3, 0.3))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_font_size_override("font_size", 24)
	label.position = Vector2(8, 4)
	$UI_Layer.add_child(label)

	# upgrade cards taken in this run (below the coin and charge display)
	_debug_label = label.duplicate()
	_debug_label.name = "DebugUpgradesLabel"
	_debug_label.text = ""
	_debug_label.add_theme_font_size_override("font_size", 20)
	_debug_label.position = Vector2(8, 220)
	$UI_Layer.add_child(_debug_label)


## Debug label: the upgrade cards taken in this run ("id ×n" per line)
func _update_debug_label() -> void:
	if _debug_label == null:
		return
	_debug_label.text = upgrade_manager.get_taken_summary()


func _on_wave_starting() -> void:
	Sfx.play(&"we01")
	Telemetry.on_wave_started()
	_update_wave_count_label()
	_update_all_cost_labels()


func _on_build_phase_started(_next_wave_number: int, _next_wave_plan: Array[Dictionary]) -> void:
	# the build phase before wave 1 follows no wave
	if enemy_spawner.wave_number <= 0:
		_finish_wave()
		return
	# the last enemy died: first the coin phase (_process_wave_end), the wave
	# is over once every coin is in the heart
	_wave_ending = true
	_wave_end_flying = false
	_wave_end_reveal_left = -1.0
	_eow_delay_left = end_of_wave_collect_delay


## The wave is over (after its coin phase): effect cards already reacted to
## wave_completed, now the card offer or the build phase
func _finish_wave() -> void:
	_wave_ending = false
	_wave_end_flying = false
	_wave_end_reveal_left = -1.0
	_update_wave_count_label()
	_refresh_action_lock()
	# every n-th completed wave the player first takes an upgrade card, the
	# build phase goes on afterwards (_on_upgrade_offer_finished). The build
	# phase before wave 1 has 0 completed waves: never an offer there.
	if upgrade_manager.should_offer(enemy_spawner.wave_number):
		_open_upgrade_offer()
	else:
		_show_build_phase()


## Wave preview of the coming wave and (debug mode) the auto start timer
func _show_build_phase() -> void:
	_build_phase_id += 1
	ui.wave_preview.show_preview(enemy_spawner.wave_number + 1, enemy_spawner.get_wave_tier_summary(), enemy_spawner.wave_plan.size())
	_refresh_action_lock()

	# debug mode: start the next wave on its own after a short break
	var delay := GameManager.get_auto_start_delay()
	if delay >= 0.0:
		ui.wave_preview.set_start_button_text("AUTO START...")
		var phase_id := _build_phase_id
		get_tree().create_timer(delay).timeout.connect(func():
			if phase_id == _build_phase_id:
				_start_next_wave()
		)


## Shows an upgrade card offer. Until a card is taken, all actions and the wave
## start are locked and the wave preview is hidden. Skips the offer if no card
## is left to offer.
func _open_upgrade_offer() -> void:
	if building_mode:
		_cancel_building()
	_build_phase_id += 1  # a running debug auto start timer must not fire
	var choices := upgrade_manager.draw_choices()
	if choices.is_empty():
		upgrade_manager.skip_offer()
		return
	upgrade_choice_open = true
	ui.wave_preview.hide_now()
	_refresh_action_lock()
	upgrade_choice_screen.show_choices(choices)

	# debug mode: take a random card on its own (tests never hang here). The
	# timer pauses with the game, so the pause menu stays usable.
	var delay := GameManager.get_auto_pick_delay()
	if delay >= 0.0:
		var pick : UpgradeData = choices.pick_random()
		get_tree().create_timer(delay, false).timeout.connect(func():
			if upgrade_choice_open and upgrade_choice_screen.visible:
				upgrade_choice_screen.choose(pick)
		)


func _on_upgrade_applied(_upgrade: UpgradeData) -> void:
	heart.sync_max_health()
	ui.active_effects_bar.refresh()
	_update_debug_label()


func _on_upgrade_offer_finished() -> void:
	upgrade_choice_open = false
	if upgrade_choice_screen.visible:
		upgrade_choice_screen.close()
	# build_cost_mult and co. may have changed
	_update_all_cost_labels()
	# (a debug offer can also be opened during a wave)
	if not is_wave_active():
		_show_build_phase()
	_refresh_action_lock()


func _on_build_phase_ended() -> void:
	ui.wave_preview.slide_out()
	_refresh_action_lock()


func _on_start_wave_pressed() -> void:
	# the button is disabled while placing a building, but stay safe
	if building_mode:
		return
	_start_next_wave()


func _start_next_wave() -> void:
	if is_wave_active() or upgrade_choice_open:
		return
	# never keep a half placed building into the wave (refunds the cost)
	if building_mode:
		_cancel_building()
	# stray coins of the build phase (lying or still in the air) are credited now
	_collect_lying_coins(true)
	_finish_end_of_wave_collection()
	enemy_spawner.start_wave()


## Whether a UI action may be used right now. During a wave no new buildings
## can be placed; repairing, recruiting and moving depend on the export switches.
func is_action_allowed(action_type: String) -> bool:
	if upgrade_choice_open:
		return false
	if action_type == "House_Upgrade":
		var focused_house := _get_focused_house()
		if focused_house != null and not can_upgrade_house(focused_house):
			return false
	if not is_wave_active():
		return true
	if action_type in BUILD_ACTIONS:
		return false
	if action_type in MOVE_ACTIONS:
		return allow_move_during_wave
	if action_type in REPAIR_ACTIONS:
		return allow_repair_during_wave
	if action_type in RECRUIT_ACTIONS:
		return allow_recruit_during_wave
	return true


## Re-applies the wave lock to the action buttons (not while placing a building,
## then all buttons are disabled anyway)
func _refresh_action_lock() -> void:
	if not building_mode:
		_set_ui_interactable(true)


func _on_pause_resume_pressed() -> void:
	pause_menu.close()
	GameManager.resume_game()
	# back to the upgrade cards (closing the pause menu released the focus)
	upgrade_choice_screen.focus_first()


func _on_heart_destroyed() -> void:
	Sfx.play(&"he04")
	# not in debug mode with game over off: the heart cannot die there anyway
	if not GameManager.is_game_over_disabled():
		Telemetry.end_run()
	GameManager.trigger_game_over()
	game_over_menu.open(_get_waves_survived(), upgrade_manager.get_effect_stat_lines())


## The current wave only counts as survived once all its enemies are defeated
func _get_waves_survived() -> int:
	if enemy_spawner.wave_in_progress:
		return max(enemy_spawner.wave_number - 1, 0)
	return enemy_spawner.wave_number


## Shows the running wave. Hidden outside a wave: during the build phase the
## wave preview panel already names the coming wave.
func _update_wave_count_label() -> void:
	ui_wave_count_label.text = "WAVE# " + str(enemy_spawner.wave_number)
	ui_wave_count_label.visible = is_wave_active()

## Current price of the next unit of a cost_data item (wave inflation and the
## surcharge for every unit of this item already bought)
func get_item_cost(item_name: String) -> int:
	return _get_cost(item_name, purchase_counts.get(item_name, 0))


## Price of item_name after n_bought purchases, including the run's build
## discount (PlayerStats.build_cost_mult, only for BUILD_COST_MULT_ITEMS)
func _get_cost(item_name: String, n_bought: int) -> int:
	# before the first wave (build phase, wave_number 0) the base costs apply
	var wave : int = maxi(enemy_spawner.wave_number, 1)
	# Fox Factory: the knight price stays at the count frozen when the card was
	# taken. mini, not the frozen count itself: after tearing knights down below
	# it, rebuilding them costs (and refunds) what they cost before.
	var frozen_at : int = GameManager.player_stats.knight_price_frozen_at
	if item_name == "Knight_Foxling" and frozen_at >= 0:
		n_bought = mini(n_bought, frozen_at)
	var cost : int = cost_data.get_cost(item_name, wave, n_bought)
	if item_name in BUILD_COST_MULT_ITEMS:
		cost = ceili(cost * GameManager.player_stats.build_cost_mult)
	return cost


## Counts one purchase of a cost_data item and refreshes all prices
func _register_purchase(item_name: String) -> void:
	purchase_counts[item_name] = purchase_counts.get(item_name, 0) + 1
	_update_all_cost_labels()


## What tearing down these items gives back (without doing it). Every unit is
## refunded at the price it would cost again after the take back, so tearing
## down and rebuilding is always neutral, whichever unit it was.
func get_refund(items: Array[String]) -> int:
	return _refund_items(items, purchase_counts.duplicate())


## Takes these purchases back (purchase counts go down, prices fall again) and
## returns the refund. The caller adds the coins.
func _take_back_purchases(items: Array[String]) -> int:
	var refund := _refund_items(items, purchase_counts)
	_update_all_cost_labels()
	return refund


func _refund_items(items: Array[String], counts: Dictionary) -> int:
	var refund : int = 0
	for item_name in items:
		var n : int = maxi(counts.get(item_name, 0) - 1, 0)
		counts[item_name] = n
		refund += _get_cost(item_name, n)
	return refund


func _apply_costs() -> void:
	# update heart costs
	heart.menu_item_costs[0] = get_item_cost("House")
	heart.menu_item_costs[2] = get_item_cost("Wall")
	heart.menu_item_costs[3] = get_item_cost("Heal")
	heart.menu_item_costs[4] = get_item_cost("Click_Upgrade")

	for house in house_array:
		house.update_costs()
	for wall in wall_array:
		wall.update_costs()

func _update_all_cost_labels() -> void:
	_apply_costs()
	_update_heart_cost_labels()
	_update_house_cost_labels()
	_update_wall_cost_labels()
	# refunds shown on the destroy buttons change with every purchase
	update_focused_house_labels()
	update_focused_wall_labels()


func _update_heart_cost_labels() -> void:
	print("Updating heart cost labels")
	# Update heart action section cost labels
	var house_cost = heart.menu_item_costs[0]
	var wall_cost = heart.menu_item_costs[2]
	var heal_cost = heart.menu_item_costs[3]

	ui.build_house_cost_label.text = str(house_cost)
	ui.build_wall_cost_label.text = str(wall_cost)
	ui.heal_heart_cost_label.text = str(heal_cost)
	ui.click_upgrade_cost_label.text = str(heart.menu_item_costs[4])
	ui.update_click_upgrade_info()


func _update_house_cost_labels() -> void:
	if house_array.is_empty():
		return
	
	var upgrade_cost = house_array[0].menu_item_costs[0]
	var knight_cost = house_array[0].menu_item_costs[1]
	var worker_cost = house_array[0].menu_item_costs[2]
	var archer_cost = house_array[0].menu_item_costs[5]

	# Assuming you have Label nodes for each cost in the UI
	var upgrade_cost_label: Label = ui.upgrade_house_cost_label
	var knight_cost_label: Label = ui.recruit_knight_cost_label

	upgrade_cost_label.text = str(upgrade_cost)
	knight_cost_label.text = str(knight_cost)
	ui.recruit_worker_cost_label.text = str(worker_cost)
	ui.recruit_archer_cost_label.text = str(archer_cost)


func _update_wall_cost_labels() -> void:
	if wall_array.is_empty():
		return

	# the upgrade price is the same for all walls; only MAX depends on the
	# wall, so show the focused one
	var wall = _get_focused_wall()
	if wall == null:
		wall = wall_array[0]
	var repair_cost = wall.menu_item_costs[2]

	# Assuming you have Label nodes for each cost in the UI
	var upgrade_cost_label: Label = ui.upgrade_wall_cost_label
	var repair_cost_label: Label = ui.repair_wall_cost_label

	upgrade_cost_label.text = "MAX" if wall.is_max_level() else str(wall.menu_item_costs[0])
	# the destroy label shows the refund (update_focused_wall_labels)
	repair_cost_label.text = str(repair_cost)


## The focused wall, or null if no wall has the focus
func _get_focused_wall() -> Area2D:
	if current_focus_type != FocusType.WALL:
		return null
	if current_focus_index < 0 or current_focus_index >= focusable_structures.size():
		return null
	var wall = focusable_structures[current_focus_index]
	if not is_instance_valid(wall) or wall.is_queued_for_deletion() or not wall.is_in_group("walls"):
		return null
	return wall


## The focused house, or null if no house has the focus
func _get_focused_house() -> Area2D:
	if current_focus_type != FocusType.HOUSE:
		return null
	if current_focus_index < 0 or current_focus_index >= focusable_structures.size():
		return null
	var house = focusable_structures[current_focus_index]
	if not is_instance_valid(house) or house.is_queued_for_deletion() or not house.is_in_group("house"):
		return null
	return house


## World-space collision rectangle of a focusable structure (Heart, House, Wall)
func get_structure_world_rect(structure: Area2D) -> Rect2:
	var shape_node := structure.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null or not (shape_node.shape is RectangleShape2D):
		return Rect2(structure.global_position, Vector2.ZERO)
	var size := (shape_node.shape as RectangleShape2D).size * shape_node.global_scale.abs()
	return Rect2(shape_node.global_position - size * 0.5, size)


## All other placed structures whose collision rect touches or overlaps candidate_rect
func get_overlapping_structures(candidate_rect: Rect2, exclude: Area2D = null) -> Array[Area2D]:
	var result: Array[Area2D] = []
	for node in get_tree().get_nodes_in_group("focusable_structures"):
		if not (node is Area2D) or node == exclude:
			continue
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if candidate_rect.intersects(get_structure_world_rect(node), true):
			result.append(node)
	return result


## Whether house can be upgraded without growing into another structure (or outside the floor)
func can_upgrade_house(house: Area2D) -> bool:
	if house == null or not is_instance_valid(house) or house.is_queued_for_deletion():
		return false
	if not house.has_method("will_grow_on_upgrade") or not house.will_grow_on_upgrade():
		return true
	var target_rect: Rect2 = house.get_next_upgrade_world_rect()
	var bounds := get_build_bounds()
	if target_rect.position.x < bounds.x or target_rect.end.x > bounds.y:
		return false
	return get_overlapping_structures(target_rect, house).is_empty()


func _refresh_preview_overlap_state() -> void:
	if not building_preview:
		_reset_preview_overlap_state()
		return
	overlapping_areas = get_overlapping_structures(get_structure_world_rect(building_preview), building_preview)
	_update_preview_overlap_state()


func _update_preview_overlap_state() -> void:
	is_overlapping = not overlapping_areas.is_empty()
	if building_preview:
		# Tint the root only (the sprite stays white): previously the sprite got
		# the half-transparent colors on top of the root's, ending at 25% alpha
		building_preview.modulate = preview_error_color if is_overlapping else preview_normal_color


func _reset_preview_overlap_state() -> void:
	overlapping_areas.clear()
	is_overlapping = false


# func _draw() -> void:
# 	# Only draw grid dots during building mode
# 	if not building_mode:
# 		return

# 	var vp := get_viewport_rect()
# 	var start_x := 0
# 	var end_x := int(vp.size.x)

# 	# draw regular dots along the floor row
# 	for x in range(start_x, end_x + 1, grid_size):
# 		draw_circle(Vector2(x, house_floor_y), grid_dot_radius, grid_dot_color)

# 	# highlight the snapped position under the preview (if present)
# 	if building_preview:
# 		var local_x := building_preview.position.x
# 		var highlight_pos := Vector2(local_x, house_floor_y)
# 		draw_circle(highlight_pos, grid_dot_radius * 1.8, grid_dot_highlight_color)


## Left and right x limits (GameWorld coordinates) for placing buildings
func get_build_bounds() -> Vector2:
	if camera and "floor_left" in camera:
		return Vector2(camera.floor_left, camera.floor_right)
	return Vector2(0.0, sub_viewport.size.x)


func snap_to_grid(x_pos: float) -> float:
	return round(x_pos / grid_size) * grid_size


func _create_building_preview():
	# Clear state of a previous preview (it was kept after cancel/placement, so a
	# preview cancelled while red made every following placement fail)
	_reset_preview_overlap_state()
	moving_structure = null
	building_preview = building_scenes[building_type].instantiate()
	# Mask 16 only saw houses and the heart, walls could be placed on walls/houses
	building_preview.collision_mask = PREVIEW_COLLISION_MASK
	building_preview.collision_layer = 0
	# building_preview.modulate.a = 0.5  # Make it semi-transparent
	building_preview.modulate = preview_normal_color
	game_world.add_child(building_preview)
	building_preview.position.y = house_floor_y
	if building_preview.has_method("set_placing"):
		building_preview.set_placing(true) # show the workers' work area on houses
	# Disable UI so buttons cannot be clicked while preview is active
	_set_ui_interactable(false)
	_update_building_preview_position()
	grid_overlay.queue_redraw()


func _start_moving_structure(structure: Area2D, type: String) -> void:
	if building_mode or not is_instance_valid(structure):
		return
	_reset_preview_overlap_state()
	moving_structure = structure
	moving_origin_parent = structure.get_parent()
	moving_origin_global_pos = structure.global_position
	moving_origin_collision_layer = structure.collision_layer
	moving_origin_collision_mask = structure.collision_mask

	structure.set_focused(false)
	if structure.has_method("set_placing"):
		structure.set_placing(true)
	structure.reparent(game_world, true)
	structure.position.y = house_floor_y

	building_mode = true
	building_type = type
	pending_build_cost = 0
	building_preview = structure
	building_preview.collision_layer = 0
	building_preview.collision_mask = PREVIEW_COLLISION_MASK
	building_preview.modulate = preview_normal_color

	_set_ui_interactable(false)
	_update_building_preview_position()
	grid_overlay.queue_redraw()


func _place_building() -> void:
	if not building_preview:
		return
	var is_moving := moving_structure != null
	var action_to_check := ("House_Move" if building_type == "House" else "Wall_Move") if is_moving else building_type
	if not is_action_allowed(action_to_check):
		_cancel_building()
		return

	_refresh_preview_overlap_state()
	if is_overlapping:
		print("Cannot place building here, overlapping with another structure.")
		Sfx.play(&"ui05")
		return

	var placed_structure := building_preview
	var final_global_position = placed_structure.global_position

	# reset modulate to solid
	placed_structure.modulate = Color(1, 1, 1, 1)  # Make it solid
	placed_structure.get_node("Sprite2D").modulate = Color(1, 1, 1, 1)
	if placed_structure.has_method("set_placing"):
		placed_structure.set_placing(false)

	if is_moving:
		placed_structure.reparent(moving_origin_parent, true)
		placed_structure.global_position = final_global_position
		placed_structure.collision_layer = moving_origin_collision_layer
		placed_structure.collision_mask = moving_origin_collision_mask
		if building_type == "House" and placed_structure.has_method("update_foxling_homes"):
			placed_structure.update_foxling_homes()
		moving_structure = null
		moving_origin_parent = null
		building_preview = null
		building_mode = false
		grid_overlay.queue_redraw()  # Clear the grid
		_reset_preview_overlap_state()
		_setup_focus_system()
		var moved_index := focusable_structures.find(placed_structure)
		if moved_index >= 0:
			_focus_structure_at_index(moved_index)
		_set_ui_interactable(true)
		return

	if building_type == "House":
		placed_structure.house_id = n_house
		house_array.append(placed_structure)
		placed_structure.menu_item_selected.connect(_selected_house_menu_item)
		# Reparent while keeping global transform so it doesn't jump/disappear
		placed_structure.reparent(house_container, true)
		placed_structure.global_position = final_global_position
		placed_structure.collision_layer = 16 # to not collide with enemies
		placed_structure.collision_mask = 17
		placed_structure.game_world = %GameWorld
		n_house += 1
	elif building_type == "Wall":
		placed_structure.wall_id = n_wall
		wall_array.append(placed_structure)
		placed_structure.menu_item_selected.connect(_selected_wall_menu_item)
		# For walls and other structures, just reparent to wall container
		placed_structure.reparent(wall_container, true)
		placed_structure.global_position = final_global_position
		placed_structure.collision_layer = 32 # to not collide with enemies
		placed_structure.collision_mask = 4
		n_wall += 1

	# get animatedsprite2d node from building preview
	var bp_animated_sprite : AnimatedSprite2D = placed_structure.get_node("Sprite2D")
	bp_animated_sprite.play("default")
	Juice.squash_building(bp_animated_sprite)
	Juice.build_dust(bp_animated_sprite)
	if building_type == "House":
		Sfx.play(&"ba01")
	elif building_type == "Wall":
		Sfx.play(&"ba04")

	# the purchase counts once the building is placed (cancel refunds it)
	building_preview = null
	_register_purchase(building_type)
	building_mode = false
	grid_overlay.queue_redraw()  # Clear the grid
	# Re-enable UI after placement
	_set_ui_interactable(true)
	_setup_focus_system()
	pending_build_cost = 0
	_reset_preview_overlap_state()


func _cancel_building() -> void:
	if moving_structure != null:
		var restored := moving_structure
		restored.modulate = Color(1, 1, 1, 1)
		restored.get_node("Sprite2D").modulate = Color(1, 1, 1, 1)
		if restored.has_method("set_placing"):
			restored.set_placing(false)
		restored.reparent(moving_origin_parent, true)
		restored.global_position = moving_origin_global_pos
		restored.collision_layer = moving_origin_collision_layer
		restored.collision_mask = moving_origin_collision_mask
		moving_structure = null
		moving_origin_parent = null
		building_preview = null
		_reset_preview_overlap_state()
		building_mode = false
		grid_overlay.queue_redraw()  # Clear the grid
		var idx := focusable_structures.find(restored)
		if idx >= 0:
			_focus_structure_at_index(idx)
		_set_ui_interactable(true)
		return

	if building_preview:
		building_preview.queue_free()
		building_preview = null
	_reset_preview_overlap_state()
	building_mode = false
	grid_overlay.queue_redraw()  # Clear the grid
	# Re-enable UI after cancel
	_set_ui_interactable(true)
	# refund coins
	if pending_build_cost > 0:
		update_coin_count(pending_build_cost, true)
		pending_build_cost = 0


func _on_ui_action_pressed(action_type: String) -> void:
	print("Main received action: " + action_type)
	# Ignore UI actions while placing a building
	if building_mode:
		print("Ignoring UI action while in building mode")
		return
	if not is_action_allowed(action_type):
		print("Action not allowed during a wave: " + action_type)
		return
	if current_focus_index >= 0 and current_focus_index < focusable_structures.size():
		var focused_structure = focusable_structures[current_focus_index]
		focused_structure.handle_ui_action(action_type)


func _cycle_focus_left() -> void:
	current_focus_index = (current_focus_index - 1 + focusable_structures.size()) % focusable_structures.size()
	_focus_structure_at_index(current_focus_index)


func _cycle_focus_right() -> void:
	current_focus_index = (current_focus_index + 1) % focusable_structures.size()
	_focus_structure_at_index(current_focus_index)


func _setup_focus_system() -> void:
	# Get all focusable structures and sort by x position
	var structures := get_tree().get_nodes_in_group("focusable_structures")
	structures.sort_custom(func(a, b): return a.global_position.x < b.global_position.x)

	# Store for cycling
	focusable_structures = structures

	# Find heart index and loop through structures to assign indices
	for i in range(focusable_structures.size()):

		focusable_structures[i].structure_index = i

		if focusable_structures[i].is_in_group("heart"):
			current_focus_index = i

	# print("Found %d focusable structures, heart at index %d" % [focusable_structures.size(), current_focus_index])


func set_focus(focus_type: FocusType, structure_id: int = -1) -> void:

	# Set all structures to unfocused
	for structure in focusable_structures:
		structure.set_focused(false)

	# store old focus index
	old_focus_index = current_focus_index
	current_focus_type = focus_type
	current_focus_index = structure_id

	# # Hide outline on previously focused structure
	# if old_focus_index >= 0 and old_focus_index < focusable_structures.size():
	# 	focusable_structures[old_focus_index].hide_outline()

	# Show outline on newly focused structure
	if current_focus_index >= 0 and current_focus_index < focusable_structures.size():
		focusable_structures[current_focus_index].set_focused(true)

	_update_ui_visibility()


func _focus_structure_at_index(index: int) -> void:
	var structure = focusable_structures[index]

	if structure.is_in_group("heart"):
		set_focus(FocusType.HEART, index)
	elif structure.is_in_group("house"):
		set_focus(FocusType.HOUSE, index)
	elif structure.is_in_group("wall"):
		set_focus(FocusType.WALL, index)    # when you add walls


func _update_ui_visibility() -> void:

	if current_focus_type == FocusType.WALL:
		update_focused_wall_labels()
	elif current_focus_type == FocusType.HOUSE:
		update_focused_house_labels()

	heart_action_section.visible = (current_focus_type == FocusType.HEART)
	house_action_section.visible = (current_focus_type == FocusType.HOUSE)
	wall_action_section.visible = (current_focus_type == FocusType.WALL)
	_refresh_action_lock()

## is_refund: coins given back (cancelled building, torn down structure), the
## telemetry counts them as less gold spent instead of gold earned
func update_coin_count(amount: int, is_refund: bool = false) -> void:
	Telemetry.record_gold(amount, is_refund)
	coin_count += amount
	ui_coin_count_label.text = str(coin_count)
	# only gold that comes in (not refunds, purchases or thieves)
	if amount > 0 and not is_refund:
		Juice.coin_punch(amount, ui_coin_count_label, ui.coin_icon)

## A thief enemy takes up to amount coins (never below 0). Returns the coins taken.
func steal_coins(amount: int) -> int:
	var stolen := clampi(amount, 0, coin_count)
	if stolen > 0:
		update_coin_count(-stolen)
	return stolen

## Click hits show their damage above the enemy
func _on_enemy_hit(enemy: Node, amount: float, source: StringName) -> void:
	if source != &"click" or not enemy is Node2D:
		return
	var number : Label = DAMAGE_NUMBER_SCRIPT.new()
	number.amount = amount
	# enemy_hit is emitted after the damage is applied: health 0 = killing click
	if enemy.has_method("get_health") and enemy.get_health() <= 0.0:
		number.color = Juice.COLOR_RED
		number.pop_start = Juice.number_pop_kill
	elif enemy.has_method("get_max_health") and amount >= Juice.strong_hit_fraction * enemy.get_max_health():
		number.color = Juice.COLOR_ORANGE
		number.pop_start = Juice.number_pop_strong
	# critical click: big font, the colour still tells normal / strong / kill
	if enemy.get("last_hit_was_crit"):
		number.font_size = Juice.NUMBER_FONT_SIZE_CRIT
		number.pop_start = Juice.number_pop_crit
	var at: Vector2 = enemy.get_hit_point() if enemy.has_method("get_hit_point") else enemy.global_position
	number.position = game_world.to_local(at + DAMAGE_NUMBER_OFFSET)
	game_world.add_child(number)
	# the killing click gets the death burst instead (BaseEnemy.die)
	if not (enemy.has_method("get_health") and enemy.get_health() <= 0.0):
		Juice.click_sparks(enemy, bool(enemy.get("last_hit_was_crit")))


## Called by enemies before they take click damage. Uses one click charge,
## returns false if none is left (the click then does no damage).
## While the button is held, the "no charge" feedback shows at most once.
func try_use_click_charge() -> bool:
	var holding := _auto_click_held or _sweep_held
	if holding and _charge_denied_this_hold and click_charges.charges <= 0:
		return false
	var used := click_charges.try_use()
	if not used and holding:
		_charge_denied_this_hold = true
	return used


## A click on a coin collects it (it flies to the heart on its own)
func _on_item_clicked(item: RigidBody2D) -> void:
	_try_collect_coin(item)

## Collected coins arriving, coins rolling into the heart and coins delivered
## by worker foxlings
func _coin_entered_heart(coin: RigidBody2D) -> void:
	# a coin may only count once (e.g. it touches the heart again this frame)
	if coin.is_queued_for_deletion():
		return
	update_coin_count(coin.value if "value" in coin else 1)
	coin.queue_free()

func _selected_menu_item(cost : int, menu_item_type : String) -> void:
	print("item signal reached main: " + str(cost) + " coins and " + str(menu_item_type) + " type!")
	if cost > coin_count:
		print("Not enough coins!")
		Sfx.play(&"ui05")
	else:
		_create_item(cost, menu_item_type)


func _selected_house_menu_item(house_id: int, cost: int, menu_item_type: String) -> void:
	print("House " + str(house_id) + " selected item: " + str(menu_item_type) + " with cost: " + str(cost))
	if cost > coin_count:
		print("Not enough coins!")
		Sfx.play(&"ui05")
	else:
		_create_house_item(house_id, cost, menu_item_type)

func _selected_wall_menu_item(wall_id: int, cost: int, menu_item_type: String) -> void:
	print("Wall " + str(wall_id) + " selected item: " + str(menu_item_type) + " with cost: " + str(cost))
	
	# Destroying and moving cost nothing.
	if menu_item_type != "Wall_Destroy" and menu_item_type != "Wall_Move" and cost > coin_count:
		print("Not enough coins!")
		Sfx.play(&"ui05")
		return

	match menu_item_type:
		"Wall_Move":
			_start_moving_structure(wall_array[wall_id], "Wall")
		"Wall_Upgrade":
			var wall = wall_array[wall_id]
			if wall.is_max_level():
				print("Wall is already at max level!")
				return
			update_coin_count(-cost)
			wall.upgrade_wall()
			_register_purchase("Upgrade_Wall")
		"Wall_Destroy":
			var wall = wall_array[wall_id]
			# a damaged wall gives back less (no free repair by rebuilding);
			# its upgrades are refunded in full, like those of a house
			var health_ratio : float = wall.get_health_ratio()
			var refund : int = int(health_ratio * _take_back_purchases(wall.get_refund_items()))
			refund += _take_back_purchases(wall.get_upgrade_refund_items())
			update_coin_count(refund, true)
			wall.destroy()
			wall_array.erase(wall)
			n_wall -= 1

			for i in range(wall_array.size()):
				wall_array[i].wall_id = i

			call_deferred("_setup_focus_system")
			call_deferred("_focus_heart_after_setup")
		"Wall_Repair":
			var wall = wall_array[wall_id]
			if wall.health_bar.value >= wall.max_health:
				print("Wall is already at full health!")
				return
			update_coin_count(-cost)
			wall.repair_wall()
			call_deferred("update_focused_wall_labels")


func update_focused_wall_labels():
	if current_focus_type != FocusType.WALL:
		return

	if current_focus_index < 0 or current_focus_index >= focusable_structures.size():
		return
	var wall = focusable_structures[current_focus_index]
	if not is_instance_valid(wall) or wall.is_queued_for_deletion() or not wall.has_method("get_refund_items"):
		return
	var refund = int(wall.get_health_ratio() * get_refund(wall.get_refund_items())) \
			+ get_refund(wall.get_upgrade_refund_items())

	ui.set_refund_label(ui.destroy_wall_cost_label, refund)
	_update_wall_cost_labels()


func update_focused_house_labels():
	if current_focus_type != FocusType.HOUSE:
		return
	if current_focus_index < 0 or current_focus_index >= focusable_structures.size():
		return
	var house = focusable_structures[current_focus_index]
	if not is_instance_valid(house) or house.is_queued_for_deletion() or not house.has_method("get_refund_items"):
		return
	var refund = get_refund(house.get_refund_items())
	ui.set_refund_label(ui.destroy_house_cost_label, refund)
	ui.set_house_upgrade_blocked(not can_upgrade_house(house), house.menu_item_costs[0])
	if house.has_method("get_foxling_counts"):
		ui.set_house_foxling_counts(house.get_foxling_counts())
	_refresh_action_lock()


func _focus_heart_after_setup() -> void:
	var heart_index = focusable_structures.find(heart)
	set_focus(FocusType.HEART, heart_index)


func _create_item(cost: int, type: String) -> void:
	# print("main: A " + str(type) + " will be created!")
	
	match type:
		"House":
			# if try_create_house():
			# 	_setup_focus_system()
			# 	update_coin_count(-cost)
			if coin_count >= cost:
				building_mode = true
				building_type = "House"
				update_coin_count(-cost)
				pending_build_cost = cost
				_create_building_preview()
		"Wall":
			if coin_count >= cost:
				building_mode = true
				building_type = "Wall"
				update_coin_count(-cost)
				pending_build_cost = cost
				_create_building_preview()
		"Heal":
			if coin_count < cost:
				Sfx.play(&"ui05")
				return
			if heart.health_bar.value >= heart.max_health:
				print("Heart is already at full health!")
				return
			heart.heal_heart()
			update_coin_count(-cost)
		"Click_Upgrade":
			if coin_count < cost:
				Sfx.play(&"ui05")
				return
			update_coin_count(-cost)
			GameManager.player_stats.click_damage += 1
			_register_purchase("Click_Upgrade")


func _create_house_item(house_id : int, cost: int, type: String) -> void:
	# print("main: A " + str(type) + " will be created for house " + str(house_id) + "!")
	var house : Area2D = house_array[house_id]
	match type:
		"House_Upgrade":
			if not can_upgrade_house(house):
				print("Cannot upgrade house: not enough space!")
				Sfx.play(&"ui05")
				return
			if coin_count >= cost:
				update_coin_count(-cost)
				# Call the house's upgrade function
				house._upgrade_house()
				_register_purchase("House_Upgrade")
			else:
				print("Not enough coins to upgrade house!")
				Sfx.play(&"ui05")
		"House_Move":
			_start_moving_structure(house, "House")
		"Knight_Foxling", "Worker_Foxling", "Archer_Foxling":
			if coin_count >= cost and house.n_foxlings < house.max_foxlings:
				update_coin_count(-cost)
				house._spawn_foxling(type)
				_register_purchase(type)
			else:
				print("Not enough coins or max foxlings reached!")
				Sfx.play(&"ui05")
		"House_Destroy":
			# house, its upgrades and its foxlings
			var refund : int = _take_back_purchases(house.get_refund_items())
			update_coin_count(refund, true)
			house.destroy()
			house_array.erase(house)
			n_house -= 1
			for i in range(house_array.size()):
				house_array[i].house_id = i
			call_deferred("_setup_focus_system")
			call_deferred("_focus_heart_after_setup")


# func try_create_house() -> bool:
# 	if n_house >= house_positions.size():
# 		return false # no spots left

# 	var house : Area2D = building_scenes["House"].instantiate()
# 	house_container.add_child(house)
# 	house.house_id = n_house
# 	house_array.append(house)
# 	# connect house menu item selected signal to main script
# 	house.menu_item_selected.connect(_selected_house_menu_item)
# 	house.global_position = house_positions[n_house].global_position
# 	n_house += 1
# 	return true

# Helper: recursively enable/disable interactive UI controls (buttons/etc.)
func _set_ui_interactable(enabled: bool) -> void:
	# start from the main UI control so we affect only UI elements
	_set_ui_node_interactable(ui, enabled)
	# actions locked during a wave stay disabled
	if enabled:
		ui.apply_action_lock(is_action_allowed)

func _set_ui_node_interactable(node: Node, enabled: bool) -> void:
	if node is Button:
		node.disabled = not enabled
	elif node is BaseButton: # cover other button types
		node.disabled = not enabled
	# recurse into child controls
	if node is Control:
		for child in node.get_children():
			_set_ui_node_interactable(child, enabled)

extends PanelContainer
class_name WavePreview
## Build phase panel: shows roughly what the next wave brings and holds the
## "Start wave" button.
##
## The exact size of the wave is shown, but per enemy type only 1-3 symbols
## (depending on the type's share of the wave) and the side(s) it comes from.
## The thresholds are never explained to the player, who should get a feeling
## for them over time. So they must stay the same during a run: only change
## them here, for balancing.

signal start_wave_pressed

## Share of the wave from which a type gets 2 symbols (inclusive)
const SHARE_FOR_TWO_SYMBOLS: float = 0.2
## Share of the wave above which a type gets 3 symbols (exclusive)
const SHARE_FOR_THREE_SYMBOLS: float = 0.5
## Order of the rows (types missing in the wave are not shown)
const TYPE_ORDER: Array[String] = ["slime", "bird"]

## Icon per enemy type ("slime", "bird", ... as in EnemySpawner)
@export var type_icons: Dictionary = {}
@export var icon_size: float = 48.0
@export var arrow_font_size: int = 40
## Seconds the panel takes to slide in from above / out to the top
@export var slide_duration: float = 0.35

## y of the panel when it is in, from the scene (top of the screen)
var _rest_y: float
var _slide_tween: Tween

@onready var title_label: Label = %TitleLabel
@onready var rows: VBoxContainer = %Rows
@onready var start_wave_button: Button = %StartWaveButton


func _ready() -> void:
	_rest_y = position.y
	hide()
	start_wave_button.pressed.connect(start_wave_pressed.emit)


## Number of symbols for a type with the given share (0..1) of the wave
static func get_symbol_count(share: float) -> int:
	if share <= 0.0:
		return 0
	if share > SHARE_FOR_THREE_SYMBOLS:
		return 3
	if share >= SHARE_FOR_TWO_SYMBOLS:
		return 2
	return 1


## summary: EnemySpawner.get_wave_plan_summary() of the coming wave
func show_preview(wave_number: int, summary: Dictionary, total_enemies: int) -> void:
	title_label.text = "WAVE %d - %d %s" % [wave_number, total_enemies, "ENEMY" if total_enemies == 1 else "ENEMIES"]

	# remove at once: several calls in one frame must not stack up rows
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()

	for type in TYPE_ORDER:
		if not summary.has(type) or total_enemies <= 0:
			continue
		var info: Dictionary = summary[type]
		var share: float = float(info["count"]) / float(total_enemies)
		var symbols := get_symbol_count(share)
		if symbols > 0:
			rows.add_child(_create_row(type, symbols, info["left"], info["right"]))
	# shrink back if the last wave had more rows (a Control never shrinks
	# itself). Only the height: the width stays centred as set in the scene.
	(func(): size.y = 0.0).call_deferred()
	slide_in()


## Slides the panel down into view (from above the screen if it was hidden
## or on its way out)
func slide_in() -> void:
	var was_in := visible and not _is_sliding_out()
	_kill_slide()
	if was_in:
		position.y = _rest_y
		return
	if not visible:
		position.y = _get_hidden_y()
	show()
	_slide_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_slide_tween.tween_property(self, "position:y", _rest_y, slide_duration)


## Slides the panel up out of view, then hides it (frees the middle of the
## screen during a wave)
func slide_out() -> void:
	if not visible or _is_sliding_out():
		return
	_kill_slide()
	_slide_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_slide_tween.tween_property(self, "position:y", _get_hidden_y(), slide_duration)
	_slide_tween.tween_callback(hide)
	_slide_tween.set_meta("out", true)


## Hides the panel at once (e.g. for an upgrade card offer)
func hide_now() -> void:
	_kill_slide()
	hide()


func _is_sliding_out() -> bool:
	return _slide_tween != null and _slide_tween.is_running() and _slide_tween.has_meta("out")


func _kill_slide() -> void:
	if _slide_tween:
		_slide_tween.kill()
	_slide_tween = null


## Fully above the top edge of the screen
func _get_hidden_y() -> float:
	return -maxf(size.y, get_combined_minimum_size().y) - 20.0


func set_start_button_text(text: String) -> void:
	start_wave_button.text = text


## One row: [<] icon icon icon [>], arrows only for the sides the type comes
## from (unused arrows stay as invisible placeholders so the rows line up).
func _create_row(type: String, symbols: int, from_left: bool, from_right: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	row.add_child(_create_arrow("<", from_left))
	var icon_box := HBoxContainer.new()
	icon_box.alignment = BoxContainer.ALIGNMENT_CENTER
	icon_box.custom_minimum_size.x = icon_size * 3 + 8
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in symbols:
		var icon := TextureRect.new()
		icon.texture = type_icons.get(type)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(icon_size, icon_size)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_box.add_child(icon)
	row.add_child(icon_box)
	row.add_child(_create_arrow(">", from_right))
	return row


func _create_arrow(text: String, used: bool) -> Label:
	var arrow := Label.new()
	arrow.text = text
	arrow.add_theme_font_size_override("font_size", arrow_font_size)
	arrow.custom_minimum_size.x = arrow_font_size
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# keep the space so all rows line up
	arrow.modulate.a = 1.0 if used else 0.0
	return arrow

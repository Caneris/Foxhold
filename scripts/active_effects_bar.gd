class_name ActiveEffectsBar
extends HBoxContainer
## Small row of the effect cards taken in this run (bottom left of the high-res
## UI): title and stack count per card. A tile lights up whenever its effect
## triggers (at most every FLASH_INTERVAL seconds, so it doesn't flicker).

const FLASH_INTERVAL: float = 0.2
const TILE_SIZE := Vector2(120, 44)
const TILE_BG := Color(0.2, 0.12, 0.08, 0.85)
const TEXT_COLOR := Color(1.0, 0.94, 0.82)

## UpgradeEffect -> tile (PanelContainer)
var _tiles: Dictionary = {}
## UpgradeEffect -> Time.get_ticks_msec() of the last flash
var _last_flash: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)


## Called by main when an effect card is taken for the first time
func add_effect(effect: UpgradeEffect) -> void:
	if _tiles.has(effect):
		return
	var tile := _create_tile(effect)
	add_child(tile)
	_tiles[effect] = tile
	effect.triggered.connect(_on_effect_triggered)
	refresh()


## Updates the stack counts (after every card taken)
func refresh() -> void:
	for effect in _tiles:
		if is_instance_valid(effect):
			var label: Label = _tiles[effect].get_meta("stacks_label")
			label.text = "×%d" % effect.stacks
			label.visible = effect.stacks > 1


func _create_tile(effect: UpgradeEffect) -> PanelContainer:
	var rarity_color: Color = UpgradeChoiceScreen.RARITY_COLORS.get(
		effect.upgrade.rarity if effect.upgrade else UpgradeData.Rarity.COMMON, Color.WHITE)
	var style := StyleBoxFlat.new()
	style.bg_color = TILE_BG
	style.border_color = rarity_color
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(3)

	var tile := PanelContainer.new()
	tile.custom_minimum_size = TILE_SIZE
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	tile.add_child(box)

	var title := _make_label(effect.upgrade.title if effect.upgrade else String(effect.name), 14)
	box.add_child(title)
	var stacks := _make_label("", 14)
	stacks.add_theme_color_override("font_color", rarity_color.lightened(0.3))
	box.add_child(stacks)
	tile.set_meta("stacks_label", stacks)
	# scale around the center when flashing
	tile.resized.connect(func(): tile.pivot_offset = tile.size / 2.0)
	return tile


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	return label


func _on_effect_triggered(effect: UpgradeEffect) -> void:
	var tile: PanelContainer = _tiles.get(effect)
	if tile == null:
		return
	var now := Time.get_ticks_msec()
	if now - _last_flash.get(effect, -100000) < FLASH_INTERVAL * 1000.0:
		return
	_last_flash[effect] = now
	var tween := tile.create_tween()
	tween.tween_property(tile, "modulate", Color(2.0, 1.8, 1.2), 0.06)
	tween.parallel().tween_property(tile, "scale", Vector2(1.12, 1.12), 0.06)
	tween.tween_property(tile, "modulate", Color.WHITE, 0.14)
	tween.parallel().tween_property(tile, "scale", Vector2.ONE, 0.14)

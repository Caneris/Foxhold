class_name ActiveEffectsBar
extends HBoxContainer
## Row of the effect cards taken in this run (bottom left of the high-res UI):
## one wooden chip per card with its title and stack count, the card's
## description as tooltip. A chip lights up whenever its effect triggers (at
## most every FLASH_INTERVAL seconds, so it doesn't flicker).
##
## Look: theme type variations "EffectChip" (wood fill, dark "frame") and
## "EffectChipLabel" in ui_theme.tres. Only the rarity line inside the frame
## is drawn here, in the card's rarity colour.

const FLASH_INTERVAL: float = 0.2
const TILE_MIN_HEIGHT: float = 60.0
## One pixel of the 5x UI art
const ART_PIXEL: float = 5.0

## UpgradeEffect -> tile (PanelContainer)
var _tiles: Dictionary = {}
## UpgradeEffect -> Time.get_ticks_msec() of the last flash
var _last_flash: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 10)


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

	var tile := PanelContainer.new()
	tile.theme_type_variation = &"EffectChip"
	tile.custom_minimum_size.y = TILE_MIN_HEIGHT
	# PASS: shows the tooltip, clicks still go through
	tile.mouse_filter = Control.MOUSE_FILTER_PASS
	tile.tooltip_text = effect.upgrade.description if effect.upgrade else ""
	tile.draw.connect(_draw_tile_frame.bind(tile, _make_rarity_style(rarity_color)))

	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	tile.add_child(box)

	box.add_child(_make_label(effect.upgrade.title if effect.upgrade else String(effect.name)))
	var stacks := _make_label("")
	stacks.add_theme_color_override("font_color", rarity_color.lightened(0.3))
	box.add_child(stacks)
	tile.set_meta("stacks_label", stacks)
	# scale around the center when flashing
	tile.resized.connect(func(): tile.pivot_offset = tile.size / 2.0)
	return tile


## Rarity coloured line, one art pixel wide, inside the dark wood frame
func _make_rarity_style(rarity_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = rarity_color
	style.set_border_width_all(int(ART_PIXEL))
	style.anti_aliasing = false
	return style


## Drawn over the wood fill, below the labels
func _draw_tile_frame(tile: PanelContainer, rarity_style: StyleBoxFlat) -> void:
	var rect := Rect2(Vector2.ZERO, tile.size)
	tile.draw_style_box(tile.get_theme_stylebox("frame"), rect)
	tile.draw_style_box(rarity_style, rect.grow(-ART_PIXEL))


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"EffectChipLabel"
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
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

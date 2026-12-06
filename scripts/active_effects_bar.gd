class_name ActiveEffectsBar
extends HFlowContainer
## Rows of the effect cards taken in this run (top right of the high-res UI,
## wrapping to a new row when full):
## one wooden tile per card with the card's icon and its stack count. Hovering
## a tile shows a label below it with title, stacks and description. A tile
## lights up whenever its effect triggers (at most every FLASH_INTERVAL
## seconds, so it doesn't flicker).
##
## Look: theme type variations "EffectChip" (wood fill, dark "frame") for the
## tiles, "TooltipPanel" / "TooltipLabel" for the hover label (ui_theme.tres).
## Only the rarity line inside the frame is drawn here, in the card's rarity
## colour. Icons: UpgradeData.icon (16x16 pixel art, shown at ICON_SCALE).

const FLASH_INTERVAL: float = 0.2
## One pixel of the 5x UI art
const ART_PIXEL: float = 5.0
const ICON_SCALE: float = 3.0
const ICON_SIZE: float = 16.0 * ICON_SCALE
## Padding between the rarity line and the icon
const TILE_PADDING: float = 8.0
const HOVER_WIDTH: float = 440.0
## Gap between a tile and its hover label
const HOVER_GAP: float = 8.0
## Keeps the hover label away from the window edges
const SCREEN_MARGIN: float = 16.0

## UpgradeEffect -> tile (PanelContainer)
var _tiles: Dictionary = {}
## UpgradeEffect -> Time.get_ticks_msec() of the last flash
var _last_flash: Dictionary = {}
## UpgradeEffect -> stacks at the last refresh (a raised stack punches its tile)
var _shown_stacks: Dictionary = {}
## Punch of a tile that appears or gets a stack (Juice.ui_punch)
const PUNCH_SCALE: float = 1.3
const PUNCH_DURATION: float = 0.2
const PUNCH_FLASH := Color(2.0, 1.8, 1.2)

var _hover_panel: PanelContainer
var _hover_title: Label
var _hover_text: Label
## Effect whose hover label is shown (null = hidden)
var _hovered: UpgradeEffect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = FlowContainer.ALIGNMENT_END
	last_wrap_alignment = FlowContainer.LAST_WRAP_ALIGNMENT_END
	add_theme_constant_override("h_separation", 10)
	add_theme_constant_override("v_separation", 10)
	_create_hover_panel()


## Called by main when an effect card is taken for the first time
func add_effect(effect: UpgradeEffect) -> void:
	if _tiles.has(effect):
		return
	var tile := _create_tile(effect)
	add_child(tile)
	# square tile: the chip's own margins are made for text (the theme's
	# stylebox is only reachable once the tile is in the tree)
	var panel_style: StyleBox = tile.get_theme_stylebox("panel").duplicate()
	panel_style.set_content_margin_all(ART_PIXEL * 2.0 + TILE_PADDING)
	tile.add_theme_stylebox_override("panel", panel_style)
	_tiles[effect] = tile
	effect.triggered.connect(_on_effect_triggered)
	refresh()
	Juice.ui_punch(tile, PUNCH_SCALE, PUNCH_DURATION, PUNCH_FLASH)


## Updates the stack counts (after every card taken)
func refresh() -> void:
	for effect in _tiles:
		if is_instance_valid(effect):
			var label: Label = _tiles[effect].get_meta("stacks_label")
			label.text = "×%d" % effect.stacks
			label.visible = effect.stacks > 1
			if _shown_stacks.has(effect) and effect.stacks > _shown_stacks[effect]:
				Juice.ui_punch(_tiles[effect], PUNCH_SCALE, PUNCH_DURATION, PUNCH_FLASH)
			_shown_stacks[effect] = effect.stacks
	if _hovered:
		_show_hover(_hovered)


func _create_tile(effect: UpgradeEffect) -> PanelContainer:
	var rarity_color := _get_rarity_color(effect)

	var tile := PanelContainer.new()
	tile.theme_type_variation = &"EffectChip"
	# PASS: hover works, the cursor counts as over the UI, clicks go through
	tile.mouse_filter = Control.MOUSE_FILTER_PASS
	tile.mouse_entered.connect(_show_hover.bind(effect))
	tile.mouse_exited.connect(_on_tile_mouse_exited.bind(effect))
	tile.draw.connect(_draw_tile_frame.bind(tile, _make_rarity_style(rarity_color)))

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(holder)

	var icon_texture: Texture2D = effect.upgrade.icon if effect.upgrade else null
	if icon_texture:
		var icon := TextureRect.new()
		icon.texture = icon_texture
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.add_child(icon)
	else:
		# card without icon: its initials
		var initials := _make_label(_get_initials(_get_title(effect)))
		initials.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.add_child(initials)

	# stack count in the bottom right corner, over the icon
	var stacks := _make_label("")
	stacks.add_theme_color_override("font_color", rarity_color.lightened(0.3))
	stacks.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stacks.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	stacks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stacks.offset_right = TILE_PADDING * 0.5
	stacks.offset_bottom = TILE_PADDING * 0.75
	holder.add_child(stacks)
	tile.set_meta("stacks_label", stacks)

	# scale around the center when flashing
	tile.pivot_offset_ratio = Vector2(0.5, 0.5)
	return tile


## Global rect a chosen card flies to: the tile of this card if it was taken
## before, else where its new tile will appear (the bar is right aligned, a new
## tile comes last: right end of the last row)
func get_drop_target(upgrade: UpgradeData) -> Rect2:
	var last_tile: Control = null
	for effect in _tiles:
		if not is_instance_valid(effect):
			continue
		var tile: Control = _tiles[effect]
		if effect.upgrade == upgrade or (effect.upgrade and effect.upgrade.id == upgrade.id):
			return tile.get_global_rect()
		if last_tile == null or tile.get_index() > last_tile.get_index():
			last_tile = tile
	var tile_size := Vector2.ONE * (ICON_SIZE + 2.0 * (ART_PIXEL * 2.0 + TILE_PADDING))
	var bar_rect := get_global_rect()
	var top := last_tile.get_global_rect().position.y if last_tile else bar_rect.position.y
	return Rect2(Vector2(bar_rect.end.x - tile_size.x, top), tile_size)


## Rarity coloured line, one art pixel wide, inside the dark wood frame
func _make_rarity_style(rarity_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = rarity_color
	style.set_border_width_all(int(ART_PIXEL))
	style.anti_aliasing = false
	return style


## Drawn over the wood fill, below the icon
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


# --- hover label ---

func _create_hover_panel() -> void:
	_hover_panel = PanelContainer.new()
	_hover_panel.theme_type_variation = &"TooltipPanel"
	# not laid out by this container, never takes the mouse
	_hover_panel.top_level = true
	_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_panel.z_index = 10
	_hover_panel.visible = false

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	_hover_panel.add_child(box)

	_hover_title = _make_hover_label()
	box.add_child(_hover_title)
	_hover_text = _make_hover_label()
	_hover_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hover_text.custom_minimum_size.x = HOVER_WIDTH
	box.add_child(_hover_text)
	add_child(_hover_panel)


func _make_hover_label() -> Label:
	var label := Label.new()
	label.theme_type_variation = &"TooltipLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _show_hover(effect: UpgradeEffect) -> void:
	var tile: PanelContainer = _tiles.get(effect)
	if tile == null or not is_instance_valid(effect):
		return
	_hovered = effect
	var title := _get_title(effect)
	if effect.stacks > 1:
		title += "  ×%d" % effect.stacks
	_hover_title.text = title
	_hover_title.add_theme_color_override("font_color", _get_rarity_color(effect).lightened(0.3))
	_hover_text.text = effect.upgrade.description if effect.upgrade else ""
	_hover_panel.visible = true
	# shrink to the new text, then place below the whole bar (so it covers no
	# tile of a second row), right edge aligned with the tile
	_hover_panel.reset_size()
	var tile_rect := tile.get_global_rect()
	var view_size := get_viewport_rect().size
	var pos := Vector2(tile_rect.end.x - _hover_panel.size.x, get_global_rect().end.y + HOVER_GAP)
	pos.x = clampf(pos.x, SCREEN_MARGIN, view_size.x - _hover_panel.size.x - SCREEN_MARGIN)
	pos.y = minf(pos.y, view_size.y - _hover_panel.size.y - SCREEN_MARGIN)
	_hover_panel.global_position = pos


func _on_tile_mouse_exited(effect: UpgradeEffect) -> void:
	if _hovered == effect:
		_hovered = null
		_hover_panel.visible = false


# --- helpers ---

func _get_title(effect: UpgradeEffect) -> String:
	return effect.upgrade.title if effect.upgrade else String(effect.name)


func _get_rarity_color(effect: UpgradeEffect) -> Color:
	return UpgradeChoiceScreen.RARITY_COLORS.get(
		effect.upgrade.rarity if effect.upgrade else UpgradeData.Rarity.COMMON, Color.WHITE)


## "Thorn Heart" -> "TH"
static func _get_initials(title: String) -> String:
	var initials := ""
	for word in title.split(" ", false):
		initials += word.left(1).to_upper()
	return initials.left(2)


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

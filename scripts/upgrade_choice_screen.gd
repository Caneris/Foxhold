class_name UpgradeChoiceScreen
extends Control
## Overlay with the upgrade cards of one offer (see UpgradeManager). The player
## takes exactly one card (mouse, keyboard or controller). Blocks clicks on the
## game behind it. Pausable: while the pause menu is open it waits, main gives
## it the focus back afterwards (focus_first).

signal upgrade_chosen(upgrade: UpgradeData)

const RARITY_COLORS := {
	UpgradeData.Rarity.COMMON: Color(0.62, 0.62, 0.62),
	UpgradeData.Rarity.RARE: Color(0.3, 0.55, 1.0),
	UpgradeData.Rarity.EPIC: Color(0.72, 0.36, 1.0),
}
const CARD_SIZE := Vector2(340, 440)
const CARD_BG := Color(0.2, 0.12, 0.08)
const CARD_BG_FOCUS := Color(0.3, 0.19, 0.12)
const TEXT_COLOR := Color(1.0, 0.94, 0.82)
## Scale of the focused / hovered card
const FOCUS_SCALE := 1.05
## Brightness of the cards while they are still locked (see input_lock_time)
const LOCKED_MODULATE := Color(0.6, 0.6, 0.6)

## Seconds after opening in which card presses are ignored: the offer often
## opens while the player is still clicking enemies, a click meant for the last
## enemy must not take a card. Real time (time scale and pause don't matter).
@export var input_lock_time : float = 0.6

@onready var card_row: HBoxContainer = %CardRow

## Shows "taken/max" on a card, set by main: Callable(upgrade) -> int
var get_stacks: Callable = func(_upgrade): return 0
var _cards: Array[Button] = []
var _chosen: bool = false
# Time.get_ticks_msec() from which card presses count
var _unlock_msec: int = 0


func _ready() -> void:
	add_to_group("menu") # Juice: no hitstop while a menu is visible
	hide()


## Opens the screen with these cards, the first one gets the focus
func show_choices(upgrades: Array[UpgradeData]) -> void:
	for card in _cards:
		card.queue_free()
	_cards.clear()
	_chosen = false
	_unlock_msec = Time.get_ticks_msec() + roundi(input_lock_time * 1000.0)

	for upgrade in upgrades:
		var card := _create_card(upgrade)
		card_row.add_child(card)
		_cards.append(card)
	MenuFocus.link_horizontal(_cards)

	show()
	# appear: fade in, cards grow a little one after the other
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.2)
	for i in _cards.size():
		var card := _cards[i]
		card.scale = Vector2(0.85, 0.85)
		var card_tween := card.create_tween()
		card_tween.tween_interval(0.05 * i)
		card_tween.tween_property(card, "scale", Vector2.ONE, 0.2) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# focus after the first card grew in (else the two scale tweens fight)
	tween.tween_callback(focus_first)

	# locked cards are dimmed, they light up when presses count
	var lock_tween := create_tween()
	for card in _cards:
		card.modulate = LOCKED_MODULATE
		lock_tween.parallel().tween_property(card, "modulate", Color.WHITE, 0.15) \
				.set_delay(maxf(input_lock_time - 0.15, 0.0))


## Focuses the first card (also after the pause menu was closed)
func focus_first() -> void:
	if visible and not _cards.is_empty():
		_cards[0].grab_focus()


func close() -> void:
	hide()
	get_viewport().gui_release_focus()


func _create_card(upgrade: UpgradeData) -> Button:
	var rarity_color : Color = RARITY_COLORS.get(upgrade.rarity, Color.WHITE)
	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("normal", _make_style(rarity_color, CARD_BG, 6))
	card.add_theme_stylebox_override("hover", _make_style(rarity_color, CARD_BG_FOCUS, 6))
	card.add_theme_stylebox_override("pressed", _make_style(rarity_color.lightened(0.3), CARD_BG_FOCUS, 8))
	card.add_theme_stylebox_override("focus", _make_style(rarity_color.lightened(0.4), Color.TRANSPARENT, 8))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	card.add_child(margin)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var rarity_label := _make_label(UpgradeData.get_rarity_name(upgrade.rarity), 22)
	rarity_label.add_theme_color_override("font_color", rarity_color)
	box.add_child(rarity_label)

	if upgrade.icon:
		var icon := TextureRect.new()
		icon.texture = upgrade.icon
		icon.custom_minimum_size = Vector2(0, 96)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon)

	box.add_child(_make_label(upgrade.title, 34))
	var description := _make_label(upgrade.description, 24)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(description)

	var stacks : int = get_stacks.call(upgrade)
	var stack_text := "Taken: %d/%d" % [stacks, upgrade.max_stacks] if upgrade.max_stacks > 0 \
			else "Taken: %d" % stacks
	var stack_label := _make_label(stack_text, 22)
	stack_label.modulate = Color(1, 1, 1, 0.7)
	box.add_child(stack_label)

	# hover/focus feedback: grow a little around the center
	card.resized.connect(func(): card.pivot_offset = card.size / 2.0)
	card.focus_entered.connect(_scale_card.bind(card, FOCUS_SCALE))
	card.focus_exited.connect(_scale_card.bind(card, 1.0))
	card.pressed.connect(_on_card_pressed.bind(upgrade))
	return card


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	# the theme's label color is dark (made for the wooden panels)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	return label


func _make_style(border: Color, background: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(10)
	return style


func _scale_card(card: Button, target: float) -> void:
	if not is_instance_valid(card):
		return
	var tween := card.create_tween()
	tween.tween_property(card, "scale", Vector2(target, target), 0.1)


## Mouse, keyboard or controller press on a card: ignored while the screen is
## still locked (see input_lock_time)
func _on_card_pressed(upgrade: UpgradeData) -> void:
	if is_input_locked():
		return
	choose(upgrade)


func is_input_locked() -> bool:
	return Time.get_ticks_msec() < _unlock_msec


## Takes this card (a card press, or the debug auto pick)
func choose(upgrade: UpgradeData) -> void:
	# exactly one card per offer (a second click during the close is ignored)
	if _chosen:
		return
	_chosen = true
	close()
	upgrade_chosen.emit(upgrade)

extends Label
## Small damage number that floats up from a hit and fades out (main.gd shows
## one for every click hit). Created in code: preload this script and call new().

const FONT: FontFile = preload("res://fonts/Minecraft.ttf")
## Pixels it rises over its lifetime
@export var rise: float = 12.0
## Seconds until it has faded out
@export var lifetime: float = 0.5

var amount: float = 0.0
## Shown instead of the amount (e.g. "BLOCK")
var text_override: String = ""


func _ready() -> void:
	# whole numbers without ".0" (click damage is a float because of multipliers)
	if not text_override.is_empty():
		text = text_override
	else:
		text = str(int(amount)) if is_equal_approx(amount, roundf(amount)) else "%.1f" % amount
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 10
	add_theme_font_override("font", FONT)
	add_theme_font_size_override("font_size", 8)
	add_theme_color_override("font_color", Color(1, 0.95, 0.4))
	add_theme_color_override("font_outline_color", Color.BLACK)
	add_theme_constant_override("outline_size", 2)
	# centred on the hit position
	reset_size()
	position -= size / 2.0

	var tween := create_tween().set_parallel()
	tween.tween_property(self, "position:y", position.y - rise, lifetime) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 0.0, lifetime).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)

class_name DamageNumber
extends Label
## Small, quickly fading number in the game world (damage of effect cards).

const FONT_SIZE: int = 8
const RISE: float = 10.0
const DURATION: float = 0.6


static func spawn(parent: Node, at: Vector2, amount: float, color: Color) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var label := DamageNumber.new()
	label.text = str(snappedf(amount, 0.1)).trim_suffix(".0")
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 50
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 2)
	parent.add_child(label)
	label.global_position = at + Vector2(randf_range(-6.0, 2.0), -16.0)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y - RISE, DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(label.queue_free)

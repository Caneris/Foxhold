extends Control
class_name ClickChargeDisplay
## Shows the click charges as paws: filled = ready, the next one grows while it
## recharges. Flashes red and shakes when a click had no charge left.

@export var paw_radius: float = 18.0
@export var paw_spacing: float = 48.0
@export var full_color: Color = Color(0.9647059, 0.62352943, 0.8901961, 1)
@export var empty_color: Color = Color(0.45, 0.33, 0.4, 1)
@export var outline_color: Color = Color(0, 0, 0, 1)
@export var outline_width: float = 3.0
@export var denied_color: Color = Color(1, 0.25, 0.25, 1)

## Set by main
var click_charges: ClickCharges

var _base_position: Vector2
var _denied_tween: Tween

# toe offsets (in paw radii) relative to the paw's center
const TOES: Array[Vector2] = [Vector2(-0.62, -0.42), Vector2(-0.22, -0.78), Vector2(0.22, -0.78), Vector2(0.62, -0.42)]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base_position = position


func _process(_delta: float) -> void:
	if click_charges:
		var width := paw_radius * 2.0 + paw_spacing * maxf(click_charges.get_max_charges() - 1, 0) + outline_width * 2.0
		custom_minimum_size = Vector2(width, paw_radius * 2.4 + outline_width * 2.0)
		queue_redraw()


func _draw() -> void:
	if not click_charges:
		return
	var maximum := click_charges.get_max_charges()
	var charges := click_charges.charges
	for i in maximum:
		var center := Vector2(outline_width + paw_radius + i * paw_spacing, outline_width + paw_radius * 1.3)
		_draw_paw(center, paw_radius + outline_width, outline_color)
		_draw_paw(center, paw_radius, empty_color)
		if i < charges:
			_draw_paw(center, paw_radius, full_color)
		elif i == charges:
			# the charge that is refilling grows from the middle
			var ratio := click_charges.get_recharge_ratio()
			if ratio > 0.0:
				var partial := full_color
				partial.a = 0.6
				_draw_paw(center, paw_radius * ratio, partial)


## Paw = big pad + 4 toes. radius is the size of the paw (pad ~ 0.55 radius)
func _draw_paw(center: Vector2, radius: float, color: Color) -> void:
	var extra := maxf(radius - paw_radius, 0.0) # outline: grow every part by the same amount
	var layout_size := minf(radius, paw_radius) # scale of the layout
	draw_circle(center + Vector2(0, 0.3 * layout_size), 0.55 * layout_size + extra, color)
	for toe in TOES:
		draw_circle(center + toe * layout_size, 0.24 * layout_size + extra, color)


## Feedback for a click without a charge
func flash_denied() -> void:
	if _denied_tween:
		_denied_tween.kill()
	position = _base_position
	modulate = denied_color
	_denied_tween = create_tween()
	_denied_tween.tween_property(self, "position:x", _base_position.x + 8, 0.04)
	_denied_tween.tween_property(self, "position:x", _base_position.x - 8, 0.06)
	_denied_tween.tween_property(self, "position:x", _base_position.x, 0.04)
	_denied_tween.tween_property(self, "modulate", Color.WHITE, 0.2)

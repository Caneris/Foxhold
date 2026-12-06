extends Node2D
class_name WorkAreaDisplay
## Half transparent band on the floor that shows the work area of the workers
## of a house (house x ± house.get_work_radius()). Child of the house,
## whose origin is on the floor. Shown while the house is focused and while a
## house is being placed. Redraws on its own when the radius changes (upgrades).

@export var fill_color: Color = Color(1.0, 0.85, 0.2, 0.18)
@export var edge_color: Color = Color(1.0, 0.85, 0.2, 0.7)
## Height of the band above the floor
@export var band_height: float = 24.0
@export var edge_width: float = 2.0

var _drawn_radius: float = -1.0


func _process(_delta: float) -> void:
	if visible and _get_radius() != _drawn_radius:
		queue_redraw()


## Radius of the parent house (tree house bonus), else the global one
func _get_radius() -> float:
	var house := get_parent()
	if house and house.has_method("get_work_radius"):
		return house.get_work_radius()
	return WorkerFoxling.get_work_radius()


func _draw() -> void:
	var r: float = _get_radius()
	_drawn_radius = r
	if r <= 0.0:
		return
	draw_rect(Rect2(-r, -band_height, 2.0 * r, band_height), fill_color)
	# floor line and the two borders
	draw_line(Vector2(-r, 0.0), Vector2(r, 0.0), edge_color, edge_width)
	draw_line(Vector2(-r, -band_height), Vector2(-r, 0.0), edge_color, edge_width)
	draw_line(Vector2(r, -band_height), Vector2(r, 0.0), edge_color, edge_width)

"""
Draws a red arrow at the edge of the screen for every enemy (groups "enemy"
and "birds") that is outside the camera view, e.g. while zoomed in. The arrow
slides along the edge with the enemy and points towards it.

Lives in the high-res UI_Layer; main assigns the SubViewport references.
"""

extends Control

## distance of the arrow tip from the screen edge (UI pixels)
@export var edge_margin: float = 48.0
@export var arrow_size: float = 34.0
@export var arrow_color: Color = Color(0.9, 0.1, 0.1, 0.95)
@export var outline_color: Color = Color(0, 0, 0, 1)
@export var outline_width: float = 4.0
## height of the bottom HUD panel in SubViewport pixels (same as the camera's ui_height)
@export var bottom_ui_height: float = 81.0

var sub_viewport: SubViewport
var sub_viewport_container: SubViewportContainer

# arrow tip position and direction for every off-screen enemy, rebuilt each frame
var _arrows: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	_arrows.clear()
	if not sub_viewport or not sub_viewport_container:
		return

	var container_rect := sub_viewport_container.get_global_rect()
	var world_to_ui_scale := container_rect.size / Vector2(sub_viewport.size)
	# visible area of the game world in UI coordinates (without the bottom HUD)
	var view_rect := container_rect
	view_rect.size.y -= bottom_ui_height * world_to_ui_scale.y
	var arrow_area := view_rect.grow(-edge_margin)

	var canvas_transform := sub_viewport.get_canvas_transform()
	var seen: Dictionary = {}
	for group in ["enemy", "birds"]:
		for enemy in get_tree().get_nodes_in_group(group):
			if seen.has(enemy) or not is_instance_valid(enemy) or enemy.get("is_dead"):
				continue
			seen[enemy] = true
			if not (enemy is Node2D):
				continue
			var enemy_ui_pos: Vector2 = container_rect.position + (canvas_transform * enemy.global_position) * world_to_ui_scale
			if view_rect.has_point(enemy_ui_pos):
				continue
			var tip := enemy_ui_pos.clamp(arrow_area.position, arrow_area.end)
			var direction := (enemy_ui_pos - tip).normalized()
			_arrows.append({"tip": tip - global_position, "direction": direction})

	queue_redraw()


func _draw() -> void:
	for arrow in _arrows:
		var tip: Vector2 = arrow["tip"]
		var direction: Vector2 = arrow["direction"]
		var side := direction.orthogonal()
		var base := tip - direction * arrow_size
		var points := PackedVector2Array([
			tip,
			base + side * arrow_size * 0.6,
			base - side * arrow_size * 0.6,
		])
		draw_colored_polygon(points, arrow_color)
		var outline := points.duplicate()
		outline.append(tip)
		draw_polyline(outline, outline_color, outline_width)

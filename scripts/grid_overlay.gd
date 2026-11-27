extends Node2D

var main: Node

func _draw() -> void:
	if not main or not main.building_mode:
		return

	# draw over the whole buildable world, aligned to the grid
	var bounds: Vector2 = main.get_build_bounds()
	var grid: int = main.grid_size
	var start_x: int = int(ceil(bounds.x / grid)) * grid
	var end_x: int = int(bounds.y)

	for x in range(start_x, end_x + 1, grid):
		draw_circle(Vector2(x, main.house_floor_y), main.grid_dot_radius, main.grid_dot_color)

	if main.building_preview:
		var local_x : float = main.building_preview.position.x
		var highlight_pos := Vector2(local_x, main.house_floor_y)
		draw_circle(highlight_pos, main.grid_dot_radius * 1.8, main.grid_dot_highlight_color)
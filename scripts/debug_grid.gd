extends Node2D
## Temporary reference grid so camera movement is visible before the
## tilemap exists (step 2). Delete this node once the map is in.

@export var cell_size: int = 32
@export var half_extent_cells: int = 40
@export var line_color: Color = Color(1, 1, 1, 0.15)
@export var axis_color: Color = Color(1, 0.8, 0.2, 0.6)


func _draw() -> void:
	var extent: float = float(cell_size * half_extent_cells)
	for i: int in range(-half_extent_cells, half_extent_cells + 1):
		var p: float = float(i * cell_size)
		var c: Color = axis_color if i == 0 else line_color
		draw_line(Vector2(p, -extent), Vector2(p, extent), c)
		draw_line(Vector2(-extent, p), Vector2(extent, p), c)

extends CanvasLayer
## The map in the bottom-right corner. It starts dark: everything within
## reveal_radius squares of the miner is uncovered as he walks, and stays
## uncovered (it's saved). It shows the land, the river, trees and town, an
## arrow for the miner, and markers for town, the tent, the sluice box and
## the rocker.
## Press Tab to switch between the small corner map and a big one in the
## middle of the screen (with labels). Time keeps running either way.
## Sizes and the reveal radius live in res://data/minimap.json.

const DATA_PATH: String = "res://data/minimap.json"
const MARGIN: float = 12.0
const FOG: Color = Color("#1d1a17")
const TREE: Color = Color("#2f5a2c")
const DITCH_WET: Color = Color("#5d9bd8")
const DITCH_DRY: Color = Color("#6b5137")
const COLORS: Dictionary = {
	WorldMap.Terrain.GRASS: Color("#5b8c3a"),
	WorldMap.Terrain.BANK: Color("#d8c48a"),
	WorldMap.Terrain.WATER: Color("#3a6ea5"),
	WorldMap.Terrain.TOWN: Color("#9c8461"),
	WorldMap.Terrain.ASSAY: Color("#5e3d24"),
	WorldMap.Terrain.STORE: Color("#5e3d24"),
}
const PARCHMENT: Color = Color("#e2d0a6")
const BORDER: Color = Color("#5a3e26")
const INK: Color = Color("#3b2a1c")
const MARKER_OUTLINE: Color = Color(0.1, 0.08, 0.06)

var _data: Dictionary = {}
var _map: WorldMap
var _explored: PackedByteArray = PackedByteArray()
var _image: Image
var _texture: ImageTexture
var _last_cell: Vector2i = Vector2i(-9999, -9999)
var _player_cell_pos: Vector2 = Vector2.ZERO # in squares (fractional)
var _facing: Vector2 = Vector2.DOWN
var _town: Vector2 = Vector2.ZERO
var _tent: Variant = null # Vector2i or null
var _sluice: Variant = null
var _rocker: Variant = null
var _long_tom: Variant = null
var _wheel: Variant = null
var _arrastra: Variant = null
## Coyote hole squares (cell -> true).
var _holes: Dictionary = {}
var _large: bool = false

var _panel: PanelContainer
var _view: TextureRect
var _markers: Control
var _title: Label


func _ready() -> void:
	layer = 3 # over the world and HUD, under the tutorial and windows
	add_to_group("saveable")
	_data = DataLoader.load_json(DATA_PATH)
	_build_ui()
	EventBus.map_generated.connect(_on_map_generated)
	EventBus.player_moved.connect(_on_player_moved)
	EventBus.tent_pitched.connect(func(cell: Vector2i) -> void: _set_marker("_tent", cell))
	EventBus.tent_packed.connect(func() -> void: _set_marker("_tent", null))
	EventBus.sluice_placed.connect(func(cell: Vector2i) -> void: _set_marker("_sluice", cell))
	EventBus.sluice_packed.connect(func() -> void: _set_marker("_sluice", null))
	EventBus.rocker_placed.connect(func(cell: Vector2i) -> void: _set_marker("_rocker", cell))
	EventBus.rocker_packed.connect(func() -> void: _set_marker("_rocker", null))
	EventBus.long_tom_placed.connect(func(cell: Vector2i) -> void: _set_marker("_long_tom", cell))
	EventBus.long_tom_packed.connect(func() -> void: _set_marker("_long_tom", null))
	EventBus.water_wheel_placed.connect(func(cell: Vector2i) -> void: _set_marker("_wheel", cell))
	EventBus.water_wheel_packed.connect(func() -> void: _set_marker("_wheel", null))
	EventBus.arrastra_placed.connect(func(cell: Vector2i) -> void: _set_marker("_arrastra", cell))
	EventBus.arrastra_packed.connect(func() -> void: _set_marker("_arrastra", null))
	EventBus.ditches_changed.connect(_on_ditches_changed)
	EventBus.coyote_sunk.connect(func(cell: Vector2i) -> void:
		_holes[cell] = true
		_markers.queue_redraw())
	EventBus.coyote_filled.connect(func(cell: Vector2i) -> void:
		_holes.erase(cell)
		_markers.queue_redraw())
	# A filled-in square isn't a ditch any more, so repaint it on its own.
	EventBus.ditch_dug.connect(func(cell: Vector2i, _dug: bool) -> void:
		_on_ditches_changed([cell] as Array[Vector2i]))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		_large = not _large
		_layout()
		get_viewport().set_input_as_handled()


# --- Building the picture ---

func _on_map_generated(map: WorldMap) -> void:
	_map = map
	_explored = PackedByteArray()
	_explored.resize(map.width * map.height)
	_image = Image.create(map.width, map.height, false, Image.FORMAT_RGBA8)
	_image.fill(FOG)
	_texture = ImageTexture.create_from_image(_image)
	_view.texture = _texture
	for building: Dictionary in map.get_buildings():
		var rect: Rect2 = building["rect"]
		_town += Vector2(map.world_to_cell(rect.get_center())) + Vector2(0.5, 0.5)
	_town /= maxf(map.get_buildings().size(), 1.0)
	_layout()


func _on_player_moved(world_position: Vector2, facing: Vector2) -> void:
	if _map == null:
		return
	_facing = facing
	_player_cell_pos = (world_position - _map.get_world_rect().position) / float(_map.tile_px)
	var cell: Vector2i = _map.world_to_cell(world_position)
	if cell != _last_cell:
		_last_cell = cell
		_reveal_around(cell)
	_markers.queue_redraw()


## Uncovers every square within reveal_radius of `center`.
func _reveal_around(center: Vector2i) -> void:
	var radius: int = int(_data["reveal_radius"])
	var changed: bool = false
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			if dx * dx + dy * dy > radius * radius:
				continue
			var cell: Vector2i = center + Vector2i(dx, dy)
			if not _map.is_in_bounds(cell):
				continue
			var i: int = cell.y * _map.width + cell.x
			if _explored[i] == 0:
				_explored[i] = 1
				_paint(cell)
				changed = true
	if changed:
		_texture.update(_image)


## Ditches dug or filled in: repaint the squares already explored.
func _on_ditches_changed(cells: Array[Vector2i]) -> void:
	if _map == null:
		return
	var repaint: Array[Vector2i] = cells.duplicate()
	repaint.append_array(_map.get_ditch_cells())
	for cell: Vector2i in repaint:
		if _map.is_in_bounds(cell) and _explored[cell.y * _map.width + cell.x] != 0:
			_paint(cell)
	_texture.update(_image)


func _paint(cell: Vector2i) -> void:
	var color: Color = COLORS.get(_map.get_terrain(cell), FOG)
	if _map.has_tree(cell):
		color = TREE
	if _map.is_ditch(cell):
		color = DITCH_WET if _map.has_ditch_water(cell) else DITCH_DRY
	_image.set_pixelv(cell, color)


func _set_marker(property: String, cell: Variant) -> void:
	set(property, cell)
	_markers.queue_redraw()


# --- Layout and markers ---

func _build_ui() -> void:
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PARCHMENT
	style.border_color = BORDER
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(4)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_panel.add_child(box)
	_title = Label.new()
	_title.text = "MAP   (Tab to close)"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", INK)
	_title.add_theme_font_size_override("font_size", 14)
	box.add_child(_title)

	_view = TextureRect.new()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_view)

	_markers = Control.new()
	_markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers.draw.connect(_draw_markers)
	_view.add_child(_markers)


## Small in the corner, or big in the middle.
func _layout() -> void:
	if _map == null:
		return
	var px: float = float(_data["large_pixels_per_square" if _large else "small_pixels_per_square"])
	_view.custom_minimum_size = Vector2(_map.width, _map.height) * px
	_title.visible = _large
	_panel.reset_size()
	var screen: Vector2 = _panel.get_viewport_rect().size
	var panel_size: Vector2 = _panel.get_combined_minimum_size()
	if _large:
		_panel.position = ((screen - panel_size) / 2.0).floor()
	else:
		_panel.position = screen - panel_size - Vector2(MARGIN, MARGIN)
	_markers.queue_redraw()


func _draw_markers() -> void:
	if _map == null:
		return
	var px: float = _view.size.x / float(_map.width)
	var font: Font = ThemeDB.fallback_font
	var label_size: int = 13
	var r: float = maxf(px * 1.6, 4.0) # marker size

	# Town: a little house, always shown.
	var t: Vector2 = _town * px
	_draw_house(t, r * 1.3)
	if _large:
		_label(font, t + Vector2(0, -r * 1.8), "Town", label_size)

	if _tent != null:
		var p: Vector2 = (Vector2(_tent as Vector2i) + Vector2(0.5, 0.5)) * px
		var tri := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, r * 0.8), p + Vector2(-r, r * 0.8)])
		_markers.draw_colored_polygon(tri, Color("#e2cc96"))
		_markers.draw_polyline(tri + PackedVector2Array([tri[0]]), MARKER_OUTLINE, 1.0)
		if _large:
			_label(font, p + Vector2(0, r * 2.8), "Tent", label_size) # below, so it doesn't clash with Sluice

	if _sluice != null:
		var s: Vector2 = (Vector2(_sluice as Vector2i) + Vector2(0.5, 0.5)) * px
		var box := Rect2(s - Vector2(r * 0.5, r), Vector2(r, r * 2.0))
		_markers.draw_rect(box, Color("#9a6a3a"))
		_markers.draw_rect(box, MARKER_OUTLINE, false, 1.0)
		if _large:
			_label(font, s + Vector2(0, -r * 1.6), "Sluice", label_size)

	for cell: Vector2i in _holes:
		var h: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * px
		_markers.draw_circle(h, r * 0.7, MARKER_OUTLINE)
		_markers.draw_circle(h, r * 0.45, Color("#8a6a44"))
	if _large and not _holes.is_empty():
		var first: Vector2 = (Vector2(_holes.keys()[0] as Vector2i) + Vector2(0.5, 0.5)) * px
		_label(font, first + Vector2(0, r * 2.4), "Coyote hole" if _holes.size() == 1 else "Coyote holes", label_size)

	if _long_tom != null:
		var l: Vector2 = (Vector2(_long_tom as Vector2i) + Vector2(0.5, 0.5)) * px
		var trough := Rect2(l - Vector2(r * 1.3, r * 0.45), Vector2(r * 2.6, r * 0.9))
		_markers.draw_rect(trough, Color("#a87444"))
		_markers.draw_rect(trough, MARKER_OUTLINE, false, 1.0)
		if _large:
			_label(font, l + Vector2(0, r * 2.6), "Long tom", label_size)

	if _wheel != null:
		var w: Vector2 = (Vector2(_wheel as Vector2i) + Vector2(0.5, 0.5)) * px
		_markers.draw_circle(w, r * 0.95, MARKER_OUTLINE)
		_markers.draw_circle(w, r * 0.7, Color("#b8864a"))
		_markers.draw_line(w - Vector2(r * 0.7, 0), w + Vector2(r * 0.7, 0), MARKER_OUTLINE, 1.0)
		_markers.draw_line(w - Vector2(0, r * 0.7), w + Vector2(0, r * 0.7), MARKER_OUTLINE, 1.0)
		if _large:
			_label(font, w + Vector2(0, r * 2.6), "Water wheel", label_size)

	if _arrastra != null:
		var a: Vector2 = (Vector2(_arrastra as Vector2i) + Vector2(0.5, 0.5)) * px
		_markers.draw_circle(a, r * 1.0, MARKER_OUTLINE)
		_markers.draw_circle(a, r * 0.75, Color("#968f84"))
		_markers.draw_circle(a, r * 0.25, Color("#6e4c2a"))
		if _large:
			_label(font, a + Vector2(0, r * 2.6), "Arrastra", label_size)

	if _rocker != null:
		var k: Vector2 = (Vector2(_rocker as Vector2i) + Vector2(0.5, 0.5)) * px
		var cradle := Rect2(k - Vector2(r, r * 0.5), Vector2(r * 2.0, r))
		_markers.draw_rect(cradle, Color("#c08a50"))
		_markers.draw_rect(cradle, MARKER_OUTLINE, false, 1.0)
		if _large:
			_label(font, k + Vector2(0, r * 2.6), "Rocker", label_size)

	# The miner: an arrow pointing the way he faces.
	var m: Vector2 = _player_cell_pos * px
	var dir: Vector2 = _facing.normalized() if _facing != Vector2.ZERO else Vector2.DOWN
	var side: Vector2 = dir.orthogonal()
	var arrow := PackedVector2Array([m + dir * r * 1.3, m - dir * r * 0.8 + side * r, m - dir * r * 0.4, m - dir * r * 0.8 - side * r])
	_markers.draw_colored_polygon(arrow, Color.WHITE)
	_markers.draw_polyline(arrow + PackedVector2Array([arrow[0]]), MARKER_OUTLINE, 1.5)


func _draw_house(at: Vector2, r: float) -> void:
	var body := Rect2(at - Vector2(r * 0.7, r * 0.1), Vector2(r * 1.4, r * 0.9))
	var roof := PackedVector2Array([at + Vector2(-r, 0), at + Vector2(0, -r), at + Vector2(r, 0)])
	_markers.draw_rect(body, Color("#f0c850"))
	_markers.draw_colored_polygon(roof, Color("#c0392b"))
	_markers.draw_rect(body, MARKER_OUTLINE, false, 1.0)
	_markers.draw_polyline(roof + PackedVector2Array([roof[0]]), MARKER_OUTLINE, 1.0)


func _label(font: Font, at: Vector2, text: String, size: int) -> void:
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_markers.draw_string_outline(font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color.BLACK)
	_markers.draw_string(font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "minimap"


func save_state() -> Dictionary:
	return { "explored": _explored }


func load_state(data: Dictionary) -> void:
	var saved: PackedByteArray = data.get("explored", PackedByteArray())
	if _map == null or saved.size() != _explored.size():
		return
	for i: int in saved.size():
		if saved[i] != 0 and _explored[i] == 0:
			_explored[i] = 1
			_paint(Vector2i(i % _map.width, floori(i / float(_map.width))))
	_texture.update(_image)

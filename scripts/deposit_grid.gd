class_name DepositGrid
extends Node2D
## Hidden gold richness per map cell, from 0.0 (barren) to 1.0 (bonanza).
## Built when the map announces itself on EventBus.map_generated. Richness is
## a mix of patchy noise, closeness to the river, and closeness to hidden
## quartz veins, then curved so that rich cells are rare.
## Same map seed = same deposits. Settings live in res://data/deposits.json.
##
## Debug: F6 toggles a heatmap overlay (yellow = some gold, red = rich,
## white outline = quartz vein). Hover the mouse over a cell to read its value.

const DATA_PATH: String = "res://data/deposits.json"
const COLOR_LOW: Color = Color(1.0, 0.9, 0.1, 0.05)
const COLOR_HIGH: Color = Color(1.0, 0.15, 0.0, 0.8)
const QUARTZ_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)
const HOVER_COLOR: Color = Color(0.0, 1.0, 1.0, 1.0)
const MIN_DRAWN_RICHNESS: float = 0.02
const FONT_SIZE: int = 8

var width: int = 0
var height: int = 0
var tile_px: int = 0

var _map: WorldMap
## Indexed y * width + x, like the map's terrain.
var _richness: PackedFloat32Array = PackedFloat32Array()
var _quartz: PackedByteArray = PackedByteArray()


func _ready() -> void:
	add_to_group("saveable")
	visible = false
	set_process(false)
	EventBus.map_generated.connect(_on_map_generated)


# --- Public queries (digging, panning, clues and prospecting use these) ---

## The map this grid was built for (so listeners of deposits_generated
## don't depend on signal order to get it).
func get_map() -> WorldMap:
	return _map


func get_richness(cell: Vector2i) -> float:
	if not _in_bounds(cell):
		return 0.0
	return _richness[cell.y * width + cell.x]


func is_quartz(cell: Vector2i) -> bool:
	if not _in_bounds(cell):
		return false
	return _quartz[cell.y * width + cell.x] == 1


# --- Save / load (see SaveGame) ---
# The grid regenerates from the map seed; the save holds the full richness
# array so everything dug (and the old-timers' tailings) stays depleted.

func save_key() -> String:
	return "deposits"


func save_state() -> Dictionary:
	return { "richness": _richness.duplicate() }


func load_state(data: Dictionary) -> void:
	var saved := PackedFloat32Array(data.get("richness", PackedFloat32Array()))
	if saved.size() == _richness.size():
		_richness = saved
		queue_redraw()
	else:
		push_warning("Saved deposits don't match this map size; keeping fresh ones.")


## Removes `fraction` (0-1) of the cell's remaining richness, so each dig in
## the same spot yields less. Returns the richness *before* depleting.
func deplete(cell: Vector2i, fraction: float) -> float:
	if not _in_bounds(cell):
		return 0.0
	var i: int = cell.y * width + cell.x
	var before: float = _richness[i]
	_richness[i] = before * (1.0 - clampf(fraction, 0.0, 1.0))
	return before


# --- Generation ---

func _on_map_generated(map: WorldMap) -> void:
	_map = map
	width = map.width
	height = map.height
	tile_px = map.tile_px
	_generate(DataLoader.load_json(DATA_PATH))
	queue_redraw()
	EventBus.deposits_generated.emit(self)


func _generate(data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("deposits:%d" % _map.map_seed)

	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = float(data["noise_frequency"])

	var noise_w: float = float(data["noise_weight"])
	var river_w: float = float(data["river_weight"])
	var river_falloff: float = float(data["river_falloff"])
	var quartz_w: float = float(data["quartz_weight"])
	var quartz_falloff: float = float(data["quartz_falloff"])
	var rarity: float = float(data["rarity_exponent"])

	var river_dist: PackedInt32Array = _distance_to_water()
	var vein_dist: PackedFloat32Array = _place_quartz_veins(rng, data)

	_richness.resize(width * height)
	_quartz.resize(width * height)
	for y: int in height:
		for x: int in width:
			var i: int = y * width + x
			var n: float = (noise.get_noise_2d(x, y) + 1.0) / 2.0
			var r: float = noise_w * n \
				+ river_w * exp(-float(river_dist[i]) / river_falloff) \
				+ quartz_w * exp(-vein_dist[i] / quartz_falloff)
			_richness[i] = pow(clampf(r, 0.0, 1.0), rarity)
			var on_vein: bool = vein_dist[i] < 0.75 and not _map.is_water(Vector2i(x, y))
			_quartz[i] = 1 if on_vein else 0


## Steps from each cell to the nearest water cell (breadth-first search
## outward from all water at once).
func _distance_to_water() -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(width * height)
	dist.fill(-1)
	var queue: Array[Vector2i] = []
	for y: int in height:
		for x: int in width:
			if _map.is_water(Vector2i(x, y)):
				dist[y * width + x] = 0
				queue.append(Vector2i(x, y))

	var head: int = 0
	var dirs: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		var d: int = dist[cell.y * width + cell.x]
		for dir: Vector2i in dirs:
			var next: Vector2i = cell + dir
			if _in_bounds(next) and dist[next.y * width + next.x] == -1:
				dist[next.y * width + next.x] = d + 1
				queue.append(next)

	# No river at all: treat everything as far away.
	for i: int in dist.size():
		if dist[i] == -1:
			dist[i] = width + height
	return dist


## Scatters straight vein segments across the map; returns each cell's
## distance (in cells) to the nearest vein.
func _place_quartz_veins(rng: RandomNumberGenerator, data: Dictionary) -> PackedFloat32Array:
	var dist := PackedFloat32Array()
	dist.resize(width * height)
	dist.fill(INF)

	var count: int = int(data["quartz_vein_count"])
	var len_min: float = float(data["quartz_vein_length_min"])
	var len_max: float = float(data["quartz_vein_length_max"])
	for v: int in count:
		var a := Vector2(rng.randf_range(0.0, width), rng.randf_range(0.0, height))
		var b: Vector2 = a + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(len_min, len_max)
		for y: int in height:
			for x: int in width:
				var p := Vector2(x + 0.5, y + 0.5)
				var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				var i: int = y * width + x
				dist[i] = minf(dist[i], d)
	return dist


func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


# --- Debug overlay ---

func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_F6:
		visible = not visible
		set_process(visible) # redraw every frame only while shown (hover readout)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	var origin: Vector2 = to_local(_map.global_position)
	var size := Vector2(tile_px, tile_px)

	for y: int in height:
		for x: int in width:
			var i: int = y * width + x
			var rect := Rect2(origin + Vector2(x, y) * tile_px, size)
			if _richness[i] >= MIN_DRAWN_RICHNESS:
				draw_rect(rect, COLOR_LOW.lerp(COLOR_HIGH, _richness[i]))
			if _quartz[i] == 1:
				draw_rect(rect.grow(-1.0), QUARTZ_COLOR, false, 1.0)

	var hover: Vector2i = _map.world_to_cell(get_global_mouse_position())
	if _in_bounds(hover):
		var hover_rect := Rect2(origin + Vector2(hover) * tile_px, size)
		draw_rect(hover_rect, HOVER_COLOR, false, 1.0)
		var label: String = "(%d,%d) %.2f%s" % [
			hover.x, hover.y, get_richness(hover), " quartz" if is_quartz(hover) else ""
		]
		var font: Font = ThemeDB.fallback_font
		var at: Vector2 = hover_rect.position + Vector2(0, -3)
		draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 3, Color.BLACK)
		draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)

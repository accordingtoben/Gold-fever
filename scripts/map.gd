class_name WorldMap
extends TileMapLayer
## Generates the overworld: grass with a meandering river running north to
## south, edged by sandy banks. Water blocks movement; the map edge is walled.
## The tileset and its placeholder art are built in code, so no editor setup
## is needed beyond attaching this script to a TileMapLayer.
## Settings are loaded from res://data/map.json ("seed": 0 = random each run).

enum Terrain { GRASS, BANK, WATER }

const DATA_PATH: String = "res://data/map.json"
const SOURCE_ID: int = 0
## Atlas column for each tile. The first three match Terrain; DUG_TILE is
## visual only (a dug cell keeps its terrain type).
const TILE_COLORS: Array[Color] = [
	Color("#5b8c3a"), # GRASS
	Color("#d8c48a"), # BANK
	Color("#3a6ea5"), # WATER
	Color("#6b4a2b"), # DUG hole
]
const DUG_TILE: int = 3
const WALL_THICKNESS: float = 64.0

var width: int = 0
var height: int = 0
var tile_px: int = 0
## The seed actually used (random if map.json says 0). Other generators,
## such as the deposit grid, derive their seeds from this.
var map_seed: int = 0

## Terrain per cell, indexed y * width + x.
var _terrain: PackedByteArray = PackedByteArray()


func _ready() -> void:
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	width = int(data["width"])
	height = int(data["height"])
	tile_px = int(data["tile_size"])

	map_seed = int(data["seed"])
	if map_seed == 0:
		map_seed = randi_range(1, 2_000_000_000)
	print("Map seed: %d (put this in data/map.json to replay this map)" % map_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed

	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tile_set = _build_tileset(rng)
	_generate_terrain(data, rng)
	_paint()
	_build_edge_walls()
	# Deferred so listeners (deposits, player) have connected to EventBus;
	# their _ready runs after ours.
	_announce_ready.call_deferred()


func _announce_ready() -> void:
	EventBus.map_generated.emit(self)
	_request_player_spawn()


# --- Public queries (used by later systems: deposits, digging, panning) ---

func get_terrain(cell: Vector2i) -> int:
	if not is_in_bounds(cell):
		return -1
	return _terrain[cell.y * width + cell.x]


func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func is_water(cell: Vector2i) -> bool:
	return get_terrain(cell) == Terrain.WATER


func world_to_cell(world_pos: Vector2) -> Vector2i:
	return local_to_map(to_local(world_pos))


func cell_to_world(cell: Vector2i) -> Vector2:
	return to_global(map_to_local(cell))


func get_world_rect() -> Rect2:
	return Rect2(global_position, Vector2(width * tile_px, height * tile_px))


## Shows a dug hole at `cell`. Terrain (and walkability) is unchanged.
func mark_dug(cell: Vector2i) -> void:
	if is_in_bounds(cell) and not is_water(cell):
		set_cell(cell, SOURCE_ID, Vector2i(DUG_TILE, 0))


# --- Generation ---

func _generate_terrain(data: Dictionary, rng: RandomNumberGenerator) -> void:
	var width_min: float = float(data["river_width_min"])
	var width_max: float = float(data["river_width_max"])
	var bank: float = float(data["bank_width"])
	var amplitude: float = float(data["meander_amplitude"])
	var frequency: float = float(data["meander_frequency"])
	var wobble: float = float(data["wobble"])

	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.05
	var phase: float = rng.randf() * TAU

	_terrain.resize(width * height)
	for y: int in height:
		var center: float = width / 2.0 \
			+ amplitude * sin(y * frequency + phase) \
			+ noise.get_noise_1d(y) * wobble
		var t: float = (noise.get_noise_1d(y + 1000.0) + 1.0) / 2.0
		var half_width: float = lerpf(width_min, width_max, t) / 2.0
		for x: int in width:
			var dist: float = absf(x + 0.5 - center)
			var terrain: int = Terrain.GRASS
			if dist <= half_width:
				terrain = Terrain.WATER
			elif dist <= half_width + bank:
				terrain = Terrain.BANK
			_terrain[y * width + x] = terrain


func _paint() -> void:
	clear()
	for y: int in height:
		for x: int in width:
			var terrain: int = _terrain[y * width + x]
			set_cell(Vector2i(x, y), SOURCE_ID, Vector2i(terrain, 0))


## One row of tiles, one per Terrain value, with speckled placeholder art.
## Water tiles get a full-cell collision polygon.
func _build_tileset(rng: RandomNumberGenerator) -> TileSet:
	var count: int = TILE_COLORS.size()
	var image := Image.create(tile_px * count, tile_px, false, Image.FORMAT_RGBA8)
	for i: int in count:
		var base: Color = TILE_COLORS[i]
		for py: int in tile_px:
			for px: int in tile_px:
				var v: float = rng.randf_range(-0.07, 0.07)
				var c: Color = base.lightened(v) if v > 0.0 else base.darkened(-v)
				image.set_pixel(i * tile_px + px, py, c)

	var ts := TileSet.new()
	ts.tile_size = Vector2i(tile_px, tile_px)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)

	var atlas := TileSetAtlasSource.new()
	atlas.texture = ImageTexture.create_from_image(image)
	atlas.texture_region_size = Vector2i(tile_px, tile_px)
	ts.add_source(atlas, SOURCE_ID)

	var h: float = tile_px / 2.0
	var square := PackedVector2Array([
		Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)
	])
	for i: int in count:
		atlas.create_tile(Vector2i(i, 0))
		if i == Terrain.WATER:
			var tile_data: TileData = atlas.get_tile_data(Vector2i(i, 0), 0)
			tile_data.add_collision_polygon(0)
			tile_data.set_collision_polygon_points(0, 0, square)
	return ts


## Invisible walls just outside the map so the player can't walk off it.
func _build_edge_walls() -> void:
	var size: Vector2 = Vector2(width * tile_px, height * tile_px)
	var t: float = WALL_THICKNESS
	var body := StaticBody2D.new()
	body.name = "EdgeWalls"
	add_child(body)
	var rects: Array[Rect2] = [
		Rect2(-t, -t, size.x + 2.0 * t, t), # top
		Rect2(-t, size.y, size.x + 2.0 * t, t), # bottom
		Rect2(-t, 0.0, t, size.y), # left
		Rect2(size.x, 0.0, t, size.y), # right
	]
	for r: Rect2 in rects:
		var shape := RectangleShape2D.new()
		shape.size = r.size
		var col := CollisionShape2D.new()
		col.shape = shape
		col.position = r.get_center()
		body.add_child(col)


## Asks for the player to spawn on dry land a few cells west of the river,
## mid-map, with the camera limited to the map.
func _request_player_spawn() -> void:
	var row: int = int(height / 2.0)
	var spawn: Vector2i = Vector2i(1, row)
	for x: int in width:
		if is_water(Vector2i(x, row)):
			# Step back past the bank onto grass; fall back to east side.
			spawn = Vector2i(x - 4, row)
			if spawn.x < 1:
				spawn = Vector2i(mini(x + 10, width - 2), row)
			break

	EventBus.player_spawn_requested.emit(cell_to_world(spawn), get_world_rect())

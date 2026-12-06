class_name WorldMap
extends TileMapLayer
## Generates the overworld: grass with a meandering river running north to
## south, edged by sandy banks, and a small town on the west edge with an
## assay office and a general store, with trees scattered in groves across
## the grass. Water and buildings block movement; the map edge is walled.
## The player starts in town. This script only decides where trees stand
## (get_tree_cells); TreeLayer draws them and gives them trunks to bump into.
## The tileset and its placeholder art are built in code, so no editor setup
## is needed beyond attaching this script to a TileMapLayer.
## Settings are loaded from res://data/map.json ("seed": 0 = random each run).

enum Terrain { GRASS, BANK, WATER, TOWN, ASSAY, STORE }

const DATA_PATH: String = "res://data/map.json"
const SOURCE_ID: int = 0
## Atlas column for each tile. The first six match Terrain; DUG_TILE is
## visual only (a dug cell keeps its terrain type).
const TILE_COLORS: Array[Color] = [
	Color("#5b8c3a"), # GRASS
	Color("#d8c48a"), # BANK
	Color("#3a6ea5"), # WATER
	Color("#9c8461"), # TOWN (packed dirt)
	Color("#9c8461"), # ASSAY office (ground under the cabin; BuildingLayer draws it)
	Color("#9c8461"), # STORE (ground under the cabin)
	Color("#6b4a2b"), # DUG hole
]
const DUG_TILE: int = 6
const BLOCKING: Array[int] = [Terrain.WATER, Terrain.ASSAY, Terrain.STORE]
const WALL_THICKNESS: float = 64.0

## Town layout, in cells. The town is a TOWN_SIZE square starting TOWN_X
## cells from the west edge, centred vertically; buildings are 2x2 blocks at
## these offsets inside it, and the player spawns at TOWN_SPAWN.
const TOWN_X: int = 1
const TOWN_SIZE: int = 7
const BUILDINGS: Dictionary = {
	"assay": { "terrain": Terrain.ASSAY, "offset": Vector2i(1, 0), "label": "ASSAY OFFICE" },
	"store": { "terrain": Terrain.STORE, "offset": Vector2i(4, 0), "label": "GENERAL STORE" },
}
const TOWN_SPAWN: Vector2i = Vector2i(3, 3)

var width: int = 0
var height: int = 0
var tile_px: int = 0
## The seed actually used (random if map.json says 0). Other generators,
## such as the deposit grid, derive their seeds from this.
var map_seed: int = 0

## Terrain per cell, indexed y * width + x.
var _terrain: PackedByteArray = PackedByteArray()
## Cells that have been dug (Vector2i -> true), for saving.
var _dug: Dictionary = {}
## Cells with a tree on them (Vector2i -> true). Rebuilt from the seed.
var _trees: Dictionary = {}
## Things the player put down, such as the tent (Vector2i -> id). Whoever
## places one saves it; the map only answers questions about them.
var _objects: Dictionary = {}
## Ditch squares (DitchSystem): cell -> true if water is running in it.
var _ditches: Dictionary = {}


func _ready() -> void:
	add_to_group("saveable")
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	width = int(data["width"])
	height = int(data["height"])
	tile_px = int(data["tile_size"])

	# A save being loaded decides the seed; otherwise map.json (0 = random).
	var saved: Dictionary = SaveGame.pending_section(save_key())
	map_seed = int(saved.get("seed", data["seed"]))
	if map_seed == 0:
		map_seed = randi_range(1, 2_000_000_000)
	print("Map seed: %d (put this in data/map.json to replay this map)" % map_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed

	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tile_set = _build_tileset(rng)
	_generate_terrain(data, rng)
	_place_town()
	_place_trees(data)
	_paint()
	_build_edge_walls()
	# Deferred so listeners (deposits, player) have connected to EventBus;
	# their _ready runs after ours.
	_announce_ready.call_deferred()


## map_generated builds deposits and clues (synchronously); then the player
## spawns; then world_ready lets SaveGame restore a loaded save on top.
func _announce_ready() -> void:
	EventBus.map_generated.emit(self)
	_request_player_spawn()
	EventBus.world_ready.emit()
	# Passing out at night: carried back to the middle of town.
	EventBus.passed_out.connect(_request_player_spawn)


# --- Public queries (used by later systems: deposits, digging, panning) ---

func get_terrain(cell: Vector2i) -> int:
	if not is_in_bounds(cell):
		return -1
	return _terrain[cell.y * width + cell.x]


func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func is_water(cell: Vector2i) -> bool:
	return get_terrain(cell) == Terrain.WATER


## True if `cell` or any of its 8 neighbours is water (the water's edge).
## A ditch with water running in it counts, so you can work inland.
func is_near_water(cell: Vector2i) -> bool:
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			var next: Vector2i = cell + Vector2i(x, y)
			if is_water(next) or has_ditch_water(next):
				return true
	return false


# --- Ditches (dug and filled by DitchSystem) ---

func is_ditch(cell: Vector2i) -> bool:
	return _ditches.has(cell)


func has_ditch_water(cell: Vector2i) -> bool:
	return _ditches.get(cell, false)


## Adds (`watered` true/false) or, with `remove`, fills in a ditch square.
func set_ditch(cell: Vector2i, watered: bool, remove: bool = false) -> void:
	if remove:
		_ditches.erase(cell)
	else:
		_ditches[cell] = watered


func get_ditch_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	cells.assign(_ditches.keys())
	return cells


## Only open ground (grass and riverbank) can be dug; not town, water, a
## tree's roots, something placed there, or a ditch.
func is_diggable(cell: Vector2i) -> bool:
	var t: int = get_terrain(cell)
	return (t == Terrain.GRASS or t == Terrain.BANK) and not has_tree(cell) \
		and not _objects.has(cell) and not _ditches.has(cell)


## True if the player can stand on `cell`: in the map, not water or a
## building, no tree trunk and nothing placed there.
func is_walkable(cell: Vector2i) -> bool:
	return is_in_bounds(cell) and not (get_terrain(cell) in BLOCKING) and not has_tree(cell) and not _objects.has(cell)


## Marks `cell` as holding a placed object (`id`, e.g. "tent"); "" clears it.
func set_object(cell: Vector2i, id: String) -> void:
	if id == "":
		_objects.erase(cell)
	else:
		_objects[cell] = id


## Id of a placed object on or next to `cell`, or "" if none.
func get_object_near(cell: Vector2i) -> String:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var id: String = _objects.get(cell + Vector2i(dx, dy), "")
			if id != "":
				return id
	return ""


func has_tree(cell: Vector2i) -> bool:
	return _trees.has(cell)


func get_tree_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	cells.assign(_trees.keys())
	return cells


## Id of a building ("assay", "store") on or next to `cell`, or "" if none.
func get_building_near(cell: Vector2i) -> String:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var t: int = get_terrain(cell + Vector2i(dx, dy))
			for id: String in BUILDINGS:
				if BUILDINGS[id]["terrain"] == t:
					return id
	return ""


func world_to_cell(world_pos: Vector2) -> Vector2i:
	return local_to_map(to_local(world_pos))


func cell_to_world(cell: Vector2i) -> Vector2:
	return to_global(map_to_local(cell))


func get_world_rect() -> Rect2:
	return Rect2(global_position, Vector2(width * tile_px, height * tile_px))


## Shows a dug hole at `cell`. Terrain (and walkability) is unchanged.
func mark_dug(cell: Vector2i) -> void:
	if is_diggable(cell):
		set_cell(cell, SOURCE_ID, Vector2i(DUG_TILE, 0))
		_dug[cell] = true


# --- Save / load (see SaveGame). The seed is read in _ready instead. ---

func save_key() -> String:
	return "map"


func save_state() -> Dictionary:
	return { "seed": map_seed, "dug": _dug.keys() }


func load_state(data: Dictionary) -> void:
	for cell: Variant in data.get("dug", []):
		mark_dug(cell as Vector2i)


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


## Clears a square of town ground on the west edge and puts the buildings
## in it. Overwrites whatever was there (with default settings the river is
## far to the east).
func _place_town() -> void:
	var origin: Vector2i = _town_origin()
	for y: int in TOWN_SIZE:
		for x: int in TOWN_SIZE:
			_set_terrain(origin + Vector2i(x, y), Terrain.TOWN)
	for id: String in BUILDINGS:
		var top_left: Vector2i = origin + (BUILDINGS[id]["offset"] as Vector2i)
		for y: int in 2:
			for x: int in 2:
				_set_terrain(top_left + Vector2i(x, y), BUILDINGS[id]["terrain"])


## Scatters trees over grass, denser in groves (a noise map), never in or
## right around town. No two trees are side by side, so there's always a
## diagonal gap wide enough to walk through. Uses its own seed derived from
## the map seed, so the river and deposits for a seed don't change.
func _place_trees(data: Dictionary) -> void:
	_trees.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("trees:%d" % map_seed)
	var groves := FastNoiseLite.new()
	groves.seed = rng.randi()
	groves.frequency = float(data["tree_grove_frequency"])
	var chance_open: float = float(data["tree_chance_open"])
	var chance_grove: float = float(data["tree_chance_grove"])
	var clearance: int = int(data["tree_town_clearance"])
	var town := Rect2i(_town_origin() - Vector2i(clearance, clearance),
		Vector2i(TOWN_SIZE + clearance * 2, TOWN_SIZE + clearance * 2))

	for y: int in height:
		for x: int in width:
			var cell := Vector2i(x, y)
			if get_terrain(cell) != Terrain.GRASS or town.has_point(cell):
				continue
			if has_tree(cell + Vector2i.LEFT) or has_tree(cell + Vector2i.UP):
				continue # keep a walkable gap
			var grove: float = clampf(groves.get_noise_2d(x, y) * 2.0, 0.0, 1.0)
			if rng.randf() < lerpf(chance_open, chance_grove, grove):
				_trees[cell] = true


## Each building's id, sign text, and the world rectangle its 2x2 squares
## cover. BuildingLayer draws the cabins (and signs) from this.
func get_buildings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var origin: Vector2i = _town_origin()
	for id: String in BUILDINGS:
		var top_left: Vector2i = origin + (BUILDINGS[id]["offset"] as Vector2i)
		var corner: Vector2 = to_global(map_to_local(top_left)) - Vector2(tile_px, tile_px) / 2.0
		out.append({
			"id": id,
			"label": str(BUILDINGS[id]["label"]),
			"rect": Rect2(corner, Vector2(tile_px * 2, tile_px * 2)),
		})
	return out


## The square in the middle of town (the journal measures directions from
## here).
func town_center_cell() -> Vector2i:
	return _town_origin() + Vector2i(TOWN_SIZE / 2, TOWN_SIZE / 2)


func _town_origin() -> Vector2i:
	return Vector2i(TOWN_X, int(height / 2.0) - int(TOWN_SIZE / 2.0))


func _set_terrain(cell: Vector2i, terrain: int) -> void:
	if is_in_bounds(cell):
		_terrain[cell.y * width + cell.x] = terrain


func _paint() -> void:
	clear()
	for y: int in height:
		for x: int in width:
			var terrain: int = _terrain[y * width + x]
			set_cell(Vector2i(x, y), SOURCE_ID, Vector2i(terrain, 0))


## One row of tiles, one per Terrain value plus the dug hole, with speckled
## placeholder art. Water and building tiles get a full-cell collision polygon.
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
		if i in BLOCKING:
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


## Asks for the player to spawn in the middle of town, with the camera
## limited to the map.
func _request_player_spawn() -> void:
	var spawn: Vector2i = _town_origin() + TOWN_SPAWN
	EventBus.player_spawn_requested.emit(cell_to_world(spawn), get_world_rect())

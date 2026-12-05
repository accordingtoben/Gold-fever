class_name ClueLayer
extends Node2D
## Visible signs on the ground that hint at hidden gold. Built from the
## deposit grid when it's generated (same map seed = same clues):
##   Black sand: dark speckles on riverbanks, usually where the bank is rich
##     (heavy minerals settle with gold), occasionally a decoy on a poor bank.
##   Quartz outcrops: pale rocks poking up along some hidden quartz-vein
##     cells. Gold concentrates around the veins.
##   Tailings: grey spoil heaps left by earlier miners. The heap's own cell
##     is worked out, but it sits right next to a rich spot.
## Settings live in res://data/clues.json.

enum Clue { NONE, BLACK_SAND, QUARTZ, TAILINGS }

const DATA_PATH: String = "res://data/clues.json"
const CLUE_NAMES: Dictionary = {
	Clue.BLACK_SAND: "black sand",
	Clue.QUARTZ: "a quartz outcrop",
	Clue.TAILINGS: "old tailings",
}
const EIGHT_DIRS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]

var _map: WorldMap
var _width: int = 0
var _tile_px: int = 0
## Clue per cell, indexed y * width + x.
var _clues: PackedByteArray = PackedByteArray()


func _ready() -> void:
	EventBus.deposits_generated.connect(_on_deposits_generated)


## Which clue is at `cell` (Clue.NONE if none).
func get_clue(cell: Vector2i) -> int:
	if _map == null or not _map.is_in_bounds(cell):
		return Clue.NONE
	return _clues[cell.y * _width + cell.x]


## Player-facing name of the clue at `cell`, or "" if none.
func describe(cell: Vector2i) -> String:
	return str(CLUE_NAMES.get(get_clue(cell), ""))


func _on_deposits_generated(grid: DepositGrid) -> void:
	_map = grid.get_map()
	_width = _map.width
	_tile_px = _map.tile_px
	_generate(grid, DataLoader.load_json(DATA_PATH))
	queue_redraw()
	EventBus.clues_generated.emit(self)


func _generate(grid: DepositGrid, data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("clues:%d" % _map.map_seed)
	_clues.resize(_map.width * _map.height)
	_clues.fill(Clue.NONE)

	var sand_min: float = float(data["black_sand_min_richness"])
	var sand_chance: float = float(data["black_sand_chance"])
	var decoy_chance: float = float(data["black_sand_decoy_chance"])
	var quartz_chance: float = float(data["quartz_outcrop_chance"])
	var tailings_min: float = float(data["tailings_min_richness"])
	var rich_cells: Array[Vector2i] = []

	for y: int in _map.height:
		for x: int in _map.width:
			var cell := Vector2i(x, y)
			if not _map.is_diggable(cell):
				continue
			var r: float = grid.get_richness(cell)
			if r >= tailings_min:
				rich_cells.append(cell)
			if grid.is_quartz(cell):
				if rng.randf() < quartz_chance:
					_put_clue(cell, Clue.QUARTZ)
			elif _map.get_terrain(cell) == WorldMap.Terrain.BANK:
				var chance: float = sand_chance if r >= sand_min else decoy_chance
				if rng.randf() < chance:
					_put_clue(cell, Clue.BLACK_SAND)

	# Tailings: next to a few rich cells, on ground the old-timers worked out.
	_shuffle(rich_cells, rng)
	var wanted: int = int(data["tailings_count"])
	var depletion: float = float(data["tailings_depletion"])
	for rich: Vector2i in rich_cells:
		if wanted <= 0:
			break
		var spot: Vector2i = rich + EIGHT_DIRS[rng.randi_range(0, EIGHT_DIRS.size() - 1)]
		if not _map.is_diggable(spot) or get_clue(spot) != Clue.NONE:
			continue
		_put_clue(spot, Clue.TAILINGS)
		grid.deplete(spot, depletion)
		wanted -= 1


func _put_clue(cell: Vector2i, clue: int) -> void:
	_clues[cell.y * _width + cell.x] = clue


## Seeded Fisher-Yates shuffle (Array.shuffle() uses the global RNG).
func _shuffle(cells: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(cells.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp


# --- Drawing (placeholder art, drawn once) ---

func _draw() -> void:
	if _map == null:
		return
	var origin: Vector2 = to_local(_map.global_position)
	for i: int in _clues.size():
		var clue: int = _clues[i]
		if clue == Clue.NONE:
			continue
		var cell := Vector2i(i % _width, floori(i / float(_width)))
		var top_left: Vector2 = origin + Vector2(cell) * _tile_px
		# Per-cell RNG so each clue looks a little different but never changes.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(cell)
		match clue:
			Clue.BLACK_SAND:
				_draw_black_sand(top_left, rng)
			Clue.QUARTZ:
				_draw_quartz(top_left, rng)
			Clue.TAILINGS:
				_draw_tailings(top_left)


func _draw_black_sand(top_left: Vector2, rng: RandomNumberGenerator) -> void:
	for n: int in 14:
		var p: Vector2 = top_left + Vector2(rng.randf_range(4, _tile_px - 4), rng.randf_range(4, _tile_px - 4))
		draw_circle(p, rng.randf_range(1.0, 2.0), Color(0.1, 0.1, 0.12, 0.9))


func _draw_quartz(top_left: Vector2, rng: RandomNumberGenerator) -> void:
	for n: int in 3:
		var c: Vector2 = top_left + Vector2(rng.randf_range(8, _tile_px - 8), rng.randf_range(8, _tile_px - 8))
		var s: float = rng.randf_range(3.0, 5.5)
		var rock := PackedVector2Array([
			c + Vector2(0, -s), c + Vector2(s * 0.8, 0), c + Vector2(0, s * 0.7), c + Vector2(-s * 0.9, 0)
		])
		draw_colored_polygon(rock, Color(0.95, 0.94, 0.9))
		draw_polyline(rock + PackedVector2Array([rock[0]]), Color(0.5, 0.5, 0.55), 1.0)


func _draw_tailings(top_left: Vector2) -> void:
	var c: Vector2 = top_left + Vector2(_tile_px, _tile_px) / 2.0
	draw_circle(c + Vector2(0, 3), _tile_px * 0.38, Color(0.35, 0.35, 0.37))
	draw_circle(c, _tile_px * 0.3, Color(0.55, 0.55, 0.57))
	draw_circle(c + Vector2(-3, -3), _tile_px * 0.12, Color(0.68, 0.68, 0.7))

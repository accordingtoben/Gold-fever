extends Node2D
## Prospecting: press sample (R) on open ground to take a soil sample. It
## costs a little stamina and gives a *vague* reading of the cell's hidden
## richness: the true value plus random error, sorted into named bands
## ("Barren" ... "Rich!"). A hand lens (data/tools.json) shrinks the error.
## Each sampled cell gets a little coloured flag so you can map an area;
## sampling the same cell again replaces its flag. Sampling never removes gold.
## Rules and bands live in res://data/prospecting.json.

const DATA_PATH: String = "res://data/prospecting.json"
const FLAG_SIZE: Vector2 = Vector2(7, 5)

var _map: WorldMap
var _deposits: DepositGrid
var _clues: ClueLayer
var _rng := RandomNumberGenerator.new()
var _modal_open: bool = false
var _next_sample_msec: int = 0

var _required_kind: String = ""
var _stamina_cost: float = 0.0
var _noise: float = 0.0
var _cooldown_msec: int = 0
## Each: { "name": String, "max": float, "color": Color }, lowest first.
var _bands: Array[Dictionary] = []

## cell (Vector2i) -> index into _bands of its latest reading.
var _samples: Dictionary = {}


func _ready() -> void:
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	_required_kind = str(data["required_tool_kind"])
	_stamina_cost = float(data["stamina_cost"])
	_noise = float(data["noise"])
	_cooldown_msec = int(float(data["cooldown_seconds"]) * 1000.0)
	for band: Variant in data["bands"]:
		_bands.append({
			"name": str(band["name"]),
			"max": float(band["max"]),
			"color": Color(str(band["color"])),
		})
	_rng.randomize()
	add_to_group("saveable")

	EventBus.deposits_generated.connect(_on_deposits_generated)
	EventBus.clues_generated.connect(func(layer: ClueLayer) -> void: _clues = layer)
	EventBus.sample_requested.connect(_on_sample_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)


func _on_deposits_generated(grid: DepositGrid) -> void:
	_deposits = grid
	_map = grid.get_map()
	_samples.clear()
	queue_redraw()


func _on_sample_requested(world_position: Vector2) -> void:
	if _map == null or _deposits == null or _modal_open:
		return
	var now: int = Time.get_ticks_msec()
	if now < _next_sample_msec:
		return

	var tools: Array[String] = Inventory.get_tools()
	if not ToolCatalog.has_kind(tools, _required_kind):
		EventBus.sample_failed.emit("You need a %s to test a sample." % _required_kind)
		return
	var cell: Vector2i = _map.world_to_cell(world_position)
	if not _map.is_diggable(cell):
		EventBus.sample_failed.emit("You can't take a sample here.")
		return
	if not GameState.use_stamina(_stamina_cost):
		EventBus.sample_failed.emit("Too tired to take a sample. Rest until tomorrow.")
		return

	var error: float = _noise * ToolCatalog.multiplier(tools, "sample_noise_multiplier")
	var reading: float = maxf(_deposits.get_richness(cell) + _rng.randfn(0.0, error), 0.0)
	var band: int = _band_for(reading)
	_samples[cell] = band
	_next_sample_msec = now + _cooldown_msec
	queue_redraw()

	var clue: String = _clues.describe(cell) if _clues != null else ""
	EventBus.sampled.emit(cell, str(_bands[band]["name"]), clue)


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "prospecting"


func save_state() -> Dictionary:
	return { "samples": _samples.duplicate() }


func load_state(data: Dictionary) -> void:
	_samples = (data.get("samples", {}) as Dictionary).duplicate()
	queue_redraw()


func _band_for(reading: float) -> int:
	for i: int in _bands.size():
		if reading < float(_bands[i]["max"]):
			return i
	return _bands.size() - 1


func _draw() -> void:
	if _map == null:
		return
	var origin: Vector2 = to_local(_map.global_position)
	var tile: float = float(_map.tile_px)
	for cell: Vector2i in _samples:
		var color: Color = _bands[_samples[cell]]["color"]
		# A little flag in the top-right corner of the cell.
		var base: Vector2 = origin + Vector2(cell) * tile + Vector2(tile - 6.0, tile - 6.0)
		var top: Vector2 = base - Vector2(0, 14)
		draw_line(base, top, Color(0.25, 0.18, 0.1), 1.5)
		var flag := Rect2(top - Vector2(FLAG_SIZE.x, 0), FLAG_SIZE)
		draw_rect(flag, color)
		draw_rect(flag, Color.BLACK, false, 1.0)

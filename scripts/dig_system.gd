extends Node
## Handles digging. When the player asks to dig (EventBus.dig_requested),
## checks the rules, spends stamina (less with a better shovel), takes gold out of the deposit grid at
## the cell underfoot, and puts it in a bucket of paydirt. The gold stays
## hidden inside the paydirt until it's panned (step 6).
## Rules and numbers live in res://data/dig.json.

const DATA_PATH: String = "res://data/dig.json"

var _map: WorldMap
var _deposits: DepositGrid
var _rng := RandomNumberGenerator.new()
var _next_dig_msec: int = 0
var _modal_open: bool = false

var _required_kind: String = ""
var _stamina_cost: float = 0.0
var _grams_at_full: float = 0.0
var _variance: float = 0.0
var _depletion: float = 0.0
var _cooldown_msec: int = 0


func _ready() -> void:
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	_required_kind = str(data["required_tool_kind"])
	_stamina_cost = float(data["stamina_cost"])
	_grams_at_full = float(data["grams_per_bucket_at_full_richness"])
	_variance = float(data["yield_variance"])
	_depletion = float(data["depletion_per_dig"])
	_cooldown_msec = int(float(data["cooldown_seconds"]) * 1000.0)
	_rng.randomize()

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.deposits_generated.connect(func(grid: DepositGrid) -> void: _deposits = grid)
	EventBus.dig_requested.connect(_on_dig_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)


func _on_dig_requested(world_position: Vector2) -> void:
	if _map == null or _deposits == null or _modal_open:
		return
	var now: int = Time.get_ticks_msec()
	if now < _next_dig_msec:
		return # still swinging the last shovelful

	var tools: Array[String] = Inventory.get_tools()
	if not ToolCatalog.has_kind(tools, _required_kind):
		EventBus.dig_failed.emit("You need a %s to dig." % _required_kind)
		return
	var cell: Vector2i = _map.world_to_cell(world_position)
	if not _map.is_diggable(cell):
		EventBus.dig_failed.emit("You can't dig here.")
		return
	if Inventory.is_paydirt_full():
		EventBus.dig_failed.emit("Your buckets are full. Classify (C) or pan (Q) them at the river.")
		return
	var stamina_cost: float = _stamina_cost * ToolCatalog.multiplier(tools, "stamina_cost_multiplier")
	if not GameState.use_stamina(stamina_cost):
		EventBus.dig_failed.emit("Too tired to dig. Rest until tomorrow.")
		return

	var richness: float = _deposits.deplete(cell, _depletion)
	var grams: float = richness * _grams_at_full * (1.0 + _rng.randf_range(-_variance, _variance))
	Inventory.add_paydirt(grams)
	_map.mark_dug(cell)
	_next_dig_msec = now + _cooldown_msec
	EventBus.dug.emit(cell)

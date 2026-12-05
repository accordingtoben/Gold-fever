extends Node
## Handles digging. When the player asks to dig (EventBus.dig_requested),
## checks the rules and spends stamina (less with a better shovel), then
## announces dig_started: the player plays the shovel animation for
## dig_seconds. When that time is up, takes gold out of the deposit grid at
## the cell and puts it in a bucket of paydirt (EventBus.dug). The gold stays
## hidden inside the paydirt until it's panned. Passing out mid-dig cancels
## it (EventBus.dig_cancelled). The Esc menu pauses the dig timer too.
## Quartz outcrops (ClueLayer) are solid rock: only a pick breaks them.
## Rules and numbers live in res://data/dig.json.

const DATA_PATH: String = "res://data/dig.json"

var _map: WorldMap
var _deposits: DepositGrid
var _clues: ClueLayer
var _rng := RandomNumberGenerator.new()
var _next_dig_msec: int = 0
var _modal_open: bool = false

var _required_kind: String = ""
var _rock_kind: String = ""
var _stamina_cost: float = 0.0
var _grams_at_full: float = 0.0
var _variance: float = 0.0
var _depletion: float = 0.0
var _cooldown_msec: int = 0
var _dig_seconds: float = 0.0

## Counts down the current dig; stopped when not digging.
var _dig_timer: Timer
## Cell being dug, while a dig is in progress.
var _dig_cell: Vector2i
var _digging: bool = false


func _ready() -> void:
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	_required_kind = str(data["required_tool_kind"])
	_rock_kind = str(data["rock_tool_kind"])
	_stamina_cost = float(data["stamina_cost"])
	_grams_at_full = float(data["grams_per_bucket_at_full_richness"])
	_variance = float(data["yield_variance"])
	_depletion = float(data["depletion_per_dig"])
	_cooldown_msec = int(float(data["cooldown_seconds"]) * 1000.0)
	_dig_seconds = float(data["dig_seconds"])
	_rng.randomize()

	_dig_timer = Timer.new()
	_dig_timer.one_shot = true
	_dig_timer.timeout.connect(_finish_dig)
	add_child(_dig_timer)

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.deposits_generated.connect(func(grid: DepositGrid) -> void: _deposits = grid)
	EventBus.clues_generated.connect(func(layer: ClueLayer) -> void: _clues = layer)
	EventBus.dig_requested.connect(_on_dig_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)
	EventBus.passed_out.connect(_cancel_dig)


func _on_dig_requested(world_position: Vector2) -> void:
	if _map == null or _deposits == null or _modal_open or _digging:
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
	if _clues != null and _clues.get_clue(cell) == ClueLayer.Clue.QUARTZ \
			and not ToolCatalog.has_kind(tools, _rock_kind):
		EventBus.dig_failed.emit("Solid quartz rock. You need a pick to break it (general store).")
		return
	if Inventory.is_paydirt_full():
		EventBus.dig_failed.emit("Your buckets are full. Classify (F) or pan (Q) them at the river.")
		return
	var stamina_cost: float = _stamina_cost * ToolCatalog.multiplier(tools, "stamina_cost_multiplier")
	if not GameState.use_stamina(stamina_cost):
		EventBus.dig_failed.emit("Too tired to dig. Rest until tomorrow.")
		return

	_digging = true
	_dig_cell = cell
	_dig_timer.start(_dig_seconds)
	EventBus.dig_started.emit(_dig_seconds)


func _finish_dig() -> void:
	if not _digging:
		return
	_digging = false
	var richness: float = _deposits.deplete(_dig_cell, _depletion)
	var grams: float = richness * _grams_at_full * (1.0 + _rng.randf_range(-_variance, _variance))
	Inventory.add_paydirt(grams)
	_map.mark_dug(_dig_cell)
	_next_dig_msec = Time.get_ticks_msec() + _cooldown_msec
	EventBus.dug.emit(_dig_cell)
	# Town tier milestone (threshold in data/tiers.json).
	if richness >= float(TownTier.get_milestone("strike_rich_pocket").get("min_richness", INF)):
		TownTier.complete_milestone("strike_rich_pocket")


func _cancel_dig() -> void:
	if not _digging:
		return
	_digging = false
	_dig_timer.stop()
	EventBus.dig_cancelled.emit()

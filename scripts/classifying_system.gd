extends Node
## Handles classifying: shaking several buckets of paydirt through a screen
## at the water so the big rocks and gravel wash away, leaving one pan load
## of concentrate. Panning a pan load is one minigame instead of one per
## bucket. A little fine gold is lost on the way (gold_kept), and it costs
## some stamina and game time.
## When the player asks to classify (EventBus.classify_requested), takes up
## to buckets_per_pan buckets (more with a better classifier, see
## data/tools.json) and turns them into one pan load in Inventory.
## Numbers live in res://data/classifying.json.

const DATA_PATH: String = "res://data/classifying.json"

var _map: WorldMap
var _modal_open: bool = false

var _buckets_per_pan: int = 0
var _min_buckets: int = 0
var _gold_kept: float = 0.0
var _stamina_cost: float = 0.0
var _hours: float = 0.0
var _requires_water: bool = true


func _ready() -> void:
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	_buckets_per_pan = int(data["buckets_per_pan"])
	_min_buckets = int(data["min_buckets"])
	_gold_kept = float(data["gold_kept"])
	_stamina_cost = float(data["stamina_cost"])
	_hours = float(data["hours"])
	_requires_water = bool(data["requires_water"])

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.classify_requested.connect(_on_classify_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)


func _on_classify_requested(world_position: Vector2) -> void:
	if _map == null or _modal_open:
		return
	var buckets: int = Inventory.get_paydirt_count()
	if buckets < _min_buckets:
		EventBus.classify_failed.emit(
			"You need at least %d buckets of paydirt to classify. Dig some more (Space)." % _min_buckets)
		return
	if _requires_water and not _map.is_near_water(_map.world_to_cell(world_position)):
		EventBus.classify_failed.emit("Stand at the water's edge to classify.")
		return
	if not GameState.use_stamina(_stamina_cost):
		EventBus.classify_failed.emit("Too tired to classify. Rest until tomorrow.")
		return

	var per_pan: int = _buckets_per_pan \
		+ roundi(ToolCatalog.bonus(Inventory.get_tools(), "classify_buckets_bonus"))
	var used: int = mini(per_pan, buckets)
	var grams: float = Inventory.take_paydirt_for_classifying(used)
	Inventory.add_pan_load(grams * _gold_kept)
	GameState.pass_time(_hours)
	EventBus.classified.emit(used)

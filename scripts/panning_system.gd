extends CanvasLayer
## Handles panning. When the player asks to pan (EventBus.pan_requested),
## checks the rules (tin pan, paydirt, standing at the water's edge), takes
## one bucket of paydirt, and runs the PanningMinigame on screen. The share
## of the bucket's hidden gold that survives the minigame goes to Inventory.
## Rules and numbers live in res://data/panning.json.

const DATA_PATH: String = "res://data/panning.json"
const NEIGHBOURS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]

var _data: Dictionary = {}
var _required_tool: String = ""
var _map: WorldMap
var _active: PanningMinigame
var _bucket_grams: float = 0.0


func _ready() -> void:
	layer = 10 # draw above the HUD
	_data = DataLoader.load_json(DATA_PATH)
	_required_tool = str(_data["required_tool"])
	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.pan_requested.connect(_on_pan_requested)


func _on_pan_requested(world_position: Vector2) -> void:
	if _map == null or _active != null:
		return
	if not Inventory.has_tool(_required_tool):
		EventBus.pan_failed.emit("You need a %s to pan." % _required_tool.replace("_", " "))
		return
	if Inventory.get_paydirt_count() == 0:
		EventBus.pan_failed.emit("No paydirt to pan. Dig some first (Space).")
		return
	if not _is_at_water(_map.world_to_cell(world_position)):
		EventBus.pan_failed.emit("Stand at the water's edge to pan.")
		return

	_bucket_grams = Inventory.take_paydirt()
	_active = PanningMinigame.new()
	_active.setup(_data, _bucket_grams)
	_active.finished.connect(_on_minigame_finished)
	add_child(_active)
	EventBus.minigame_started.emit()


func _on_minigame_finished(recovered_fraction: float) -> void:
	var grams: float = _bucket_grams * recovered_fraction
	Inventory.add_gold(grams)
	_active.queue_free()
	_active = null
	EventBus.panned.emit(grams, recovered_fraction)
	EventBus.minigame_ended.emit()


## True if the cell or any of its 8 neighbours is water.
func _is_at_water(cell: Vector2i) -> bool:
	for offset: Vector2i in NEIGHBOURS:
		if _map.is_water(cell + offset):
			return true
	return false

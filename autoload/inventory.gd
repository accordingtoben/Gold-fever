extends Node
## What the player is carrying: gold (in grams), owned tools, and buckets of
## paydirt. Each bucket hides how many grams of gold it holds until panned.
## Every change is announced on EventBus.

var gold_grams: float = 0.0
## Base capacity plus every owned tool's "paydirt_capacity_bonus".
var paydirt_capacity: int = 0
var _base_paydirt_capacity: int = 0
var _tools: Array[String] = []
## Hidden gold content (grams) of each carried bucket of paydirt.
var _paydirt: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	add_to_group("saveable")


## Called by GameState.new_game() with the contents of data/new_game.json.
func new_game(data: Dictionary) -> void:
	gold_grams = float(data["starting_gold_grams"])
	_base_paydirt_capacity = int(data["paydirt_capacity"])
	_paydirt.clear()
	_tools.clear()
	for tool_id: Variant in data["starting_tools"]:
		_tools.append(str(tool_id))
	EventBus.gold_changed.emit(gold_grams)
	EventBus.tools_changed.emit(get_tools())
	_update_capacity()


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "inventory"


func save_state() -> Dictionary:
	return {
		"gold_grams": gold_grams,
		"base_paydirt_capacity": _base_paydirt_capacity,
		"tools": _tools.duplicate(),
		"paydirt": _paydirt.duplicate(),
	}


func load_state(data: Dictionary) -> void:
	gold_grams = float(data["gold_grams"])
	_base_paydirt_capacity = int(data["base_paydirt_capacity"])
	_tools.clear()
	for tool_id: Variant in data["tools"]:
		_tools.append(str(tool_id))
	_paydirt = PackedFloat32Array(data["paydirt"])
	EventBus.gold_changed.emit(gold_grams)
	EventBus.tools_changed.emit(get_tools())
	_update_capacity()


## Recomputes bucket capacity from tools and announces it.
func _update_capacity() -> void:
	paydirt_capacity = _base_paydirt_capacity \
		+ roundi(ToolCatalog.bonus(_tools, "paydirt_capacity_bonus"))
	EventBus.paydirt_changed.emit(get_paydirt_count(), paydirt_capacity)


# --- Gold ---

func add_gold(grams: float) -> void:
	if grams <= 0.0:
		return
	gold_grams += grams
	EventBus.gold_changed.emit(gold_grams)


## Returns false (and changes nothing) if there isn't enough gold.
func remove_gold(grams: float) -> bool:
	if grams <= 0.0 or grams > gold_grams:
		return false
	gold_grams -= grams
	EventBus.gold_changed.emit(gold_grams)
	return true


# --- Paydirt ---

func get_paydirt_count() -> int:
	return _paydirt.size()


func is_paydirt_full() -> bool:
	return _paydirt.size() >= paydirt_capacity


## Adds one bucket holding `grams` of hidden gold. False if buckets are full.
func add_paydirt(grams: float) -> bool:
	if is_paydirt_full():
		return false
	_paydirt.append(maxf(grams, 0.0))
	EventBus.paydirt_changed.emit(get_paydirt_count(), paydirt_capacity)
	return true


## Removes the oldest bucket and returns its hidden gold (grams),
## or -1.0 if there's no paydirt.
func take_paydirt() -> float:
	if _paydirt.is_empty():
		return -1.0
	var grams: float = _paydirt[0]
	_paydirt.remove_at(0)
	EventBus.paydirt_changed.emit(get_paydirt_count(), paydirt_capacity)
	return grams


# --- Tools ---

func has_tool(tool_id: String) -> bool:
	return tool_id in _tools


func add_tool(tool_id: String) -> void:
	if has_tool(tool_id):
		return
	_tools.append(tool_id)
	EventBus.tools_changed.emit(get_tools())
	_update_capacity()


func remove_tool(tool_id: String) -> void:
	if not has_tool(tool_id):
		return
	_tools.erase(tool_id)
	EventBus.tools_changed.emit(get_tools())
	_update_capacity()


## A copy, so callers can't modify the inventory without the signal firing.
func get_tools() -> Array[String]:
	return _tools.duplicate()

extends Node
## What the player is carrying: gold (in grams) and owned tools.
## Every change is announced on EventBus.

var gold_grams: float = 0.0
var _tools: Array[String] = []


## Called by GameState.new_game() with the contents of data/new_game.json.
func new_game(data: Dictionary) -> void:
	gold_grams = float(data["starting_gold_grams"])
	_tools.clear()
	for tool_id: Variant in data["starting_tools"]:
		_tools.append(str(tool_id))
	EventBus.gold_changed.emit(gold_grams)
	EventBus.tools_changed.emit(get_tools())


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


# --- Tools ---

func has_tool(tool_id: String) -> bool:
	return tool_id in _tools


func add_tool(tool_id: String) -> void:
	if has_tool(tool_id):
		return
	_tools.append(tool_id)
	EventBus.tools_changed.emit(get_tools())


func remove_tool(tool_id: String) -> void:
	if not has_tool(tool_id):
		return
	_tools.erase(tool_id)
	EventBus.tools_changed.emit(get_tools())


## A copy, so callers can't modify the inventory without the signal firing.
func get_tools() -> Array[String]:
	return _tools.duplicate()

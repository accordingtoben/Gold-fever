extends Node
## What the player is carrying: gold (in grams), owned tools, buckets of
## paydirt, pan loads (several buckets classified down into one pan), and
## concentrate (pan loads washed through the sluice into one gravel-light pan).
## Each of those hides how many grams of gold it holds until panned.
## Every change is announced on EventBus.

var gold_grams: float = 0.0
## Base capacity plus every owned tool's "paydirt_capacity_bonus".
var paydirt_capacity: int = 0
var _base_paydirt_capacity: int = 0
var _tools: Array[String] = []
## Hidden gold content (grams) of each carried bucket of paydirt.
var _paydirt: PackedFloat32Array = PackedFloat32Array()
## Hidden gold content (grams) of each classified pan load. These are small
## and don't count against bucket capacity.
var _pan_loads: PackedFloat32Array = PackedFloat32Array()
## Hidden gold content (grams) of each concentrate pan from the sluice.
var _concentrates: PackedFloat32Array = PackedFloat32Array()
## Hidden gold locked in each sack of quartz ore (for the arrastra). Sacks
## don't count against bucket capacity; the arrastra sets their own limit.
var _ore: PackedFloat32Array = PackedFloat32Array()
## Owned tools that are out working somewhere (the mule hitched to the
## arrastra): they don't add their carrying bonus while away.
var _away: Array[String] = []


func _ready() -> void:
	add_to_group("saveable")


## Called by GameState.new_game() with the contents of data/new_game.json.
func new_game(data: Dictionary) -> void:
	gold_grams = float(data["starting_gold_grams"])
	_base_paydirt_capacity = int(data["paydirt_capacity"])
	_paydirt.clear()
	_pan_loads.clear()
	EventBus.pan_loads_changed.emit(0)
	_concentrates.clear()
	EventBus.concentrates_changed.emit(0)
	_ore.clear()
	EventBus.ore_changed.emit(0)
	_away.clear()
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
		"pan_loads": _pan_loads.duplicate(),
		"concentrates": _concentrates.duplicate(),
		"ore": _ore.duplicate(),
	}


func load_state(data: Dictionary) -> void:
	gold_grams = float(data["gold_grams"])
	_base_paydirt_capacity = int(data["base_paydirt_capacity"])
	_tools.clear()
	for tool_id: Variant in data["tools"]:
		_tools.append(str(tool_id))
	_paydirt = PackedFloat32Array(data["paydirt"])
	_pan_loads = PackedFloat32Array(data.get("pan_loads", [])) # older saves have none
	EventBus.pan_loads_changed.emit(_pan_loads.size())
	_concentrates = PackedFloat32Array(data.get("concentrates", []))
	EventBus.concentrates_changed.emit(_concentrates.size())
	_ore = PackedFloat32Array(data.get("ore", []))
	_away.clear() # the arrastra (loaded after this) hitches the mule up again
	EventBus.ore_changed.emit(_ore.size())
	EventBus.gold_changed.emit(gold_grams)
	EventBus.tools_changed.emit(get_tools())
	_update_capacity()


## Recomputes bucket capacity from tools and announces it.
func _update_capacity() -> void:
	var with_you: Array[String] = []
	for tool_id: String in _tools:
		if not tool_id in _away:
			with_you.append(tool_id)
	paydirt_capacity = _base_paydirt_capacity + roundi(ToolCatalog.bonus(with_you, "paydirt_capacity_bonus"))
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


# --- Pan loads (classified paydirt) ---

func get_pan_load_count() -> int:
	return _pan_loads.size()


## Takes up to `buckets` of the oldest paydirt and returns their combined
## hidden gold, or -1.0 if there's no paydirt. Pair with add_pan_load().
func take_paydirt_for_classifying(buckets: int) -> float:
	if _paydirt.is_empty():
		return -1.0
	var grams: float = 0.0
	for i: int in mini(buckets, _paydirt.size()):
		grams += _paydirt[0]
		_paydirt.remove_at(0)
	EventBus.paydirt_changed.emit(get_paydirt_count(), paydirt_capacity)
	return grams


func add_pan_load(grams: float) -> void:
	_pan_loads.append(maxf(grams, 0.0))
	EventBus.pan_loads_changed.emit(_pan_loads.size())


## Removes the oldest pan load and returns its hidden gold (grams),
## or -1.0 if there are none.
func take_pan_load() -> float:
	if _pan_loads.is_empty():
		return -1.0
	var grams: float = _pan_loads[0]
	_pan_loads.remove_at(0)
	EventBus.pan_loads_changed.emit(_pan_loads.size())
	return grams


## Takes every pan load and returns their combined hidden gold (0 if none).
func take_all_pan_loads() -> float:
	var grams: float = 0.0
	for g: float in _pan_loads:
		grams += g
	_pan_loads.clear()
	EventBus.pan_loads_changed.emit(0)
	return grams


# --- Concentrate (from the sluice) ---

func get_concentrate_count() -> int:
	return _concentrates.size()


func add_concentrate(grams: float) -> void:
	_concentrates.append(maxf(grams, 0.0))
	EventBus.concentrates_changed.emit(_concentrates.size())


## Removes the oldest concentrate pan and returns its hidden gold (grams),
## or -1.0 if there are none.
func take_concentrate() -> float:
	if _concentrates.is_empty():
		return -1.0
	var grams: float = _concentrates[0]
	_concentrates.remove_at(0)
	EventBus.concentrates_changed.emit(_concentrates.size())
	return grams


# --- Quartz ore (for the arrastra) ---

func get_ore_count() -> int:
	return _ore.size()


func add_ore(grams: float) -> void:
	_ore.append(maxf(grams, 0.0))
	EventBus.ore_changed.emit(_ore.size())


## Removes the oldest sack and returns its locked gold (grams), or -1.0.
func take_ore() -> float:
	if _ore.is_empty():
		return -1.0
	var grams: float = _ore[0]
	_ore.remove_at(0)
	EventBus.ore_changed.emit(_ore.size())
	return grams


# --- Tools ---

## Marks an owned tool as out working (true) or back with you (false).
## Not saved here: whatever sent it away restores it on load.
func set_tool_away(tool_id: String, away: bool) -> void:
	if away and not tool_id in _away:
		_away.append(tool_id)
	elif not away:
		_away.erase(tool_id)
	EventBus.tools_changed.emit(get_tools())
	_update_capacity()


func is_tool_away(tool_id: String) -> bool:
	return tool_id in _away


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

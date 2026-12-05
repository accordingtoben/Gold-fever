class_name ToolCatalog
extends RefCounted
## Read-only access to res://data/tools.json: what each tool is, what it
## costs, and how it changes the game.
##
## Each tool has a "kind" (pan, shovel, ...). Systems check for a kind, not a
## specific tool, so upgrades keep working. Tool "stats" either multiply a
## base number ("..._multiplier", default 1) or add to it ("..._bonus",
## default 0); the base numbers stay in dig.json / panning.json / new_game.json.
## Functions take the owned tool list (Inventory.get_tools()) as an argument.

const DATA_PATH: String = "res://data/tools.json"

static var _tools: Dictionary = {}


static func get_info(tool_id: String) -> Dictionary:
	return _data().get(tool_id, {})


static func display_name(tool_id: String) -> String:
	return str(get_info(tool_id).get("name", tool_id))


## The base price from tools.json.
static func price(tool_id: String) -> int:
	return int(get_info(tool_id).get("price", 0))


## What the store charges today: the base price scaled by the town tier.
static func store_price(tool_id: String) -> int:
	return TownTier.get_price(price(tool_id))


## The town tier a tool needs before the store stocks it (1 if not set).
static func tier(tool_id: String) -> int:
	return int(get_info(tool_id).get("tier", 1))


## True if any owned tool is of this kind.
static func has_kind(owned: Array[String], kind: String) -> bool:
	for tool_id: String in owned:
		if str(get_info(tool_id).get("kind", "")) == kind:
			return true
	return false


## Product of every owned tool's `key` stat (1.0 if none have it).
static func multiplier(owned: Array[String], key: String) -> float:
	var result: float = 1.0
	for tool_id: String in owned:
		result *= float(_stats(tool_id).get(key, 1.0))
	return result


## Sum of every owned tool's `key` stat (0.0 if none have it).
static func bonus(owned: Array[String], key: String) -> float:
	var result: float = 0.0
	for tool_id: String in owned:
		result += float(_stats(tool_id).get(key, 0.0))
	return result


## Tools the store can sell right now: priced, not owned, stocked at the
## current town tier, and whose "requires" tool (if any) is owned.
## In tools.json order.
static func shop_items(owned: Array[String]) -> Array[String]:
	var items: Array[String] = []
	for tool_id: String in _data():
		var info: Dictionary = get_info(tool_id)
		if price(tool_id) <= 0 or tool_id in owned or not TownTier.is_tier_unlocked(tier(tool_id)):
			continue
		var required: String = str(info.get("requires", ""))
		if required != "" and not required in owned:
			continue
		items.append(tool_id)
	return items


static func _stats(tool_id: String) -> Dictionary:
	return get_info(tool_id).get("stats", {})


static func _data() -> Dictionary:
	if _tools.is_empty():
		_tools = DataLoader.load_json(DATA_PATH)
	return _tools

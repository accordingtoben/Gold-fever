extends Node
## Survival and health: food, scurvy, rest and quicksilver poisoning.
## Register as an autoload named "Health" (Project Settings > Autoload),
## above SaveGame. No class_name: it would clash with the autoload name.
##
## Every morning (GameState.advance_day calls new_day) you eat one meal:
## fresh food if you have any (it also cures scurvy a little), otherwise a
## ration. No food and you go hungry. Each condition is a number that
## builds up, and passing a symptom level in data/health.json (or
## data/quicksilver.json for quicksilver) costs stamina: rest can't give
## it all back (GameState.stamina_limit).
##   hunger      - days in a row without food; any meal resets it.
##   scurvy      - days without fresh food; each fresh meal takes
##                 fresh_cures_scurvy_days off.
##   rest        - rough nights in a row (the stable, passing out); a bed or
##                 your tent resets it. A bed also speeds up getting over
##                 quicksilver poisoning.
##   quicksilver - poisoning from retorting amalgam (water wheel rig); it
##                 wears off a little each day.
## Food is bought at the general store (TownSystem). Everything is saved.

const DATA_PATH: String = "res://data/health.json"
const QUICKSILVER_PATH: String = "res://data/quicksilver.json"
const CONDITIONS: Array[String] = ["hunger", "scurvy", "rest", "quicksilver"]

## Days of plain food and of fresh food carried.
var rations: int = 0
var fresh: int = 0

var _data: Dictionary = {}
var _quicksilver: Dictionary = {}
## How far along each condition is (see CONDITIONS).
var _levels: Dictionary = {}
## This morning's breakfast and health news, for the morning card.
var morning_report: String = ""


func _ready() -> void:
	add_to_group("saveable")
	_load_data()


## GameState.new_game() may call in before this node's _ready.
func _load_data() -> void:
	if _data.is_empty():
		_data = DataLoader.load_json(DATA_PATH)
		_quicksilver = DataLoader.load_json(QUICKSILVER_PATH)


func new_game() -> void:
	_load_data()
	rations = int(_data["starting_rations"])
	fresh = int(_data["starting_fresh"])
	_levels.clear()
	for condition: String in CONDITIONS:
		_levels[condition] = 0.0
	morning_report = ""
	EventBus.health_changed.emit()


# --- Reading it ---

func get_level(condition: String) -> float:
	return float(_levels.get(condition, 0.0))


## The worst symptom reached for a condition, as its data dictionary, or {}.
func get_symptom(condition: String) -> Dictionary:
	var worst: Dictionary = {}
	for level: Dictionary in _symptom_list(condition):
		if get_level(condition) >= float(level["at"]):
			worst = level
	return worst


## The names of every symptom you have now ("hungry", "sore gums"...).
func get_symptoms() -> PackedStringArray:
	var names := PackedStringArray()
	for condition: String in CONDITIONS:
		var symptom: Dictionary = get_symptom(condition)
		if not symptom.is_empty():
			names.append(str(symptom["name"]))
	return names


## Share of your stamina rest can't give back (0 = healthy).
func stamina_penalty() -> float:
	var total: float = 0.0
	for condition: String in CONDITIONS:
		total += float(get_symptom(condition).get("stamina_penalty", 0.0))
	return minf(total, float(_data["max_total_stamina_penalty"]))


func _symptom_list(condition: String) -> Array:
	return _condition(condition).get("symptoms", [])


## A condition's data: quicksilver's lives in quicksilver.json.
func _condition(condition: String) -> Dictionary:
	if condition == "quicksilver":
		return _quicksilver
	return _data["conditions"][condition]


# --- A new day ---

## Called by GameState.advance_day() each morning, with where you slept
## ("bed", "tent", "stable", "rough", or "" for the debug key).
func new_day(slept_in: String) -> void:
	_load_data()
	var before: Dictionary = _all_symptoms()
	var lines: PackedStringArray = []

	# Breakfast.
	if fresh > 0:
		fresh -= 1
		_levels["hunger"] = 0.0
		_levels["scurvy"] = maxf(get_level("scurvy") - float(_data["fresh_cures_scurvy_days"]), 0.0)
		lines.append("You breakfast on potatoes and onions.")
	elif rations > 0:
		rations -= 1
		_levels["hunger"] = 0.0
		_levels["scurvy"] = get_level("scurvy") + 1.0
		if rations == 0:
			lines.append("You eat the last of your salt pork and beans. Buy more food at the general store.")
		else:
			lines.append("You eat salt pork and beans (%d day%s of food left)." % [rations, "" if rations == 1 else "s"])
	else:
		_levels["hunger"] = get_level("hunger") + 1.0
		_levels["scurvy"] = get_level("scurvy") + 1.0

	# The night's sleep.
	var rest: Dictionary = _data["rest"].get(slept_in, {})
	if not rest.is_empty():
		_levels["rest"] = 0.0 if bool(rest["proper_rest"]) else get_level("rest") + 1.0
	var recovery: float = float(rest.get("illness_recovery_multiplier", 1.0))
	_levels["quicksilver"] = maxf(get_level("quicksilver") - float(_quicksilver["exposure_recovery_per_day"]) * recovery, 0.0)

	lines.append_array(_changes_since(before))
	morning_report = " ".join(lines)
	# A frame late, so it isn't covered by "You wake rested" and the like.
	if morning_report != "":
		EventBus.message.emit.call_deferred(morning_report)
	EventBus.health_changed.emit()


## What each condition's symptom is now (condition -> name, "" if none).
func _all_symptoms() -> Dictionary:
	var now: Dictionary = {}
	for condition: String in CONDITIONS:
		now[condition] = str(get_symptom(condition).get("name", ""))
	return now


## Warnings for symptoms that set in or got worse, and news of ones that
## eased or went away. Worse ones also go out as health_worsened.
func _changes_since(before: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for condition: String in CONDITIONS:
		var was: String = str(before.get(condition, ""))
		var symptom: Dictionary = get_symptom(condition)
		var now: String = str(symptom.get("name", ""))
		if now == was:
			continue
		if _rank(condition, now) > _rank(condition, was):
			lines.append(str(symptom["warning"]))
			EventBus.health_worsened.emit(now)
		else:
			lines.append(str(_condition(condition).get("recovered" if now == "" else "easing", "You're feeling better.")))
	return lines


func _rank(condition: String, symptom_name: String) -> int:
	var list: Array = _symptom_list(condition)
	for i: int in list.size():
		if str(list[i]["name"]) == symptom_name:
			return i + 1
	return 0


# --- Food ---

## How many more of each you can carry.
func room_for_rations() -> int:
	return int(_data["max_rations"]) - rations


func room_for_fresh() -> int:
	return int(_data["max_fresh"]) - fresh


func get_provisions() -> Array:
	_load_data()
	return _data["provisions"]


## Adds food (up to what you can carry).
func add_food(ration_days: int, fresh_days: int) -> void:
	rations = mini(rations + ration_days, int(_data["max_rations"]))
	fresh = mini(fresh + fresh_days, int(_data["max_fresh"]))
	EventBus.health_changed.emit()


# --- Quicksilver ---

## Cooking quicksilver off `grams` of amalgamated gold: the fumes poison you
## a little. Warns when you reach a worse symptom.
func add_quicksilver_exposure(grams: float) -> void:
	var before: Dictionary = _all_symptoms()
	_levels["quicksilver"] = minf(get_level("quicksilver") + grams * float(_quicksilver["exposure_per_gram_retorted"]),
		float(_quicksilver["exposure_max"]))
	var lines: PackedStringArray = _changes_since(before)
	if not lines.is_empty():
		EventBus.message.emit(" ".join(lines))
	EventBus.health_changed.emit()


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "health"


func save_state() -> Dictionary:
	return { "rations": rations, "fresh": fresh, "levels": _levels.duplicate() }


func load_state(data: Dictionary) -> void:
	morning_report = ""
	rations = int(data.get("rations", 0))
	fresh = int(data.get("fresh", 0))
	var saved: Dictionary = data.get("levels", {})
	for condition: String in CONDITIONS:
		_levels[condition] = float(saved.get(condition, 0.0))
	EventBus.health_changed.emit()

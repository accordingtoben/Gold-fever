extends Node
## The prospector's journal: what you did each day. Register as an autoload
## named "Journal" (Project Settings > Autoload), below Health and above
## SaveGame. No class_name: it would clash with the autoload name.
##
## It listens to EventBus and keeps, for every day:
##   stats    - running numbers (gold found, buckets dug, spots tested...);
##              which ones there are and how they're shown is set in
##              data/journal.json "sections".
##   entries  - notable things with the time they happened ("09:12 Good
##              colour, 120 yards east of town", "Bought a Rocker ($60)").
##   notes    - whatever the player types in for that day.
##   slept    - where the day ended (GameState.advance_day calls end_day).
## The JournalWindow (J) shows it. Everything is saved with the game, and a
## new game starts a fresh journal.
##
## Loading a save fires lots of "changed" signals while the world is
## rebuilt; the journal ignores everything until the frame after the world
## is ready (_tracking), so a load isn't mistaken for a day's work.

const DATA_PATH: String = "res://data/journal.json"
const PROSPECTING_PATH: String = "res://data/prospecting.json"
const COMPASS: Array[String] = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]

## One Dictionary per day, oldest first: { "day", "stats", "entries",
## "notes", "slept", "gold_price" }.
var _days: Array[Dictionary] = []
var _data: Dictionary = {}
var _bands: Array = []
var _map: WorldMap
var _tracking: bool = false
var _last_money: int = 0
var _last_fund: int = 0
var _last_position: Variant = null # Vector2 or null
## Squares already written up today (so a clue isn't logged twice).
var _logged_cells: Dictionary = {}


func _ready() -> void:
	add_to_group("saveable")
	_load_data()
	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.world_ready.connect(_on_world_ready)
	EventBus.day_changed.connect(func(_day: int) -> void: _logged_cells.clear())

	EventBus.panned.connect(_on_panned)
	EventBus.dry_washed.connect(func(grams: float) -> void:
		_add("gold_found", grams)
		_add("gold_dry_washed", grams)
		_add("dry_washes", 1))
	EventBus.gold_sold.connect(func(grams: float, dollars: int) -> void:
		_add("gold_sold", grams)
		_add("money_earned", dollars)
		_log("Sold %.2f g of gold for $%d." % [grams, dollars]))
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.town_fund_changed.connect(_on_fund_changed)
	EventBus.sampled.connect(_on_sampled)
	EventBus.dug.connect(func(_cell: Vector2i) -> void: _add("buckets_dug", 1))
	EventBus.coyote_run_finished.connect(func(buckets: int) -> void: _add("coyote_buckets", buckets))
	EventBus.ore_dug.connect(func(_cell: Vector2i) -> void: _add("ore_dug", 1))
	EventBus.ditch_dug.connect(func(_cell: Vector2i, dug: bool) -> void:
		if dug:
			_add("ditch_squares", 1))
	EventBus.classified.connect(func(buckets: int) -> void: _add("buckets_classified", buckets))
	EventBus.rocker_finished.connect(func(_caught: float) -> void: _add("rocker_runs", 1))
	EventBus.sluice_ran.connect(func(loads: int) -> void: _add("sluice_loads", loads))
	EventBus.long_tom_ran.connect(func(buckets: int) -> void: _add("long_tom_buckets", buckets))
	EventBus.water_wheel_loaded.connect(func(buckets: int) -> void: _add("water_wheel_buckets", buckets))
	EventBus.arrastra_loaded.connect(func(sacks: int) -> void: _add("arrastra_sacks", sacks))
	EventBus.player_moved.connect(_on_player_moved)

	EventBus.tool_bought.connect(func(tool_id: String) -> void:
		_log("Bought: %s ($%d)." % [ToolCatalog.display_name(tool_id), ToolCatalog.store_price(tool_id)]))
	EventBus.food_bought.connect(_on_food_bought)
	EventBus.tier_changed.connect(func(_tier: int, tier_name: String) -> void:
		_log("The town has grown: it's a %s now!" % tier_name))
	EventBus.milestone_completed.connect(func(milestone_id: String) -> void:
		_log("Milestone: %s." % milestone_id.replace("_", " ").capitalize()))
	EventBus.health_worsened.connect(func(symptom: String) -> void:
		_log("Feeling poorly: %s." % symptom))
	EventBus.coyote_caved_in.connect(func() -> void: _log("Your coyote hole caved in!"))
	EventBus.tent_pitched.connect(_log_placed.bind("Pitched your tent"))
	EventBus.sluice_placed.connect(_log_placed.bind("Set up the sluice box"))
	EventBus.rocker_placed.connect(_log_placed.bind("Set up the rocker"))
	EventBus.long_tom_placed.connect(_log_placed.bind("Set up the long tom"))
	EventBus.water_wheel_placed.connect(_log_placed.bind("Built the water wheel"))
	EventBus.arrastra_placed.connect(_log_placed.bind("Built the arrastra"))
	EventBus.coyote_sunk.connect(_log_placed.bind("Sank a coyote hole"))


## GameState.new_game() may call in before this node's _ready.
func _load_data() -> void:
	if _data.is_empty():
		_data = DataLoader.load_json(DATA_PATH)
		_bands = DataLoader.load_json(PROSPECTING_PATH).get("bands", [])


func new_game() -> void:
	_load_data()
	_tracking = false
	_days.clear()
	_logged_cells.clear()


# --- Reading it (JournalWindow) ---

## Every day written so far, oldest first. Today is the last one.
func get_days() -> Array[Dictionary]:
	_today()
	return _days


func get_sections() -> Array:
	_load_data()
	return _data["sections"]


## What the slept-in code means ("tent" -> "Slept in your tent.").
func slept_text(slept_in: String) -> String:
	return str(_data["slept"].get(slept_in, ""))


## The name of a sample reading by rank (1 = the lowest band).
func sample_name(rank: int) -> String:
	if rank <= 0 or rank > _bands.size():
		return ""
	return str(_bands[rank - 1]["name"])


## Every day's numbers added up (biggest-is-best ones, like the best pan,
## take the best day instead).
func get_totals() -> Dictionary:
	var totals: Dictionary = {}
	for entry: Dictionary in get_days():
		var stats: Dictionary = entry["stats"]
		for key: String in stats:
			if key in ["best_pan", "best_sample"]:
				totals[key] = maxf(float(totals.get(key, 0.0)), float(stats[key]))
			else:
				totals[key] = float(totals.get(key, 0.0)) + float(stats[key])
	return totals


## The day with the most gold found: { "day", "grams" }, or {} if none yet.
func get_best_day() -> Dictionary:
	var best: Dictionary = {}
	for entry: Dictionary in get_days():
		var grams: float = float(entry["stats"].get("gold_found", 0.0))
		if grams > 0.0 and grams > float(best.get("grams", 0.0)):
			best = { "day": int(entry["day"]), "grams": grams }
	return best


func set_notes(day: int, text: String) -> void:
	for entry: Dictionary in _days:
		if int(entry["day"]) == day:
			entry["notes"] = text


# --- Keeping it ---

## GameState.advance_day() calls this just before the new day starts.
func end_day(slept_in: String) -> void:
	_today()["slept"] = slept_in


## Today's page, started if it doesn't exist yet.
func _today() -> Dictionary:
	if _days.is_empty() or int(_days[-1]["day"]) != GameState.day:
		_days.append({
			"day": GameState.day,
			"stats": {},
			"entries": [],
			"notes": "",
			"slept": "",
			"gold_price": GameState.gold_price,
		})
	return _days[-1]


func _add(key: String, amount: float) -> void:
	if not _tracking:
		return
	var stats: Dictionary = _today()["stats"]
	stats[key] = float(stats.get(key, 0.0)) + amount


## Keeps the larger of today's value and `value` (best pan, best sample).
func _best(key: String, value: float) -> void:
	if not _tracking:
		return
	var stats: Dictionary = _today()["stats"]
	stats[key] = maxf(float(stats.get(key, 0.0)), value)


## Writes a line in today's entries, stamped with the time of day.
func _log(text: String) -> void:
	if not _tracking:
		return
	var entries: Array = _today()["entries"]
	if entries.size() >= int(_data["max_entries_per_day"]):
		return
	entries.append({ "hour": GameState.time_of_day, "text": text })


# --- What happened ---

func _on_world_ready() -> void:
	_tracking = false
	_start_tracking.call_deferred()


## After a load has settled: remember where things stand, then count.
func _start_tracking() -> void:
	_last_money = GameState.money
	_last_fund = TownTier.town_fund
	_last_position = null
	_tracking = true
	_today()


func _on_panned(grams: float, _fraction: float) -> void:
	_add("gold_found", grams)
	_add("gold_panned", grams)
	_add("pans", 1)
	_best("best_pan", grams)


func _on_money_changed(amount: int) -> void:
	if _tracking and amount < _last_money:
		_add("money_spent", _last_money - amount)
	_last_money = amount


func _on_fund_changed(total: int) -> void:
	if _tracking and total > _last_fund:
		_add("town_fund", total - _last_fund)
		_log("Gave $%d to the Town Fund." % (total - _last_fund))
	_last_fund = total


func _on_sampled(cell: Vector2i, reading: String, clue: String) -> void:
	_add("samples", 1)
	var rank: int = _sample_rank(reading)
	_best("best_sample", rank)
	if clue != "":
		_add("clues", 1)
	# Good readings and clues get a line (once per spot a day).
	var notable: bool = rank >= int(_data["notable_sample_rank"])
	if (notable or clue != "") and not _logged_cells.has(cell):
		_logged_cells[cell] = true
		var text: String = "Soil sample %s: %s" % [_where(cell), reading]
		if clue != "":
			text += " (you noticed %s)" % clue
		_log(text if text.ends_with("!") or text.ends_with(")") else text + ".")


## 1 for the lowest reading band in data/prospecting.json, up to the
## richest; 0 if the reading isn't one of them.
func _sample_rank(reading: String) -> int:
	for i: int in range(_bands.size() - 1, -1, -1):
		if reading.begins_with(str(_bands[i]["name"])):
			return i + 1
	return 0


func _on_food_bought(food_id: String) -> void:
	for food: Dictionary in Health.get_provisions():
		if str(food["id"]) == food_id:
			_log("Bought food: %s." % food["name"])


func _log_placed(cell: Vector2i, what: String) -> void:
	_log("%s %s." % [what, _where(cell)])


func _on_player_moved(world_position: Vector2, _facing: Vector2) -> void:
	if _map == null:
		return
	if _last_position != null:
		var step: float = world_position.distance_to(_last_position as Vector2)
		# Sleeping, passing out or loading moves you in one jump: not a walk.
		if step < float(_data["ignore_jump_pixels"]):
			_add("yards_walked", step / float(_map.tile_px) * float(_data["yards_per_square"]))
	_last_position = world_position


## "120 yards east of town", measured from the middle of town.
func _where(cell: Vector2i) -> String:
	if _map == null:
		return "somewhere"
	var offset := Vector2(cell - _map.town_center_cell())
	var yards: int = roundi(offset.length() * float(_data["yards_per_square"]) / 10.0) * 10
	if offset.length() < 4.0:
		return "in town"
	# Screen y grows downward, so a positive angle turns south.
	var sector: int = posmod(roundi(offset.angle() / (PI / 4.0)), 8)
	return "%d yards %s of town" % [yards, COMPASS[sector]]


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "journal"


func save_state() -> Dictionary:
	return { "days": _days.duplicate(true) }


func load_state(data: Dictionary) -> void:
	_days.clear()
	for entry: Variant in data.get("days", []):
		_days.append(entry as Dictionary)

extends Node
## Run-wide state that isn't carried by the player: money, the day count,
## the time of day, stamina, and the gold price. Owns starting a new game,
## which also resets Inventory. Must be listed AFTER Inventory in the
## Autoload list.
##
## The clock runs while you play; panning slows it (panning_time_scale) and
## shop windows pause it (EventBus.clock_paused). Rest before collapse_hour, or
## you pass out and wake in town the next morning with only part of your
## stamina back. If that happens mid-pan, the collapse waits until the pan
## is done. See data/time.json.

const NEW_GAME_PATH: String = "res://data/new_game.json"
const ECONOMY_PATH: String = "res://data/economy.json"
const TIME_PATH: String = "res://data/time.json"

var money: int = 0
var day: int = 1
var stamina: float = 0.0
var stamina_max: float = 0.0
## Dollars paid per gram at the assay office (before the fee). Drifts daily.
var gold_price: float = 0.0
## Contents of data/economy.json, for other systems (assay fee, lodging).
var economy: Dictionary = {}
## Hours since midnight, e.g. 13.5 = 1:30 pm.
var time_of_day: float = 0.0

var _rng := RandomNumberGenerator.new()
var _time: Dictionary = {}
var _clock_paused: bool = false
var _modal_open: bool = false
var _last_minute: int = -1


func _ready() -> void:
	_rng.randomize()
	add_to_group("saveable")
	_time = DataLoader.load_json(TIME_PATH)
	EventBus.clock_paused.connect(func(paused: bool) -> void: _clock_paused = paused)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)
	# A scene reload (load / new game) can happen with a window open; the
	# new world starts unpaused.
	EventBus.world_ready.connect(_on_world_ready)
	# Start fresh; if there's a save, SaveGame overwrites this once the
	# world is ready.
	new_game()


func new_game() -> void:
	var data: Dictionary = DataLoader.load_json(NEW_GAME_PATH)
	economy = DataLoader.load_json(ECONOMY_PATH)
	money = int(data["starting_money"])
	day = int(data["starting_day"])
	stamina_max = float(data["stamina_max"])
	stamina = stamina_max
	gold_price = float(economy["gold_price_start"])
	time_of_day = float(_time["day_start_hour"])
	Inventory.new_game(data)
	TownTier.new_game()
	Health.new_game()
	Journal.new_game()
	_announce_all()
	EventBus.new_game_started.emit()


func _announce_all() -> void:
	EventBus.money_changed.emit(money)
	EventBus.day_changed.emit(day)
	EventBus.stamina_changed.emit(stamina, stamina_max)
	EventBus.gold_price_changed.emit(gold_price)
	_announce_time()


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "game_state"


func save_state() -> Dictionary:
	return {
		"money": money,
		"day": day,
		"stamina": stamina,
		"stamina_max": stamina_max,
		"gold_price": gold_price,
		"time_of_day": time_of_day,
	}


func load_state(data: Dictionary) -> void:
	money = int(data["money"])
	day = int(data["day"])
	stamina = float(data["stamina"])
	stamina_max = float(data["stamina_max"])
	gold_price = float(data["gold_price"])
	time_of_day = float(data.get("time_of_day", _time["day_start_hour"]))
	_announce_all()


# --- Money ---

func add_money(amount: int) -> void:
	if amount <= 0:
		return
	money += amount
	EventBus.money_changed.emit(money)


## Returns false (and changes nothing) if the player can't afford it.
func spend_money(amount: int) -> bool:
	if amount <= 0 or amount > money:
		return false
	money -= amount
	EventBus.money_changed.emit(money)
	return true


# --- Stamina ---

## Returns false (and changes nothing) if there isn't enough stamina.
func use_stamina(amount: float) -> bool:
	if amount > stamina:
		return false
	stamina -= amount
	EventBus.stamina_changed.emit(stamina, stamina_max)
	return true


func restore_stamina() -> void:
	stamina = stamina_limit()
	EventBus.stamina_changed.emit(stamina, stamina_max)


## The most stamina rest can give back: less while hungry, sick or worn
## out (see Health).
func stamina_limit() -> float:
	return stamina_max * (1.0 - Health.stamina_penalty())


# --- Time ---

func _on_world_ready() -> void:
	_clock_paused = false
	_modal_open = false


func _process(delta: float) -> void:
	if _clock_paused:
		return
	var collapse_hour: float = float(_time["collapse_hour"])
	# The only modal that doesn't pause the clock is the panning minigame.
	var scale: float = float(_time["panning_time_scale"]) if _modal_open else 1.0
	time_of_day += delta * scale / float(_time["real_seconds_per_game_hour"])
	if time_of_day >= collapse_hour:
		if _modal_open:
			time_of_day = collapse_hour # hold at midnight until the pan ends
		else:
			_collapse()
			return
	# Announce once per in-game minute, not every frame.
	var minute: int = floori(time_of_day * 60.0)
	if minute != _last_minute:
		_announce_time()


## Skips the clock forward (debug, and anything that takes time).
func pass_time(hours: float) -> void:
	time_of_day = minf(time_of_day + hours, float(_time["collapse_hour"]) - 0.001)
	_announce_time()


## A new day: morning, breakfast and how you slept (Health: "bed",
## "tent", "stable", "rough", or "" for the debug key), stamina restored
## as far as your health allows, and the gold price moves.
func advance_day(slept_in: String = "") -> void:
	Journal.end_day(slept_in)
	day += 1
	time_of_day = float(_time["day_start_hour"])
	Health.new_day(slept_in)
	EventBus.day_changed.emit(day)
	_announce_time()
	restore_stamina()
	_drift_gold_price()


## Slept until morning somewhere rougher than a bed: a new day, with
## `stamina_fraction` of full stamina.
func rest_until_morning(stamina_fraction: float, slept_in: String = "tent") -> void:
	advance_day(slept_in)
	stamina = stamina_limit() * clampf(stamina_fraction, 0.0, 1.0)
	EventBus.stamina_changed.emit(stamina, stamina_max)


## How much stamina a nap of `hours` would give back: `per_hour` of your
## stamina limit for each hour, but never past `max_fraction` of the limit
## (a nap is no night's sleep). 0 if you're too rested to gain anything.
func nap_gain(hours: float, per_hour: float, max_fraction: float) -> float:
	var limit: float = stamina_limit()
	var room: float = maxf(limit * max_fraction - stamina, 0.0)
	return minf(limit * per_hour * hours, room)


## True if a nap of `hours` would end before you'd pass out.
func has_time_for_nap(hours: float) -> bool:
	return time_of_day + hours < float(_time["collapse_hour"])


## Naps for `hours` (the same day): the clock moves on and you get
## nap_gain() back. Returns the stamina gained.
func nap(hours: float, per_hour: float, max_fraction: float) -> float:
	var gained: float = nap_gain(hours, per_hour, max_fraction)
	pass_time(hours)
	stamina += gained
	EventBus.stamina_changed.emit(stamina, stamina_max)
	return gained


## Stayed out past collapse_hour: next morning in town, short on stamina.
func _collapse() -> void:
	advance_day("rough")
	stamina = stamina_limit() * float(_time["collapse_stamina_fraction"])
	EventBus.stamina_changed.emit(stamina, stamina_max)
	EventBus.passed_out.emit()
	EventBus.save_requested.emit()


func _announce_time() -> void:
	_last_minute = floori(time_of_day * 60.0)
	EventBus.time_changed.emit(time_of_day)


# --- Gold price ---

## Random daily move, gently pulled back toward the long-run mean.
func _drift_gold_price() -> void:
	var mean: float = float(economy["gold_price_mean"])
	gold_price *= 1.0 + _rng.randfn(0.0, float(economy["daily_volatility"]))
	gold_price += float(economy["mean_reversion"]) * (mean - gold_price)
	gold_price = clampf(gold_price, float(economy["gold_price_min"]), float(economy["gold_price_max"]))
	EventBus.gold_price_changed.emit(gold_price)

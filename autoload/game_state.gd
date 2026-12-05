extends Node
## Run-wide state that isn't carried by the player: money, the day count,
## stamina, and the gold price. Owns starting a new game, which also resets
## Inventory. Must be listed AFTER Inventory in the Autoload list.

const NEW_GAME_PATH: String = "res://data/new_game.json"
const ECONOMY_PATH: String = "res://data/economy.json"

var money: int = 0
var day: int = 1
var stamina: float = 0.0
var stamina_max: float = 0.0
## Dollars paid per gram at the assay office (before the fee). Drifts daily.
var gold_price: float = 0.0
## Contents of data/economy.json, for other systems (assay fee, lodging).
var economy: Dictionary = {}

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("saveable")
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
	Inventory.new_game(data)
	_announce_all()
	EventBus.new_game_started.emit()


func _announce_all() -> void:
	EventBus.money_changed.emit(money)
	EventBus.day_changed.emit(day)
	EventBus.stamina_changed.emit(stamina, stamina_max)
	EventBus.gold_price_changed.emit(gold_price)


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
	}


func load_state(data: Dictionary) -> void:
	money = int(data["money"])
	day = int(data["day"])
	stamina = float(data["stamina"])
	stamina_max = float(data["stamina_max"])
	gold_price = float(data["gold_price"])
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
	stamina = stamina_max
	EventBus.stamina_changed.emit(stamina, stamina_max)


# --- Time ---

## A new day: stamina is fully restored (a night's sleep) and the gold
## price moves.
func advance_day() -> void:
	day += 1
	EventBus.day_changed.emit(day)
	restore_stamina()
	_drift_gold_price()


# --- Gold price ---

## Random daily move, gently pulled back toward the long-run mean.
func _drift_gold_price() -> void:
	var mean: float = float(economy["gold_price_mean"])
	gold_price *= 1.0 + _rng.randfn(0.0, float(economy["daily_volatility"]))
	gold_price += float(economy["mean_reversion"]) * (mean - gold_price)
	gold_price = clampf(gold_price, float(economy["gold_price_min"]), float(economy["gold_price_max"]))
	EventBus.gold_price_changed.emit(gold_price)

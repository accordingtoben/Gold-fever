extends Node
## Run-wide state that isn't carried by the player: money and the day count.
## Owns starting a new game, which also resets Inventory.
## Must be listed AFTER Inventory in the Autoload list.

const NEW_GAME_PATH: String = "res://data/new_game.json"

var money: int = 0
var day: int = 1


func _ready() -> void:
	# Until save/load (step 9) exists, every launch is a new game.
	new_game()


func new_game() -> void:
	var data: Dictionary = DataLoader.load_json(NEW_GAME_PATH)
	money = int(data["starting_money"])
	day = int(data["starting_day"])
	Inventory.new_game(data)
	EventBus.money_changed.emit(money)
	EventBus.day_changed.emit(day)
	EventBus.new_game_started.emit()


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


# --- Time ---

func advance_day() -> void:
	day += 1
	EventBus.day_changed.emit(day)

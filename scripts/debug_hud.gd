extends CanvasLayer
## Temporary on-screen readout of GameState/Inventory, updated only through
## EventBus signals, plus debug keys to poke the autoloads:
##   F1 = +1 g gold   F2 = sell 1 g for $10   F3 = next day   F4 = new game   F6 = deposit overlay (DepositGrid)
## Replace with the real HUD later.

var _money: int = 0
var _day: int = 0
var _gold: float = 0.0
var _tools: Array[String] = []

var _label: Label


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(8, 8)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)

	# Autoloads have already set their values before this scene loaded,
	# so read once, then stay in sync via signals.
	_money = GameState.money
	_day = GameState.day
	_gold = Inventory.gold_grams
	_tools = Inventory.get_tools()

	EventBus.money_changed.connect(_on_money_changed)
	EventBus.day_changed.connect(_on_day_changed)
	EventBus.gold_changed.connect(_on_gold_changed)
	EventBus.tools_changed.connect(_on_tools_changed)
	_refresh()


func _on_money_changed(new_amount: int) -> void:
	_money = new_amount
	_refresh()


func _on_day_changed(new_day: int) -> void:
	_day = new_day
	_refresh()


func _on_gold_changed(new_grams: float) -> void:
	_gold = new_grams
	_refresh()


func _on_tools_changed(tools: Array[String]) -> void:
	_tools = tools
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_F1:
			Inventory.add_gold(1.0)
		KEY_F2:
			# Debug-only test price; the real one will come from data/ in step 7.
			if Inventory.remove_gold(1.0):
				GameState.add_money(10)
		KEY_F3:
			GameState.advance_day()
		KEY_F4:
			GameState.new_game()


func _refresh() -> void:
	_label.text = "Day %d   $%d   Gold %.1f g\nTools: %s\n[F1 +gold  F2 sell  F3 next day  F4 new game  F6 deposits]" % [
		_day, _money, _gold, ", ".join(PackedStringArray(_tools))
	]

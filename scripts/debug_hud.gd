extends CanvasLayer
## Temporary on-screen readout of GameState/Inventory, updated only through
## EventBus signals, plus debug keys to poke the autoloads:
##   F1 = +1 g gold   F2 = sell 1 g for $10   F3 = next day (restores stamina)
##   F4 = new game    F6 = deposit overlay (DepositGrid)
##   F7 = "pan" all paydirt at 100% recovery (stand-in until step 6)
## Replace with the real HUD later.

const MESSAGE_SECONDS: float = 2.5

var _money: int = 0
var _day: int = 0
var _gold: float = 0.0
var _tools: Array[String] = []
var _stamina: float = 0.0
var _stamina_max: float = 0.0
var _buckets: int = 0
var _bucket_capacity: int = 0
var _message: String = ""

var _label: Label
var _message_timer: Timer


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(8, 8)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)

	_message_timer = Timer.new()
	_message_timer.one_shot = true
	_message_timer.timeout.connect(_on_message_expired)
	add_child(_message_timer)

	# Autoloads have already set their values before this scene loaded,
	# so read once, then stay in sync via signals.
	_money = GameState.money
	_day = GameState.day
	_stamina = GameState.stamina
	_stamina_max = GameState.stamina_max
	_gold = Inventory.gold_grams
	_tools = Inventory.get_tools()
	_buckets = Inventory.get_paydirt_count()
	_bucket_capacity = Inventory.paydirt_capacity

	EventBus.money_changed.connect(_on_money_changed)
	EventBus.day_changed.connect(_on_day_changed)
	EventBus.gold_changed.connect(_on_gold_changed)
	EventBus.tools_changed.connect(_on_tools_changed)
	EventBus.stamina_changed.connect(_on_stamina_changed)
	EventBus.paydirt_changed.connect(_on_paydirt_changed)
	EventBus.dug.connect(_on_dug)
	EventBus.dig_failed.connect(_show_message)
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


func _on_stamina_changed(current: float, maximum: float) -> void:
	_stamina = current
	_stamina_max = maximum
	_refresh()


func _on_paydirt_changed(buckets: int, capacity: int) -> void:
	_buckets = buckets
	_bucket_capacity = capacity
	_refresh()


func _on_dug(_cell: Vector2i) -> void:
	_show_message("You fill a bucket with paydirt.")


func _show_message(text: String) -> void:
	_message = text
	_message_timer.start(MESSAGE_SECONDS)
	_refresh()


func _on_message_expired() -> void:
	_message = ""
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
		KEY_F7:
			_debug_pan_all()


## Stand-in for the panning minigame: recovers all hidden gold from every
## bucket, and reports the total.
func _debug_pan_all() -> void:
	var total: float = 0.0
	var grams: float = Inventory.take_paydirt()
	while grams >= 0.0:
		total += grams
		grams = Inventory.take_paydirt()
	Inventory.add_gold(total)
	_show_message("Debug pan: recovered %.2f g" % total)


func _refresh() -> void:
	var lines: PackedStringArray = [
		"Day %d   $%d   Gold %.2f g" % [_day, _money, _gold],
		"Stamina %d/%d   Paydirt %d/%d buckets" % [
			roundi(_stamina), roundi(_stamina_max), _buckets, _bucket_capacity
		],
		"Tools: %s" % ", ".join(PackedStringArray(_tools)),
		"[Space/E dig  F1 +gold  F2 sell  F3 next day  F4 new game  F6 deposits  F7 pan all]",
	]
	if _message != "":
		lines.append(_message)
	_label.text = "\n".join(lines)

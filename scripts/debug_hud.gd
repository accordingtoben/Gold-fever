extends CanvasLayer
## Temporary on-screen readout of GameState/Inventory, updated only through
## EventBus signals, plus debug keys to poke the autoloads:
##   F1 = +1 g gold   F2 = +$50   F3 = next day (restores stamina, moves price)
##   F4 = new game (fresh world)   F6 = deposit overlay (DepositGrid)
##   F7 = skip 2 hours   F5 = save   F8 = load
##   F9 = town tier down   F10 = town tier up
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
var _pan_loads: int = 0
var _concentrates: int = 0
## Sacks of quartz ore carried (shown once you have any).
var _ore: int = 0
var _gold_price: float = 0.0
var _hour: float = 0.0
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
	_pan_loads = Inventory.get_pan_load_count()
	_concentrates = Inventory.get_concentrate_count()
	_gold_price = GameState.gold_price
	_hour = GameState.time_of_day

	EventBus.money_changed.connect(_on_money_changed)
	EventBus.day_changed.connect(_on_day_changed)
	EventBus.gold_changed.connect(_on_gold_changed)
	EventBus.tools_changed.connect(_on_tools_changed)
	EventBus.stamina_changed.connect(_on_stamina_changed)
	EventBus.paydirt_changed.connect(_on_paydirt_changed)
	EventBus.dug.connect(_on_dug)
	EventBus.dig_started.connect(func(_s: float) -> void: _show_message("Digging..."))
	EventBus.pan_loads_changed.connect(func(count: int) -> void:
		_pan_loads = count
		_refresh())
	EventBus.classified.connect(func(buckets: int) -> void:
		_show_message("You classify %d buckets down into one pan load." % buckets))
	EventBus.classify_failed.connect(_show_message)
	EventBus.tent_failed.connect(_show_message)
	EventBus.sluice_failed.connect(_show_message)
	EventBus.concentrates_changed.connect(func(count: int) -> void:
		_concentrates = count
		_refresh())
	EventBus.sluice_run_started.connect(func(_s: float, _p: Vector2) -> void: _show_message("Working the sluice..."))
	EventBus.dig_failed.connect(_show_message)
	EventBus.pan_failed.connect(_show_message)
	EventBus.dry_wash_failed.connect(_show_message)
	EventBus.rocker_failed.connect(_show_message)
	EventBus.ditch_failed.connect(_show_message)
	EventBus.long_tom_failed.connect(_show_message)
	EventBus.coyote_failed.connect(_show_message)
	EventBus.water_wheel_failed.connect(_show_message)
	EventBus.arrastra_failed.connect(_show_message)
	_ore = Inventory.get_ore_count()
	EventBus.ore_changed.connect(func(count: int) -> void:
		_ore = count
		_refresh())
	EventBus.health_changed.connect(_refresh)
	EventBus.dry_wash_started.connect(func(_s: float, _p: Vector2) -> void: _show_message("Winnowing the dirt in your blanket..."))
	EventBus.panned.connect(_on_panned)
	EventBus.message.connect(_show_message)
	EventBus.sample_failed.connect(_show_message)
	EventBus.sampled.connect(_on_sampled)
	EventBus.gold_price_changed.connect(_on_gold_price_changed)
	EventBus.time_changed.connect(_on_time_changed)
	EventBus.passed_out.connect(_on_passed_out)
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


func _on_time_changed(hour: float) -> void:
	_hour = hour
	_refresh()


func _on_passed_out() -> void:
	_show_message("You collapsed from exhaustion and were carried back to town. (Saved.)")


func _on_gold_price_changed(price: float) -> void:
	_gold_price = price
	_refresh()


func _on_sampled(_cell: Vector2i, reading: String, clue: String) -> void:
	var text: String = "Soil sample: %s" % reading
	if clue != "":
		text += "  (You notice %s here.)" % clue
	_show_message(text)


func _on_dug(_cell: Vector2i) -> void:
	_show_message("You fill a bucket with paydirt.")


func _on_panned(grams: float, fraction: float) -> void:
	_show_message("Panned %.2f g of gold (kept %d%%)." % [grams, roundi(fraction * 100.0)])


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
			GameState.add_money(50)
		KEY_F3:
			GameState.advance_day()
		KEY_F4:
			SaveGame.new_game()
		KEY_F7:
			GameState.pass_time(2.0)
		KEY_F5:
			SaveGame.save_game()
		KEY_F8:
			SaveGame.load_game()
		KEY_F9:
			TownTier.debug_set_tier(TownTier.current_tier - 1)
		KEY_F10:
			TownTier.debug_set_tier(TownTier.current_tier + 1)


## Food carried and any symptoms (Health).
func _health_line() -> String:
	var symptoms: PackedStringArray = Health.get_symptoms()
	return "Food %d days + %d fresh   %s" % [Health.rations, Health.fresh,
		"Healthy" if symptoms.is_empty() else "Feeling: " + ", ".join(symptoms)]


func _refresh() -> void:
	var lines: PackedStringArray = [
		"Day %d  %s   $%d   Gold %.2f g   Gold price $%.2f/g" % [_day, _clock(), _money, _gold, _gold_price],
		"Stamina %d/%d   Paydirt %d/%d buckets   Pan loads %d   Concentrate %d" % [
			roundi(_stamina), roundi(_stamina_max), _buckets, _bucket_capacity, _pan_loads, _concentrates
		] + ("" if _ore == 0 else "   Ore %d" % _ore),
		_health_line(),
		"Tools: %s" % ", ".join(_tool_names()),
		"[Space dig  R sample  F classify  Q pan  E use  C character  Tab map  M mute  Esc menu]",
		"[Set up: T tent  B sluice  G rocker  V ditch  L long tom  K coyote hole  N water wheel  X arrastra]",
		"[debug: F1 +1g  F2 +$50  F3 next day  F4 new game  F5 save  F6 deposits  F7 +2h  F8 load  F9/F10 tier -/+]",
	]
	if _message != "":
		lines.append(_message)
	_label.text = "\n".join(lines)


func _tool_names() -> PackedStringArray:
	var names := PackedStringArray()
	for tool_id: String in _tools:
		names.append(ToolCatalog.display_name(tool_id))
	return names


## "14:05"-style clock, plus a warning once it's getting late.
func _clock() -> String:
	var minutes: int = floori(_hour * 60.0)
	var text: String = "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]
	if _hour >= 21.0:
		text += " (late: rest in town before midnight!)"
	return text

extends CanvasLayer
## Temporary on-screen readout of GameState/Inventory, updated only through
## EventBus signals, plus debug keys to poke the autoloads:
##   F1 = +1 g gold   F2 = +$50   F3 = next day (restores stamina, moves price)
##   F4 = new game (fresh world)   F6 = deposit overlay (DepositGrid)
##   F7 = skip 2 hours   F5 = save   F8 = load
##   F9 = town tier down   F10 = town tier up
## The keys are listed down the left side (data/hud_keys.json); keys for
## tools you don't own are greyed out. The tools you own show as icons in
## the top-right corner (data/hud_tools.json).
## Replace with the real HUD later.

const MESSAGE_SECONDS: float = 2.5
## The key list down the left side (see _build_key_list).
const KEYS_PATH: String = "res://data/hud_keys.json"
## The tool icons in the top-right corner (see _build_tool_grid).
const TOOLS_PATH: String = "res://data/hud_tools.json"
const ICON_DIR: String = "res://assets/sprites/items/"
const ICON_FRAME_PX: float = 20.0
const ICON_PX: float = 16.0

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
var _keys_data: Dictionary = {}
## Each key row in the side list: { "needs": Array, "labels": [Label, Label] }.
var _key_rows: Array[Dictionary] = []
var _tools_data: Dictionary = {}
var _tool_grid: GridContainer


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(8, 8)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)

	_build_key_list()
	_build_tool_grid()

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
	_refresh_key_list()
	_refresh_tool_grid()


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
	_refresh_key_list()
	_refresh_tool_grid()


# --- The tool icons in the top-right corner ---

## A small panel holding one icon per tool you own, in rows of "columns"
## (data/hud_tools.json). Hover an icon to see its name. A tool that is out
## working (the mule at the arrastra) is faded.
func _build_tool_grid() -> void:
	_tools_data = DataLoader.load_json(TOOLS_PATH)
	var margin: float = float(_tools_data["margin"])
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(str(_tools_data["background"]))
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN # hang left from the corner
	panel.offset_left = -margin
	panel.offset_right = -margin
	panel.offset_top = margin
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var header: Label = _key_label(str(_tools_data["title"]), int(_tools_data["font_size"]))
	header.add_theme_color_override("font_color", Color(str(_tools_data["header_color"])))
	box.add_child(header)
	_tool_grid = GridContainer.new()
	_tool_grid.columns = int(_tools_data["columns"])
	var gap: int = int(_tools_data["slot_gap"])
	_tool_grid.add_theme_constant_override("h_separation", gap)
	_tool_grid.add_theme_constant_override("v_separation", gap)
	box.add_child(_tool_grid)


func _refresh_tool_grid() -> void:
	if _tool_grid == null:
		return
	for child: Node in _tool_grid.get_children():
		_tool_grid.remove_child(child)
		child.queue_free()
	for tool_id: String in Inventory.get_tools():
		var slot: Control = _tool_icon(tool_id)
		if Inventory.is_tool_away(tool_id):
			slot.modulate.a = float(_tools_data["away_alpha"])
			slot.tooltip_text += " (away)"
		_tool_grid.add_child(slot)
	_pin_tool_panel.call_deferred()


## Squeezes the panel to nothing in the top-right corner; it then grows
## left and down to fit its icons (grow directions), so it never runs off
## the screen and shrinks back when you have fewer tools.
func _pin_tool_panel() -> void:
	var panel := _tool_grid.get_parent().get_parent() as Control
	var margin: float = float(_tools_data["margin"])
	panel.offset_left = -margin
	panel.offset_right = -margin
	panel.offset_top = margin
	panel.offset_bottom = margin


## A slot frame with the tool's picture (assets/sprites/items/<id>.png).
func _tool_icon(tool_id: String) -> Control:
	var scale: float = float(_tools_data["icon_scale"])
	var frame := TextureRect.new()
	frame.texture = load(ICON_DIR + "slot.png")
	frame.custom_minimum_size = Vector2(ICON_FRAME_PX, ICON_FRAME_PX) * scale
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.tooltip_text = ToolCatalog.display_name(tool_id)
	var path: String = ICON_DIR + tool_id + ".png"
	if ResourceLoader.exists(path):
		var icon := TextureRect.new()
		icon.texture = load(path)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE # let the frame show the name
		var inset: float = (ICON_FRAME_PX - ICON_PX) / 2.0 * scale
		icon.position = Vector2(inset, inset)
		icon.size = Vector2(ICON_PX, ICON_PX) * scale
		frame.add_child(icon)
	return frame


# --- The key list down the left side ---

## One section per entry in data/hud_keys.json: a heading, then a row per
## key (the key, then what it does; a section with "columns": 2 lists its
## keys in two columns to save room). Keys for tools you don't own stay in
## the list but are greyed out (see _refresh_key_list).
func _build_key_list() -> void:
	_keys_data = DataLoader.load_json(KEYS_PATH)
	var list := VBoxContainer.new()
	list.position = Vector2(float(_keys_data["left"]), float(_keys_data["top"]))
	list.add_theme_constant_override("separation", int(_keys_data["section_gap"]))
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(list)
	# Hidden when "Show key help" is off in Settings.
	list.visible = Settings.show_key_help()
	EventBus.settings_changed.connect(func() -> void: list.visible = Settings.show_key_help())
	for section: Dictionary in _keys_data["sections"]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		list.add_child(box)
		var header: Label = _key_label(str(section["title"]).to_upper(), int(_keys_data["header_font_size"]))
		header.add_theme_color_override("font_color", Color(str(_keys_data["header_color"])))
		box.add_child(header)
		var grid := GridContainer.new()
		# "columns" key/label pairs side by side (1 unless the data says).
		grid.columns = 2 * int(section.get("columns", 1))
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 0)
		box.add_child(grid)
		for entry: Dictionary in section["keys"]:
			var key: Label = _key_label(str(entry["key"]), int(_keys_data["font_size"]))
			key.custom_minimum_size.x = float(_keys_data["key_width"])
			var what: Label = _key_label(str(entry["label"]), int(_keys_data["font_size"]))
			grid.add_child(key)
			grid.add_child(what)
			_key_rows.append({ "needs": entry.get("needs", []), "labels": [key, what] })
	_refresh_key_list()


func _key_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	return label


## Greys out keys whose tools you don't have (a row needs any ONE of its
## "needs" kinds; an empty list means it always works).
func _refresh_key_list() -> void:
	for row: Dictionary in _key_rows:
		var needs: Array = row["needs"]
		var usable: bool = needs.is_empty()
		for kind: Variant in needs:
			if ToolCatalog.has_kind(_tools, str(kind)):
				usable = true
		for label: Label in row["labels"]:
			label.add_theme_color_override("font_color",
				Color(str(_keys_data["color" if usable else "missing_color"])))
			label.modulate.a = 1.0 if usable else float(_keys_data["missing_alpha"])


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
	]
	if _message != "":
		lines.append(_message)
	_label.text = "\n".join(lines)


## "14:05"-style clock, plus a warning once it's getting late.
func _clock() -> String:
	var minutes: int = floori(_hour * 60.0)
	var text: String = "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]
	if _hour >= 21.0:
		text += " (late: rest in town before midnight!)"
	return text

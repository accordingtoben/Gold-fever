extends Node2D
## The water wheel rig (tier 4, general store): the river turns a wheel,
## the wheel works a sluice rig, and you load it and walk away.
##   N facing the river at its edge, or a watered ditch (DitchSystem): set
##     the wheel in the water there. N next to it: pack it up (anything in
##     the hopper comes back as buckets, anything washed as concentrate).
##   E next to it: a window to tip your buckets into its hopper and to
##     collect the gold it has washed out, as one concentrate pan.
## It washes buckets_per_hour of GAME time, day and night, even while you
## sleep, keeping gold_kept of the gold. Linked sluice boxes (another tier 4
## tool) make it faster and keep more ("rig_speed_multiplier",
## "rig_gold_kept_bonus" in data/tools.json). It stops if its water does:
## a wheel in a ditch that runs dry stands still until the water's back.
## With a quicksilver flask (data/quicksilver.json) you can put quicksilver
## in the riffles: it catches more of the fine gold as amalgam, but cooking
## the quicksilver off when you collect poisons you a little (Health).
## Everything about it is saved. Numbers live in res://data/water_wheel.json.

const DATA_PATH: String = "res://data/water_wheel.json"
const QUICKSILVER_PATH: String = "res://data/quicksilver.json"
const SHEET_PATH: String = "res://assets/sprites/water_wheel.png"
const TURN_FRAMES: int = 4
const FRAME_STILL: int = 4
const OBJECT_ID: String = "water_wheel"
const SPRITE_SCALE: float = 2.0
## The wheel's node sits on the bottom edge of its square (for Y-sorting).
const BASE_OFFSET_Y: float = 16.0
const PANEL_WIDTH: float = 400.0
const FOUR_DIRS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var _data: Dictionary = {}
var _quicksilver: Dictionary = {}
var _map: WorldMap
var _modal_open: bool = false

var _placed: bool = false
var _cell: Vector2i
var _node: Node2D
var _sprite: Sprite2D
var _turn_time: float = 0.0

## Gold (grams) in each bucket waiting in the hopper, first in first out.
var _hopper: Array[float] = []
## How far through the bucket at the front of the hopper it has got (0..1).
var _progress: float = 0.0
## Gold washed out and caught, waiting to be collected (grams).
var _caught: float = 0.0
## Of _caught, the grams caught as amalgam (with quicksilver in the riffles).
var _amalgam: float = 0.0
## The player's choice: quicksilver in the riffles (needs the flask).
var _use_quicksilver: bool = false
## Game hours (day * 24 + time of day) when it last caught up.
var _last_hours: float = -1.0

var _ui_layer: CanvasLayer
var _window: Control


func _ready() -> void:
	add_to_group("saveable")
	y_sort_enabled = true
	_data = DataLoader.load_json(DATA_PATH)
	_quicksilver = DataLoader.load_json(QUICKSILVER_PATH)
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 6 # like the shop windows
	add_child(_ui_layer)

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.water_wheel_requested.connect(_on_wheel_requested)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)
	# Game time passing (minute by minute, sleeping, or pass_time).
	EventBus.time_changed.connect(func(_hour: float) -> void: _catch_up())
	EventBus.day_changed.connect(func(_day: int) -> void: _catch_up())


func _process(delta: float) -> void:
	if _sprite == null:
		return
	if not _has_water():
		_sprite.frame = FRAME_STILL
		return
	_turn_time += delta
	_sprite.frame = floori(_turn_time * float(_data["turn_frames_per_second"])) % TURN_FRAMES


func _unhandled_input(event: InputEvent) -> void:
	if _window != null and event.is_action_pressed("ui_cancel"):
		_close_window()
		get_viewport().set_input_as_handled()


func _now_hours() -> float:
	return GameState.day * 24.0 + GameState.time_of_day


## River water, or a ditch that still has water in it.
func _has_water() -> bool:
	return _placed and (_map.is_water(_cell) or _map.has_ditch_water(_cell))


# --- Washing, in game time ---

## Washes whatever the game time since the last call allows.
func _catch_up() -> void:
	var now: float = _now_hours()
	if _last_hours < 0.0 or not _placed:
		_last_hours = now
		return
	var hours: float = clampf(now - _last_hours, 0.0, float(_data["max_hours_per_update"]))
	_last_hours = now
	if hours <= 0.0 or not _has_water() or _hopper.is_empty():
		return
	var tools: Array[String] = Inventory.get_tools()
	var buckets: float = hours * float(_data["buckets_per_hour"]) * ToolCatalog.multiplier(tools, "rig_speed_multiplier")
	var kept: float = _gold_kept()
	var amalgam: bool = _quicksilver_on()
	var was_full: int = _hopper.size()
	while buckets > 0.0 and not _hopper.is_empty():
		var step: float = minf(buckets, 1.0 - _progress)
		var grams: float = _hopper[0] * step * kept
		_caught += grams
		if amalgam:
			_amalgam += grams
		_progress += step
		buckets -= step
		if _progress >= 0.999:
			_hopper.pop_front()
			_progress = 0.0
	if was_full > 0 and _hopper.is_empty():
		EventBus.water_wheel_done.emit()


## Share of the gold it keeps, with linked sluice boxes and quicksilver.
func _gold_kept() -> float:
	var kept: float = float(_data["gold_kept"]) + ToolCatalog.bonus(Inventory.get_tools(), "rig_gold_kept_bonus")
	if _quicksilver_on():
		kept += float(_quicksilver["rig_gold_kept_bonus"])
	return minf(kept, 1.0)


func _has_quicksilver() -> bool:
	return ToolCatalog.has_kind(Inventory.get_tools(), str(_quicksilver["required_tool_kind"]))


func _quicksilver_on() -> bool:
	return _use_quicksilver and _has_quicksilver()


## Hands over the gold caught as a concentrate pan. Any amalgam is
## retorted first: the quicksilver is cooked off, and you breathe it in.
func _hand_over_caught() -> void:
	if _caught <= 0.0:
		return
	Inventory.add_concentrate(_caught)
	if _amalgam > 0.0:
		Health.add_quicksilver_exposure(_amalgam)
	_caught = 0.0
	_amalgam = 0.0


# --- Setting up and packing ---

func _on_wheel_requested(world_position: Vector2, facing: Vector2) -> void:
	if _map == null or _modal_open:
		return
	if not ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"])):
		EventBus.water_wheel_failed.emit("You don't have a water wheel rig. The general store sells them at the Prospector's Claim tier.")
		return
	var here: Vector2i = _map.world_to_cell(world_position)
	if _placed:
		if _is_next_to_it(here):
			_pack()
		else:
			EventBus.water_wheel_failed.emit("Your water wheel is set up somewhere else. Walk back to it to pack it up (N).")
		return

	var step := Vector2i(signi(roundi(facing.x)), 0) if absf(facing.x) > absf(facing.y) \
		else Vector2i(0, signi(roundi(facing.y)))
	if step == Vector2i.ZERO:
		step = Vector2i.DOWN
	var target: Vector2i = here + step
	if not _is_good_spot(target):
		EventBus.water_wheel_failed.emit("Face the river at its edge, or a ditch with water in it, to set the wheel in the current.")
		return
	_place(target)
	_last_hours = _now_hours()
	EventBus.message.emit("The current takes your wheel and it starts to turn. Press E next to it to load the hopper.")


## Moving water (river or watered ditch), nothing there, next to land.
func _is_good_spot(cell: Vector2i) -> bool:
	if _map.get_object_near(cell) == OBJECT_ID or _map.has_tree(cell):
		return false
	if _map.has_ditch_water(cell):
		return true
	if not _map.is_water(cell):
		return false
	for dir: Vector2i in FOUR_DIRS:
		var next: Vector2i = cell + dir
		if _map.is_in_bounds(next) and not _map.is_water(next):
			return true
	return false


func _place(cell: Vector2i) -> void:
	_cell = cell
	_placed = true
	_map.set_object(cell, OBJECT_ID)
	_node = Node2D.new()
	_node.position = _map.cell_to_world(cell) + Vector2(0, BASE_OFFSET_Y)
	add_child(_node)
	var sheet: Texture2D = load(SHEET_PATH)
	_sprite = Sprite2D.new()
	_sprite.texture = sheet
	_sprite.hframes = TURN_FRAMES + 1
	_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0, -sheet.get_height() / 2.0)
	_node.add_child(_sprite)
	EventBus.water_wheel_placed.emit(cell)


## Packing up hands back what was in it.
func _pack() -> void:
	_catch_up()
	var returned: int = 0
	for grams: float in _hopper:
		if Inventory.add_paydirt(grams):
			returned += 1
	var spilled: int = _hopper.size() - returned
	_hopper.clear()
	_progress = 0.0
	_hand_over_caught()
	_placed = false
	_map.set_object(_cell, "")
	if _node != null:
		_node.queue_free()
		_node = null
		_sprite = null
	EventBus.water_wheel_packed.emit()
	var text: String = "You haul your water wheel out of the current and pack it up."
	if returned > 0:
		text += " %d bucket%s back from the hopper." % [returned, "" if returned == 1 else "s"]
	if spilled > 0:
		text += " %d you had no room for are dumped." % spilled
	EventBus.message.emit(text)


func _is_next_to_it(cell: Vector2i) -> bool:
	return _placed and absi(cell.x - _cell.x) <= 1 and absi(cell.y - _cell.y) <= 1


# --- The wheel's window ---

func _on_interact_requested(world_position: Vector2) -> void:
	if _map == null or _modal_open or _window != null:
		return
	var cell: Vector2i = _map.world_to_cell(world_position)
	if not _is_next_to_it(cell) or _map.get_building_near(cell) != "":
		return
	_catch_up()
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	_build_window()


func _build_window() -> void:
	if _window != null:
		_window.queue_free()
	_window = CenterContainer.new()
	_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.add_child(_window)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_window.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	var tools: Array[String] = Inventory.get_tools()
	var rate: float = float(_data["buckets_per_hour"]) * ToolCatalog.multiplier(tools, "rig_speed_multiplier")
	var kept: float = _gold_kept()
	_label(box, "WATER WHEEL RIG", 20)
	_label(box, "Load it and walk away: it washes %s bucket%s an hour, day and night, and keeps %d%% of the gold." \
		% [_number(rate), "" if is_equal_approx(rate, 1.0) else "s", roundi(kept * 100.0)])
	if not ToolCatalog.has_kind(tools, "sluice_line"):
		_label(box, "(Linked sluice boxes from the store would make it faster.)")
	if not _has_water():
		_label(box, "The wheel isn't turning: its ditch has no water.")

	var waiting: int = _hopper.size()
	var hours_left: float = (waiting - _progress) / rate if rate > 0.0 else 0.0
	if waiting == 0:
		_label(box, "Hopper: empty.")
	else:
		_label(box, "Hopper: %d bucket%s to wash (about %s hour%s)." \
			% [waiting, "" if waiting == 1 else "s", _number(hours_left), "" if hours_left <= 1.0 else "s"])

	var room: int = int(_data["hopper_capacity"]) - waiting
	var carried: int = Inventory.get_paydirt_count()
	var load_count: int = mini(room, carried)
	var load := Button.new()
	if carried == 0:
		load.text = "No buckets to load"
		load.disabled = true
	elif room <= 0:
		load.text = "The hopper is full (%d buckets)" % int(_data["hopper_capacity"])
		load.disabled = true
	else:
		load.text = "Tip %d bucket%s into the hopper" % [load_count, "" if load_count == 1 else "s"]
	load.pressed.connect(_load.bind(load_count))
	box.add_child(load)

	if _has_quicksilver():
		var mercury := Button.new()
		mercury.text = "Quicksilver in the riffles: %s" % ("ON" if _use_quicksilver else "OFF")
		mercury.tooltip_text = "Catches %d%% more of the fine gold, but retorting it poisons you." \
			% roundi(float(_quicksilver["rig_gold_kept_bonus"]) * 100.0)
		mercury.pressed.connect(func() -> void:
			_catch_up() # the switch counts from now
			_use_quicksilver = not _use_quicksilver
			_build_window())
		box.add_child(mercury)
		var poisoned: String = str(Health.get_symptom("quicksilver").get("name", ""))
		if poisoned != "":
			_label(box, "You're suffering from the quicksilver (%s)." % poisoned)

	var collect := Button.new()
	if _caught <= 0.0:
		collect.text = "Nothing caught yet"
		collect.disabled = true
	elif _amalgam > 0.0:
		collect.text = "Retort the amalgam and collect the gold (%.2f g)" % _caught
		collect.tooltip_text = "Cooking the quicksilver off the gold: you'll breathe some of it in."
	else:
		collect.text = "Collect the gold caught (%.2f g) as a concentrate pan" % _caught
	collect.pressed.connect(_collect)
	box.add_child(collect)

	var pack := Button.new()
	pack.text = "Pack up the water wheel"
	pack.pressed.connect(func() -> void:
		_close_window()
		_pack())
	box.add_child(pack)
	box.add_child(HSeparator.new())
	var leave := Button.new()
	leave.text = "Leave (Esc)"
	leave.pressed.connect(_close_window)
	box.add_child(leave)
	var first: Button = load if not load.disabled else (collect if not collect.disabled else leave)
	first.grab_focus.call_deferred()


func _load(count: int) -> void:
	_catch_up() # new buckets only start washing from now
	var loaded: int = 0
	while loaded < count and _hopper.size() < int(_data["hopper_capacity"]):
		var grams: float = Inventory.take_paydirt()
		if grams < 0.0:
			break
		_hopper.append(grams)
		loaded += 1
	EventBus.water_wheel_loaded.emit(loaded)
	EventBus.message.emit("You tip %d bucket%s into the hopper. The wheel will wash them while you're away." \
		% [loaded, "" if loaded == 1 else "s"])
	_build_window()


func _collect() -> void:
	var grams: float = _caught
	var retorted: bool = _amalgam > 0.0
	EventBus.message.emit(("You cook the quicksilver off the amalgam and" if retorted else "You") +
		" clean %.2f g of gold out of the rig into a concentrate pan. Pan it out (Q)." % grams)
	_hand_over_caught() # may warn about poisoning, after the message above
	EventBus.water_wheel_collected.emit(grams)
	_build_window()


func _close_window() -> void:
	if _window != null:
		_window.queue_free()
		_window = null
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()


func _number(value: float) -> String:
	return str(roundi(value)) if absf(value - roundf(value)) < 0.05 else "%.1f" % value


func _label(parent: Container, text: String, font_size: int = 14) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(PANEL_WIDTH - 28.0, 0)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "water_wheel"


func save_state() -> Dictionary:
	_catch_up()
	return { "placed": _placed, "cell": _cell, "hopper": _hopper.duplicate(), "progress": _progress, "caught": _caught,
		"amalgam": _amalgam, "use_quicksilver": _use_quicksilver }


func load_state(data: Dictionary) -> void:
	if _node != null:
		_node.queue_free()
		_node = null
		_sprite = null
	if _placed:
		_map.set_object(_cell, "")
		EventBus.water_wheel_packed.emit()
	_placed = false
	_hopper.clear()
	for grams: Variant in data.get("hopper", []):
		_hopper.append(float(grams))
	_progress = float(data.get("progress", 0.0))
	_caught = float(data.get("caught", 0.0))
	_amalgam = float(data.get("amalgam", 0.0))
	_use_quicksilver = bool(data.get("use_quicksilver", false))
	if bool(data.get("placed", false)) and _map != null:
		_place(data["cell"] as Vector2i)
	_last_hours = _now_hours()

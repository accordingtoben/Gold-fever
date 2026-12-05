extends Node2D
## The arrastra (tier 4, general store): a round stone floor where your
## mule drags a heavy stone round and round, grinding quartz ore so the gold
## locked inside it comes free. It's the mule doing the work, not a hired
## hand, and it grinds while you're off digging.
##   Quartz ore: once you own an arrastra, every bucket you dig on a quartz
##     vein (DepositGrid.is_quartz; the pale outcrops show where they run)
##     also breaks out a sack of ore holding the gold locked in the rock.
##     You carry up to ore_capacity sacks (they don't take bucket space).
##   X facing open ground: build it there and hitch your mule to it. While
##     the mule is hitched it isn't carrying for you, so you lose its extra
##     buckets. X next to it: unhitch the mule and pack up (sacks still in
##     it come back, gold ground out comes back as concentrate).
##   E next to it: a window to tip your ore sacks in and to collect the
##     gold it has ground out, as one concentrate pan.
## It grinds one sack per hours_per_sack of GAME time, day and night, and
## recovers gold_recovered of the locked gold. Everything is saved.
## Numbers live in res://data/arrastra.json.

const DATA_PATH: String = "res://data/arrastra.json"
const DIG_PATH: String = "res://data/dig.json"
const SHEET_PATH: String = "res://assets/sprites/arrastra.png"
const SHEET_FRAMES: int = 7
const TURN_FRAMES: int = 6
const OBJECT_ID: String = "arrastra"
const SPRITE_SCALE: float = 2.0
## The arrastra's node sits on the bottom edge of its square (for Y-sorting).
const BASE_OFFSET_Y: float = 16.0
## Solid part: the stone floor, centred where the picture's floor is.
const BODY_SIZE: Vector2 = Vector2(36, 14)
const BODY_CENTRE_Y: float = -24.0
const PANEL_WIDTH: float = 400.0

var _data: Dictionary = {}
var _dig: Dictionary = {}
var _map: WorldMap
var _deposits: DepositGrid
var _modal_open: bool = false

var _placed: bool = false
var _cell: Vector2i
## The mule (tool id) hitched to it while placed.
var _mule_id: String = ""
var _node: Node2D
var _sprite: Sprite2D
var _turn_time: float = 0.0

## Gold (grams) locked in each sack waiting on the floor, first in first out.
var _hopper: Array[float] = []
## How far through the sack at the front it has ground (0..1).
var _progress: float = 0.0
## Gold ground free, waiting to be collected (grams).
var _ground: float = 0.0
## Game hours (day * 24 + time of day) when it last caught up.
var _last_hours: float = -1.0

var _ui_layer: CanvasLayer
var _window: Control


func _ready() -> void:
	add_to_group("saveable")
	y_sort_enabled = true
	_data = DataLoader.load_json(DATA_PATH)
	_dig = DataLoader.load_json(DIG_PATH)
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 6 # like the shop windows
	add_child(_ui_layer)

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.deposits_generated.connect(func(grid: DepositGrid) -> void: _deposits = grid)
	EventBus.dug.connect(_on_dug)
	EventBus.arrastra_requested.connect(_on_arrastra_requested)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)
	# Game time passing (minute by minute, sleeping, or pass_time).
	EventBus.time_changed.connect(func(_hour: float) -> void: _catch_up())
	EventBus.day_changed.connect(func(_day: int) -> void: _catch_up())


## The mule walks round while there's ore to grind, and stands still when
## there's none.
func _process(delta: float) -> void:
	if _sprite == null:
		return
	if _hopper.is_empty():
		_sprite.frame = 0
		return
	_turn_time += delta
	_sprite.frame = floori(_turn_time * float(_data["turn_frames_per_second"])) % TURN_FRAMES


func _unhandled_input(event: InputEvent) -> void:
	if _window != null and event.is_action_pressed("ui_cancel"):
		_close_window()
		get_viewport().set_input_as_handled()


func _now_hours() -> float:
	return GameState.day * 24.0 + GameState.time_of_day


func _owns_arrastra() -> bool:
	return ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"]))


# --- Quartz ore from digging ---

## Digging a quartz-vein square breaks out a sack of ore too.
func _on_dug(cell: Vector2i) -> void:
	if _deposits == null or not _owns_arrastra() or not _deposits.is_quartz(cell):
		return
	if Inventory.get_ore_count() >= int(_data["ore_capacity"]):
		EventBus.message.emit("Quartz here, but your ore sacks are full (%d). Take them to your arrastra." % int(_data["ore_capacity"]))
		return
	# The square was just dug, so get back the richness it had before.
	var before: float = _deposits.get_richness(cell) / maxf(1.0 - float(_dig["depletion_per_dig"]), 0.01)
	Inventory.add_ore(before * float(_dig["grams_per_bucket_at_full_richness"]) * float(_data["locked_gold_ratio"]))
	EventBus.ore_dug.emit(cell)
	EventBus.message.emit("You break a sack of quartz ore off the vein (%d of %d). Your arrastra can grind the gold out of it." \
		% [Inventory.get_ore_count(), int(_data["ore_capacity"])])


# --- Grinding, in game time ---

## Grinds whatever the game time since the last call allows.
func _catch_up() -> void:
	var now: float = _now_hours()
	if _last_hours < 0.0 or not _placed:
		_last_hours = now
		return
	var hours: float = clampf(now - _last_hours, 0.0, float(_data["max_hours_per_update"]))
	_last_hours = now
	if hours <= 0.0 or _hopper.is_empty():
		return
	var sacks: float = hours / float(_data["hours_per_sack"])
	var recovered: float = float(_data["gold_recovered"])
	var had: int = _hopper.size()
	while sacks > 0.0 and not _hopper.is_empty():
		var step: float = minf(sacks, 1.0 - _progress)
		_ground += _hopper[0] * step * recovered
		_progress += step
		sacks -= step
		if _progress >= 0.999:
			_hopper.pop_front()
			_progress = 0.0
	if had > 0 and _hopper.is_empty():
		EventBus.arrastra_done.emit()


# --- Building and packing up ---

func _on_arrastra_requested(world_position: Vector2, facing: Vector2) -> void:
	if _map == null or _modal_open:
		return
	if not _owns_arrastra():
		EventBus.arrastra_failed.emit("You don't have an arrastra. The general store sells them at the Prospector's Claim tier.")
		return
	var here: Vector2i = _map.world_to_cell(world_position)
	if _placed:
		if _is_next_to_it(here):
			_pack()
		else:
			EventBus.arrastra_failed.emit("Your arrastra is somewhere else. Walk back to it to pack it up (X).")
		return

	var mule: String = _owned_mule()
	if mule == "":
		EventBus.arrastra_failed.emit("An arrastra needs a mule to drag the stone round. The general store sells them.")
		return
	var bonus: int = roundi(float(ToolCatalog.get_info(mule).get("stats", {}).get("paydirt_capacity_bonus", 0.0)))
	var extra: int = Inventory.get_paydirt_count() - (Inventory.paydirt_capacity - bonus)
	if extra > 0:
		EventBus.arrastra_failed.emit("Your mule is carrying buckets. Use up %d bucket%s before you hitch it to the arrastra." \
			% [extra, "" if extra == 1 else "s"])
		return
	var step := Vector2i(signi(roundi(facing.x)), 0) if absf(facing.x) > absf(facing.y) \
		else Vector2i(0, signi(roundi(facing.y)))
	if step == Vector2i.ZERO:
		step = Vector2i.DOWN
	var target: Vector2i = here + step
	if not _map.is_diggable(target):
		EventBus.arrastra_failed.emit("You can't build an arrastra there. Face open ground.")
		return
	_place(target, mule)
	_last_hours = _now_hours()
	EventBus.message.emit("You lay the stone floor and hitch your mule to the sweep. Press E next to it to tip in quartz ore.")


func _owned_mule() -> String:
	for tool_id: String in Inventory.get_tools():
		if str(ToolCatalog.get_info(tool_id).get("kind", "")) == str(_data["animal_tool_kind"]):
			return tool_id
	return ""


func _place(cell: Vector2i, mule: String) -> void:
	_cell = cell
	_placed = true
	_mule_id = mule
	Inventory.set_tool_away(mule, true)
	_map.set_object(cell, OBJECT_ID)
	_node = Node2D.new()
	_node.position = _map.cell_to_world(cell) + Vector2(0, BASE_OFFSET_Y)
	add_child(_node)
	var sheet: Texture2D = load(SHEET_PATH)
	_sprite = Sprite2D.new()
	_sprite.texture = sheet
	_sprite.hframes = SHEET_FRAMES
	_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0, -sheet.get_height() / 2.0)
	_node.add_child(_sprite)
	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = BODY_SIZE
	shape.shape = box
	shape.position = Vector2(0, BODY_CENTRE_Y)
	body.add_child(shape)
	_node.add_child(body)
	EventBus.arrastra_placed.emit(cell)


## Packing up unhitches the mule and hands back what was in it.
func _pack() -> void:
	_catch_up()
	var returned: int = 0
	var spilled: int = 0
	for grams: float in _hopper:
		if Inventory.get_ore_count() < int(_data["ore_capacity"]):
			Inventory.add_ore(grams)
			returned += 1
		else:
			spilled += 1
	_hopper.clear()
	_progress = 0.0
	if _ground > 0.0:
		Inventory.add_concentrate(_ground)
		_ground = 0.0
	_remove()
	EventBus.arrastra_packed.emit()
	var text: String = "You unhitch your mule and pack up the arrastra. The mule follows you again."
	if returned > 0:
		text += " %d sack%s of ore back." % [returned, "" if returned == 1 else "s"]
	if spilled > 0:
		text += " %d you had no room for are left behind." % spilled
	EventBus.message.emit(text)


func _remove() -> void:
	if _placed:
		_map.set_object(_cell, "")
		Inventory.set_tool_away(_mule_id, false)
	_placed = false
	_mule_id = ""
	if _node != null:
		_node.queue_free()
		_node = null
		_sprite = null


func _is_next_to_it(cell: Vector2i) -> bool:
	return _placed and absi(cell.x - _cell.x) <= 1 and absi(cell.y - _cell.y) <= 1


# --- The arrastra's window ---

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

	var hours: float = float(_data["hours_per_sack"])
	_label(box, "ARRASTRA", 20)
	_label(box, "Your mule drags the stone round, grinding the gold out of quartz ore while you dig: " +
		"a sack every %s hour%s, day and night, recovering %d%% of the gold locked in it." \
		% [_number(hours), "" if is_equal_approx(hours, 1.0) else "s", roundi(float(_data["gold_recovered"]) * 100.0)])
	var waiting: int = _hopper.size()
	if waiting == 0:
		_label(box, "On the floor: nothing. Dig on a quartz vein for ore.")
	else:
		var left: float = (waiting - _progress) * hours
		_label(box, "On the floor: %d sack%s of ore (about %s hour%s to grind)." \
			% [waiting, "" if waiting == 1 else "s", _number(left), "" if left <= 1.0 else "s"])

	var room: int = int(_data["hopper_capacity"]) - waiting
	var carried: int = Inventory.get_ore_count()
	var load_count: int = mini(room, carried)
	var load := Button.new()
	if carried == 0:
		load.text = "No ore to tip in"
		load.disabled = true
	elif room <= 0:
		load.text = "The floor is full (%d sacks)" % int(_data["hopper_capacity"])
		load.disabled = true
	else:
		load.text = "Tip %d sack%s of ore onto the floor" % [load_count, "" if load_count == 1 else "s"]
	load.pressed.connect(_load.bind(load_count))
	box.add_child(load)

	var collect := Button.new()
	if _ground <= 0.0:
		collect.text = "Nothing ground out yet"
		collect.disabled = true
	else:
		collect.text = "Collect the gold ground out (%.2f g) as a concentrate pan" % _ground
	collect.pressed.connect(_collect)
	box.add_child(collect)

	var pack := Button.new()
	pack.text = "Unhitch the mule and pack up"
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
	_catch_up() # new sacks only start grinding from now
	var loaded: int = 0
	while loaded < count and _hopper.size() < int(_data["hopper_capacity"]):
		var grams: float = Inventory.take_ore()
		if grams < 0.0:
			break
		_hopper.append(grams)
		loaded += 1
	EventBus.arrastra_loaded.emit(loaded)
	EventBus.message.emit("You tip %d sack%s of ore onto the floor. Your mule will grind it while you're away." \
		% [loaded, "" if loaded == 1 else "s"])
	_build_window()


func _collect() -> void:
	var grams: float = _ground
	Inventory.add_concentrate(grams)
	_ground = 0.0
	EventBus.arrastra_collected.emit(grams)
	EventBus.message.emit("You sweep %.2f g of gold and crushed quartz off the floor into a concentrate pan. Pan it out (Q)." % grams)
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
	return "arrastra"


func save_state() -> Dictionary:
	_catch_up()
	return { "placed": _placed, "cell": _cell, "mule": _mule_id, "hopper": _hopper.duplicate(),
		"progress": _progress, "ground": _ground }


func load_state(data: Dictionary) -> void:
	_remove()
	_hopper.clear()
	for grams: Variant in data.get("hopper", []):
		_hopper.append(float(grams))
	_progress = float(data.get("progress", 0.0))
	_ground = float(data.get("ground", 0.0))
	var mule: String = str(data.get("mule", ""))
	if bool(data.get("placed", false)) and _map != null and Inventory.has_tool(mule):
		_place(data["cell"] as Vector2i, mule)
	_last_hours = _now_hours()

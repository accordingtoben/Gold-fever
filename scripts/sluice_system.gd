extends Node2D
## The sluice box (bought at the general store): the next step up from
## panning everything by hand.
##   B facing the river: set the sluice in the water square in front of you
##     (it has to be at the edge, next to land). B next to it: pack it up.
##   E next to it: a window to run every classified pan load you carry
##     through it. The miner shovels them in while water rushes over the
##     riffles; it takes stamina and game time per load. Out comes ONE
##     concentrate pan holding gold_kept of all their gold.
## Concentrate has far less gravel than a pan load, so panning it is quick
## and little gold floats away; PanningSystem pans concentrate first.
## Where the sluice stands is saved. Numbers live in res://data/sluice.json.

const DATA_PATH: String = "res://data/sluice.json"
const SHEET_PATH: String = "res://assets/sprites/sluice.png"
const SHEET_FRAMES: int = 3
const OBJECT_ID: String = "sluice"
const SPRITE_SCALE: float = 2.0
## The sluice node sits on the bottom edge of its square (for Y-sorting).
const BASE_OFFSET_Y: float = 16.0
const PANEL_WIDTH: float = 360.0

var _data: Dictionary = {}
var _map: WorldMap
var _modal_open: bool = false

var _placed: bool = false
var _cell: Vector2i
var _sluice: Node2D
var _sprite: Sprite2D
var _flow_time: float = 0.0
var _running: bool = false

var _ui_layer: CanvasLayer
var _window: Control


func _ready() -> void:
	add_to_group("saveable")
	y_sort_enabled = true
	_data = DataLoader.load_json(DATA_PATH)
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 6 # like the shop windows
	add_child(_ui_layer)

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.sluice_requested.connect(_on_sluice_requested)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)


## Water always runs through the sluice; faster while it's being worked.
func _process(delta: float) -> void:
	if _sprite == null:
		return
	_flow_time += delta
	var fps: float = float(_data["running_frames_per_second" if _running else "flow_frames_per_second"])
	_sprite.frame = floori(_flow_time * fps) % SHEET_FRAMES


func _unhandled_input(event: InputEvent) -> void:
	if _window != null and event.is_action_pressed("ui_cancel"):
		_close_window(true)
		get_viewport().set_input_as_handled()


# --- Placing and packing ---

func _on_sluice_requested(world_position: Vector2, facing: Vector2) -> void:
	if _map == null or _modal_open:
		return
	if not ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"])):
		EventBus.sluice_failed.emit("You don't have a sluice box. The general store sells them.")
		return
	var here: Vector2i = _map.world_to_cell(world_position)
	if _placed:
		if _is_next_to_sluice(here):
			_pack()
			EventBus.message.emit("You haul your sluice box out of the water.")
		else:
			EventBus.sluice_failed.emit("Your sluice box is set up somewhere else. Walk back to it to pack it up (B).")
		return

	var step := Vector2i(signi(roundi(facing.x)), 0) if absf(facing.x) > absf(facing.y) \
		else Vector2i(0, signi(roundi(facing.y)))
	if step == Vector2i.ZERO:
		step = Vector2i.DOWN
	var target: Vector2i = here + step
	if not _is_good_spot(target):
		EventBus.sluice_failed.emit("Face the river at its edge to set up the sluice box.")
		return
	_place(target)
	EventBus.message.emit("You set your sluice box in the current. Press E next to it to run your pan loads through.")


## Water, nothing there yet, and next to land so you can reach it.
func _is_good_spot(cell: Vector2i) -> bool:
	if not _map.is_water(cell) or _map.get_object_near(cell) == OBJECT_ID:
		return false
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var next: Vector2i = cell + step
		if _map.is_in_bounds(next) and not _map.is_water(next):
			return true
	return false


func _place(cell: Vector2i) -> void:
	_cell = cell
	_placed = true
	_map.set_object(cell, OBJECT_ID)
	_sluice = Node2D.new()
	_sluice.position = _map.cell_to_world(cell) + Vector2(0, BASE_OFFSET_Y)
	add_child(_sluice)
	var sheet: Texture2D = load(SHEET_PATH)
	_sprite = Sprite2D.new()
	_sprite.texture = sheet
	_sprite.hframes = SHEET_FRAMES
	_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0, -sheet.get_height() / 2.0)
	_sluice.add_child(_sprite)
	EventBus.sluice_placed.emit(cell)


func _pack() -> void:
	_placed = false
	_map.set_object(_cell, "")
	if _sluice != null:
		_sluice.queue_free()
		_sluice = null
		_sprite = null
	EventBus.sluice_packed.emit()


func _is_next_to_sluice(cell: Vector2i) -> bool:
	return _placed and absi(cell.x - _cell.x) <= 1 and absi(cell.y - _cell.y) <= 1


# --- The sluice window ---

func _on_interact_requested(world_position: Vector2) -> void:
	if _map == null or _modal_open or _window != null:
		return
	var cell: Vector2i = _map.world_to_cell(world_position)
	if not _is_next_to_sluice(cell) or _map.get_building_near(cell) != "":
		return
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	_build_window()


func _build_window() -> void:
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

	_label(box, "SLUICE BOX", 20)
	var loads: int = Inventory.get_pan_load_count()
	var stamina: float = loads * float(_data["stamina_per_load"])
	var minutes: int = roundi(loads * float(_data["hours_per_load"]) * 60.0)
	_label(box, "Shovel your classified pan loads in and the riffles catch the gold. " +
		"Everything comes out as one concentrate pan, light on gravel, " +
		"holding %d%% of the gold." % roundi(float(_data["gold_kept"]) * 100.0))
	_label(box, "Pan loads carried: %d   (buckets must be classified first, F)" % loads)

	var run := Button.new()
	if loads == 0:
		run.text = "No pan loads to run"
		run.disabled = true
	else:
		run.text = "Run %d pan load%s (%d min, %d stamina)" % [loads, "" if loads == 1 else "s", minutes, roundi(stamina)]
		run.disabled = GameState.stamina < stamina
		if run.disabled:
			_label(box, "You're too tired to work the sluice. Rest first.")
	run.pressed.connect(_start_run)
	box.add_child(run)

	var pack := Button.new()
	pack.text = "Pack up the sluice box"
	pack.pressed.connect(func() -> void:
		_close_window(true)
		_pack()
		EventBus.message.emit("You haul your sluice box out of the water."))
	box.add_child(pack)
	box.add_child(HSeparator.new())
	var leave := Button.new()
	leave.text = "Leave (Esc)"
	leave.pressed.connect(_close_window.bind(true))
	box.add_child(leave)
	(run if not run.disabled else leave).grab_focus.call_deferred()


func _close_window(release: bool) -> void:
	if _window != null:
		_window.queue_free()
		_window = null
	if release:
		EventBus.clock_paused.emit(false)
		EventBus.modal_closed.emit()


# --- Running it ---

func _start_run() -> void:
	var loads: int = Inventory.get_pan_load_count()
	if loads == 0 or not GameState.use_stamina(loads * float(_data["stamina_per_load"])):
		return
	_close_window(false) # stay modal while working
	_running = true
	var seconds: float = loads * float(_data["seconds_per_load"])
	EventBus.sluice_run_started.emit(seconds, _sluice.position)
	await get_tree().create_timer(seconds).timeout

	var grams: float = Inventory.take_all_pan_loads()
	Inventory.add_concentrate(grams * float(_data["gold_kept"]))
	GameState.pass_time(loads * float(_data["hours_per_load"]))
	_running = false
	EventBus.sluice_ran.emit(loads)
	EventBus.message.emit("The riffles caught it all: %d pan load%s washed down into one concentrate pan. Pan it out (Q)." \
		% [loads, "" if loads == 1 else "s"])
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()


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
	return "sluice"


func save_state() -> Dictionary:
	return { "placed": _placed, "cell": _cell }


func load_state(data: Dictionary) -> void:
	if _placed:
		_pack()
	if bool(data.get("placed", false)) and _map != null:
		_place(data["cell"] as Vector2i)

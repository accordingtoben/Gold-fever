extends Node2D
## The long tom (tier 3, general store): a long trough your ditch keeps
## running, so all you do is shovel. Historically it took several men; here
## your ditch does the work of a helper.
##   L facing open ground beside a watered ditch (DitchSystem): set it down
##     there; the ditch feeds it. L next to it: pack it up.
##   E next to it: a window to shovel every bucket of paydirt you carry
##     through it. The miner shovels while the water rushes through; it
##     takes a little stamina and game time per bucket and keeps gold_kept
##     of the gold, as one concentrate pan (clean it up with Q).
## It only works while its ditch has water. Every bucket counts toward the
## "long_tom_100_loads" town milestone (data/tiers.json).
## Where it stands and the bucket count are saved.
## Numbers live in res://data/long_tom.json.

const DATA_PATH: String = "res://data/long_tom.json"
const SHEET_PATH: String = "res://assets/sprites/long_tom.png"
const FLOW_FRAMES: int = 3
const FRAME_DRY: int = 3
const OBJECT_ID: String = "long_tom"
const MILESTONE: String = "long_tom_100_loads"
const SPRITE_SCALE: float = 2.0
## The long tom node sits on the bottom edge of its square (for Y-sorting).
const BASE_OFFSET_Y: float = 16.0
const BODY_SIZE: Vector2 = Vector2(28, 10)
const PANEL_WIDTH: float = 380.0
const FOUR_DIRS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var _data: Dictionary = {}
var _map: WorldMap
var _modal_open: bool = false

var _placed: bool = false
var _cell: Vector2i
var _node: Node2D
var _sprite: Sprite2D
var _flow_time: float = 0.0
var _running: bool = false
## Buckets shovelled through over the whole game (for the milestone).
var _total_buckets: int = 0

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
	EventBus.long_tom_requested.connect(_on_long_tom_requested)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)


## Water runs through while the ditch feeds it, faster while you shovel.
func _process(delta: float) -> void:
	if _sprite == null:
		return
	if not _is_fed():
		_sprite.frame = FRAME_DRY
		return
	_flow_time += delta
	var fps: float = float(_data["running_frames_per_second" if _running else "flow_frames_per_second"])
	_sprite.frame = floori(_flow_time * fps) % FLOW_FRAMES


func _unhandled_input(event: InputEvent) -> void:
	if _window != null and event.is_action_pressed("ui_cancel"):
		_close_window(true)
		get_viewport().set_input_as_handled()


## True if a watered ditch runs right beside it.
func _is_fed() -> bool:
	return _placed and _has_watered_ditch_beside(_cell)


func _has_watered_ditch_beside(cell: Vector2i) -> bool:
	for dir: Vector2i in FOUR_DIRS:
		if _map.has_ditch_water(cell + dir):
			return true
	return false


# --- Setting up and packing ---

func _on_long_tom_requested(world_position: Vector2, facing: Vector2) -> void:
	if _map == null or _modal_open:
		return
	if not ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"])):
		EventBus.long_tom_failed.emit("You don't have a long tom. The general store sells them once the town is a Settlement.")
		return
	var here: Vector2i = _map.world_to_cell(world_position)
	if _placed:
		if _is_next_to_it(here):
			_pack()
			EventBus.message.emit("You take your long tom apart and pack it up.")
		else:
			EventBus.long_tom_failed.emit("Your long tom is set up somewhere else. Walk back to it to pack it up (L).")
		return

	var step := Vector2i(signi(roundi(facing.x)), 0) if absf(facing.x) > absf(facing.y) \
		else Vector2i(0, signi(roundi(facing.y)))
	if step == Vector2i.ZERO:
		step = Vector2i.DOWN
	var target: Vector2i = here + step
	if not _map.is_diggable(target) or not _has_watered_ditch_beside(target):
		EventBus.long_tom_failed.emit("A long tom needs a ditch to feed it: set it on open ground right beside a watered ditch.")
		return
	_place(target)
	EventBus.message.emit("Your ditch pours into the long tom. Press E next to it to shovel your buckets through.")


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
	_sprite.hframes = FLOW_FRAMES + 1
	_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0, -sheet.get_height() / 2.0)
	_node.add_child(_sprite)
	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = BODY_SIZE
	shape.shape = box
	shape.position = Vector2(0, -BODY_SIZE.y / 2.0)
	body.add_child(shape)
	_node.add_child(body)
	EventBus.long_tom_placed.emit(cell)


func _pack() -> void:
	_placed = false
	_map.set_object(_cell, "")
	if _node != null:
		_node.queue_free()
		_node = null
		_sprite = null
	EventBus.long_tom_packed.emit()


func _is_next_to_it(cell: Vector2i) -> bool:
	return _placed and absi(cell.x - _cell.x) <= 1 and absi(cell.y - _cell.y) <= 1


# --- The long tom window ---

func _on_interact_requested(world_position: Vector2) -> void:
	if _map == null or _modal_open or _window != null:
		return
	var cell: Vector2i = _map.world_to_cell(world_position)
	if not _is_next_to_it(cell) or _map.get_building_near(cell) != "":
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

	_label(box, "LONG TOM", 20)
	_label(box, "Your ditch keeps the water running: all you do is shovel. " +
		"Everything comes out as one concentrate pan holding %d%% of the gold." % roundi(float(_data["gold_kept"]) * 100.0))
	var buckets: int = Inventory.get_paydirt_count()
	_label(box, "Buckets of paydirt carried: %d" % buckets)
	var need: int = int(TownTier.get_milestone(MILESTONE).get("min_loads", 0))
	if need > 0 and not TownTier.is_milestone_done(MILESTONE):
		_label(box, "Buckets through the long tom so far: %d of %d" % [_total_buckets, need])

	var stamina: float = buckets * float(_data["stamina_per_bucket"])
	var minutes: int = roundi(buckets * float(_data["hours_per_bucket"]) * 60.0)
	var run := Button.new()
	if not _is_fed():
		run.text = "The long tom is dry"
		run.disabled = true
		_label(box, "Its ditch has no water. Join the ditch up to the river (V).")
	elif buckets == 0:
		run.text = "No buckets to shovel"
		run.disabled = true
	else:
		run.text = "Shovel %d bucket%s through (%d min, %d stamina)" % [buckets, "" if buckets == 1 else "s", minutes, roundi(stamina)]
		run.disabled = GameState.stamina < stamina
		if run.disabled:
			_label(box, "You're too tired to shovel that much. Rest first.")
	run.pressed.connect(_start_run)
	box.add_child(run)

	var pack := Button.new()
	pack.text = "Pack up the long tom"
	pack.pressed.connect(func() -> void:
		_close_window(true)
		_pack()
		EventBus.message.emit("You take your long tom apart and pack it up."))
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


# --- Shovelling it through ---

func _start_run() -> void:
	var buckets: int = Inventory.get_paydirt_count()
	if buckets == 0 or not _is_fed() or not GameState.use_stamina(buckets * float(_data["stamina_per_bucket"])):
		return
	_close_window(false) # stay modal while working
	_running = true
	var seconds: float = buckets * float(_data["seconds_per_bucket"])
	EventBus.long_tom_run_started.emit(seconds, _node.position)
	await get_tree().create_timer(seconds).timeout

	var grams: float = 0.0
	while Inventory.get_paydirt_count() > 0:
		grams += Inventory.take_paydirt()
	Inventory.add_concentrate(grams * float(_data["gold_kept"]))
	GameState.pass_time(buckets * float(_data["hours_per_bucket"]))
	_running = false
	_total_buckets += buckets
	EventBus.long_tom_ran.emit(buckets)
	EventBus.message.emit("You shovel %d bucket%s through the long tom into one concentrate pan. Pan it out (Q)." \
		% [buckets, "" if buckets == 1 else "s"])
	var need: int = int(TownTier.get_milestone(MILESTONE).get("min_loads", 0))
	if need > 0 and _total_buckets >= need:
		TownTier.complete_milestone(MILESTONE)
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
	return "long_tom"


func save_state() -> Dictionary:
	return { "placed": _placed, "cell": _cell, "total_buckets": _total_buckets }


func load_state(data: Dictionary) -> void:
	if _placed:
		_pack()
	_total_buckets = int(data.get("total_buckets", 0))
	if bool(data.get("placed", false)) and _map != null:
		_place(data["cell"] as Vector2i)

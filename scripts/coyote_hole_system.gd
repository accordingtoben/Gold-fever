extends Node2D
## Coyote holes (tier 3, the Coyote hole kit from the general store): a
## small shaft you sink by yourself and tunnel from, for the richer gravel
## buried deep, under the surface you've been digging.
##   K facing open, dry ground: sink a hole there (long, tiring work). It
##     has to be at least min_squares_from_water from the river or a
##     watered ditch, or it would flood.
##   K facing an old hole: fill it back in.
##   E next to a hole: a window to dig buckets of deep gravel from it.
## How rich the deep gravel is comes from the richest ground within
## search_radius when the hole is sunk, boosted; the window gives a vague
## reading of it. Each hole holds buckets_per_hole buckets, leaner as you
## go. Every bucket risks a cave-in: you lose that bucket and some
## stamina, and scramble out. You can have several holes; they're saved.
## Numbers live in res://data/coyote_hole.json.

const DATA_PATH: String = "res://data/coyote_hole.json"
const DIG_DATA_PATH: String = "res://data/dig.json"
const SHEET_PATH: String = "res://assets/sprites/coyote_hole.png"
const SHEET_FRAMES: int = 3
const OBJECT_ID: String = "coyote_hole"
const SPRITE_SCALE: float = 2.0
## Each hole's node sits on the bottom edge of its square (for Y-sorting).
const BASE_OFFSET_Y: float = 16.0
const BODY_SIZE: Vector2 = Vector2(22, 10)
const PANEL_WIDTH: float = 380.0

var _data: Dictionary = {}
var _grams_at_full: float = 0.0
var _map: WorldMap
var _deposits: DepositGrid
var _rng := RandomNumberGenerator.new()
var _modal_open: bool = false

## cell -> { "deep": richness 0..1, "left": buckets still down there }
var _holes: Dictionary = {}
## cell -> the hole's Node2D (with its sprite as the first child)
var _nodes: Dictionary = {}

# Sinking or filling a hole (timed, with the shovel animation).
var _timer: Timer
var _working: bool = false
var _filling: bool = false
var _target: Vector2i

# Digging buckets from a hole (in the window).
var _ui_layer: CanvasLayer
var _window: Control
var _open_cell: Vector2i
var _running: bool = false
var _crank_time: float = 0.0


func _ready() -> void:
	add_to_group("saveable")
	y_sort_enabled = true
	_data = DataLoader.load_json(DATA_PATH)
	_grams_at_full = float(DataLoader.load_json(DIG_DATA_PATH)["grams_per_bucket_at_full_richness"])
	_rng.randomize()
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_finish_work)
	add_child(_timer)
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 6 # like the shop windows
	add_child(_ui_layer)

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.deposits_generated.connect(func(grid: DepositGrid) -> void: _deposits = grid)
	EventBus.coyote_requested.connect(_on_coyote_requested)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)
	EventBus.passed_out.connect(_cancel_work)


## The windlass crank turns while you work a hole.
func _process(delta: float) -> void:
	if not _running or not _nodes.has(_open_cell):
		return
	_crank_time += delta
	var sprite: Sprite2D = (_nodes[_open_cell] as Node2D).get_child(0)
	sprite.frame = floori(_crank_time * float(_data["crank_frames_per_second"])) % SHEET_FRAMES


func _unhandled_input(event: InputEvent) -> void:
	if _window != null and event.is_action_pressed("ui_cancel"):
		_close_window(true)
		get_viewport().set_input_as_handled()


# --- Sinking and filling holes ---

func _on_coyote_requested(world_position: Vector2, facing: Vector2) -> void:
	if _map == null or _deposits == null or _modal_open or _working:
		return
	if not ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"])):
		EventBus.coyote_failed.emit("You need a coyote hole kit to sink a shaft (general store, Settlement tier).")
		return
	var here: Vector2i = _map.world_to_cell(world_position)
	var step := Vector2i(signi(roundi(facing.x)), 0) if absf(facing.x) > absf(facing.y) \
		else Vector2i(0, signi(roundi(facing.y)))
	if step == Vector2i.ZERO:
		step = Vector2i.DOWN
	var target: Vector2i = here + step

	var filling: bool = _holes.has(target)
	if not filling:
		if not _map.is_diggable(target):
			EventBus.coyote_failed.emit("You can't sink a shaft there. Face open ground.")
			return
		if _too_wet(target):
			EventBus.coyote_failed.emit("Too close to water: the shaft would flood. Try %d squares or more from the river and ditches." \
				% int(_data["min_squares_from_water"]))
			return
	var prefix: String = "fill_" if filling else "sink_"
	if not GameState.use_stamina(float(_data[prefix + "stamina_cost"])):
		EventBus.coyote_failed.emit("Too tired for that much digging. Rest first.")
		return
	_working = true
	_filling = filling
	_target = target
	var seconds: float = float(_data[prefix + "seconds"])
	_timer.start(seconds)
	EventBus.dig_started.emit(seconds) # the miner swings his shovel


func _too_wet(cell: Vector2i) -> bool:
	var r: int = int(_data["min_squares_from_water"]) - 1
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var next: Vector2i = cell + Vector2i(dx, dy)
			if _map.is_water(next) or _map.has_ditch_water(next):
				return true
	return false


func _finish_work() -> void:
	if not _working:
		return
	_working = false
	if _filling:
		_remove_hole(_target)
		GameState.pass_time(float(_data["fill_hours"]))
		EventBus.coyote_filled.emit(_target)
		EventBus.message.emit("You fill the old coyote hole back in.")
		return
	var deep: float = _deep_richness(_target)
	_add_hole(_target, deep, int(_data["buckets_per_hole"]))
	GameState.pass_time(float(_data["sink_hours"]))
	EventBus.coyote_sunk.emit(_target)
	EventBus.message.emit("You sink a coyote hole down to the old gravel. The gravel down there looks %s. Press E next to it to dig." % _reading(deep))


func _cancel_work() -> void:
	if not _working:
		return
	_working = false
	_timer.stop()
	EventBus.dig_cancelled.emit()


## The buried gravel is richer than the surface: the best ground nearby,
## boosted.
func _deep_richness(cell: Vector2i) -> float:
	var r: int = int(_data["search_radius"])
	var best: float = 0.0
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			best = maxf(best, _deposits.get_richness(cell + Vector2i(dx, dy)))
	return clampf(best * float(_data["deep_richness_multiplier"]) + float(_data["deep_richness_bonus"]), 0.0, 1.0)


func _reading(deep: float) -> String:
	for reading: Dictionary in _data["readings"]:
		if deep < float(reading["below"]):
			return str(reading["text"])
	return "rich"


func _add_hole(cell: Vector2i, deep: float, left: int) -> void:
	_holes[cell] = { "deep": deep, "left": left }
	_map.set_object(cell, OBJECT_ID)
	var node := Node2D.new()
	node.position = _map.cell_to_world(cell) + Vector2(0, BASE_OFFSET_Y)
	add_child(node)
	var sheet: Texture2D = load(SHEET_PATH)
	var sprite := Sprite2D.new()
	sprite.texture = sheet
	sprite.hframes = SHEET_FRAMES
	sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.offset = Vector2(0, -sheet.get_height() / 2.0)
	node.add_child(sprite)
	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = BODY_SIZE
	shape.shape = box
	shape.position = Vector2(0, -BODY_SIZE.y / 2.0)
	body.add_child(shape)
	node.add_child(body)
	_nodes[cell] = node


func _remove_hole(cell: Vector2i) -> void:
	_holes.erase(cell)
	_map.set_object(cell, "")
	if _nodes.has(cell):
		(_nodes[cell] as Node2D).queue_free()
		_nodes.erase(cell)


## The hole on or next to `cell`, or (-1, -1) if none.
func _hole_near(cell: Vector2i) -> Vector2i:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var next: Vector2i = cell + Vector2i(dx, dy)
			if _holes.has(next):
				return next
	return Vector2i(-1, -1)


# --- The hole's window ---

func _on_interact_requested(world_position: Vector2) -> void:
	if _map == null or _modal_open or _window != null or _working:
		return
	var cell: Vector2i = _map.world_to_cell(world_position)
	var hole: Vector2i = _hole_near(cell)
	if hole.x < 0 or _map.get_building_near(cell) != "":
		return
	_open_cell = hole
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	_build_window()


func _build_window() -> void:
	var hole: Dictionary = _holes[_open_cell]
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

	_label(box, "COYOTE HOLE", 20)
	var left: int = int(hole["left"])
	var room: int = Inventory.paydirt_capacity - Inventory.get_paydirt_count()
	var cost: float = float(_data["bucket_stamina_cost"])
	var minutes: int = roundi(float(_data["bucket_hours"]) * 60.0)
	if left <= 0:
		_label(box, "The drift is worked out: there's no pay gravel left down here.")
	else:
		_label(box, "The gravel down here looks %s." % _reading(float(hole["deep"])))
		_label(box, "Buckets of pay gravel left in the drift: about %d" % left)
	_label(box, "Your buckets: %d of %d full.   Each bucket risks a cave-in." % [Inventory.get_paydirt_count(), Inventory.paydirt_capacity])

	var can_dig: bool = left > 0 and room > 0
	var one := Button.new()
	one.text = "Dig one bucket (%d min, %d stamina)" % [minutes, roundi(cost)]
	one.disabled = not can_dig or GameState.stamina < cost
	one.pressed.connect(_start_run.bind(1))
	box.add_child(one)
	var count: int = mini(room, left)
	var all := Button.new()
	all.text = "Fill your empty buckets (%d)" % count
	all.disabled = not can_dig or count < 2 or GameState.stamina < cost
	all.pressed.connect(_start_run.bind(count))
	box.add_child(all)
	if room <= 0 and left > 0:
		_label(box, "Your buckets are full. Wash them first.")
	elif GameState.stamina < cost and can_dig:
		_label(box, "You're too tired to work down there. Rest first.")

	box.add_child(HSeparator.new())
	var leave := Button.new()
	leave.text = "Leave (Esc)"
	leave.pressed.connect(_close_window.bind(true))
	box.add_child(leave)
	(one if not one.disabled else leave).grab_focus.call_deferred()


func _close_window(release: bool) -> void:
	if _window != null:
		_window.queue_free()
		_window = null
	if release:
		EventBus.clock_paused.emit(false)
		EventBus.modal_closed.emit()


# --- Digging the deep gravel ---

func _start_run(buckets: int) -> void:
	_close_window(false) # stay modal while working
	_running = true
	_crank_time = 0.0
	var hole: Dictionary = _holes[_open_cell]
	EventBus.coyote_run_started.emit(_nodes[_open_cell].position)
	var dug: int = 0
	var caved: bool = false
	var hours: float = 0.0
	for i: int in buckets:
		if int(hole["left"]) <= 0 or Inventory.is_paydirt_full() \
				or not GameState.use_stamina(float(_data["bucket_stamina_cost"])):
			break
		await get_tree().create_timer(float(_data["bucket_seconds"])).timeout
		hours += float(_data["bucket_hours"])
		if _rng.randf() < float(_data["cave_in_chance"]):
			caved = true
			GameState.use_stamina(minf(float(_data["cave_in_stamina_cost"]), GameState.stamina))
			hours += float(_data["cave_in_hours"])
			hole["left"] = int(hole["left"]) - 1 # that stretch is buried for good
			EventBus.coyote_caved_in.emit()
			break
		var deep: float = float(hole["deep"])
		var grams: float = deep * _grams_at_full * (1.0 + _rng.randf_range(-1.0, 1.0) * float(_data["yield_variance"]))
		Inventory.add_paydirt(maxf(grams, 0.0))
		hole["deep"] = deep * (1.0 - float(_data["depletion_per_bucket"]))
		hole["left"] = int(hole["left"]) - 1
		dug += 1

	GameState.pass_time(hours)
	_running = false
	(_nodes[_open_cell] as Node2D).get_child(0).frame = 0
	EventBus.coyote_run_finished.emit(dug)
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()
	if caved:
		EventBus.message.emit("Part of the drift caves in! You scramble out with %d bucket%s, shaken." % [dug, "" if dug == 1 else "s"])
	elif int(hole["left"]) <= 0:
		EventBus.message.emit("You haul up %d bucket%s. That's the last of the pay gravel in this hole." % [dug, "" if dug == 1 else "s"])
	else:
		EventBus.message.emit("You haul up %d bucket%s of deep gravel." % [dug, "" if dug == 1 else "s"])


func _label(parent: Container, text: String, font_size: int = 14) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(PANEL_WIDTH - 28.0, 0)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


## Every hole's square, for the minimap.
func get_hole_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	cells.assign(_holes.keys())
	return cells


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "coyote_holes"


func save_state() -> Dictionary:
	var holes: Array = []
	for cell: Vector2i in _holes:
		holes.append({ "cell": cell, "deep": _holes[cell]["deep"], "left": _holes[cell]["left"] })
	return { "holes": holes }


func load_state(data: Dictionary) -> void:
	if _map == null:
		return
	for cell: Vector2i in _holes.keys():
		_remove_hole(cell)
	for hole: Dictionary in data.get("holes", []):
		_add_hole(hole["cell"] as Vector2i, float(hole["deep"]), int(hole["left"]))
		EventBus.coyote_sunk.emit(hole["cell"] as Vector2i)

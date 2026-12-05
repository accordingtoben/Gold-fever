extends Node2D
## Ditches (tier 3, the Ditch & flume kit from the general store): bring
## the river to your claim instead of hauling everything to the river.
##   V facing open ground: dig a ditch square there (shovel animation,
##     stamina, game time). A new square has to join the river or a ditch
##     you've already dug, so ditches always grow out from the river.
##   V facing a ditch square: fill it back in.
## Water runs along every ditch square connected to the river. A watered
## ditch counts as water for panning, classifying and setting up the rocker
## (WorldMap.is_near_water), and it feeds the long tom (LongTomSystem).
## Ditch squares across the sandy riverbank are built as wooden flumes.
## You can step over a ditch, but you can't dig paydirt in one.
## Ditches are saved. Numbers live in res://data/ditch.json.

const DATA_PATH: String = "res://data/ditch.json"
const FOUR_DIRS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
## Width of the channel, in pixels (a map square is 32).
const CHANNEL: float = 12.0
const COLOR_EARTH: Color = Color("#4a3522")
const COLOR_DRY: Color = Color("#6b5137")
const COLOR_WATER: Color = Color("#3a6ea5")
const COLOR_RIPPLE: Color = Color("#8ab8e0")
const COLOR_WOOD: Color = Color("#9a6a3a")
const COLOR_WOOD_DARK: Color = Color("#5e3d22")
const RIPPLES_PER_SECOND: float = 3.0

var _data: Dictionary = {}
var _map: WorldMap
var _modal_open: bool = false
var _working: bool = false
var _target: Vector2i
var _filling: bool = false
var _timer: Timer
var _ripple_step: int = 0
var _ripple_time: float = 0.0


func _ready() -> void:
	add_to_group("saveable")
	_data = DataLoader.load_json(DATA_PATH)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_finish)
	add_child(_timer)
	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.ditch_requested.connect(_on_ditch_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)
	EventBus.passed_out.connect(_cancel)


## Ripples drift along the watered ditches.
func _process(delta: float) -> void:
	if _map == null or _map.get_ditch_cells().is_empty():
		return
	_ripple_time += delta
	var step: int = floori(_ripple_time * RIPPLES_PER_SECOND)
	if step != _ripple_step:
		_ripple_step = step
		queue_redraw()


# --- Digging and filling ---

func _on_ditch_requested(world_position: Vector2, facing: Vector2) -> void:
	if _map == null or _modal_open or _working:
		return
	if not ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"])):
		EventBus.ditch_failed.emit("You need a ditch & flume kit to dig ditches (general store, Settlement tier).")
		return
	var here: Vector2i = _map.world_to_cell(world_position)
	var step := Vector2i(signi(roundi(facing.x)), 0) if absf(facing.x) > absf(facing.y) \
		else Vector2i(0, signi(roundi(facing.y)))
	if step == Vector2i.ZERO:
		step = Vector2i.DOWN
	var target: Vector2i = here + step

	var filling: bool = _map.is_ditch(target)
	if not filling:
		if not _map.is_diggable(target):
			EventBus.ditch_failed.emit("You can't dig a ditch there. Face open ground.")
			return
		if not _joins_water(target):
			EventBus.ditch_failed.emit("A ditch has to start at the river or join one you've dug.")
			return
	var prefix: String = "fill_" if filling else "dig_"
	if not GameState.use_stamina(float(_data[prefix + "stamina_cost"])):
		EventBus.ditch_failed.emit("Too tired to dig. Rest first.")
		return
	_working = true
	_filling = filling
	_target = target
	var seconds: float = float(_data[prefix + "seconds"])
	_timer.start(seconds)
	EventBus.dig_started.emit(seconds) # the miner swings his shovel


## True if `cell` touches the river or an existing ditch (not diagonally).
func _joins_water(cell: Vector2i) -> bool:
	for dir: Vector2i in FOUR_DIRS:
		if _map.is_water(cell + dir) or _map.is_ditch(cell + dir):
			return true
	return false


func _finish() -> void:
	if not _working:
		return
	_working = false
	var prefix: String = "fill_" if _filling else "dig_"
	if _filling:
		_map.set_ditch(_target, false, true)
	else:
		_map.set_ditch(_target, false)
	_update_flow()
	GameState.pass_time(float(_data[prefix + "hours"]))
	EventBus.ditch_dug.emit(_target, not _filling)
	if _filling:
		EventBus.message.emit("You fill that stretch of ditch back in.")
	elif _map.has_ditch_water(_target):
		EventBus.message.emit("Water runs into your new ditch.")
	else:
		EventBus.message.emit("You dig a stretch of ditch. It's dry: join it up to the river.")


func _cancel() -> void:
	if not _working:
		return
	_working = false
	_timer.stop()
	EventBus.dig_cancelled.emit()


## Water runs from the river along every connected ditch square.
func _update_flow() -> void:
	var cells: Array[Vector2i] = _map.get_ditch_cells()
	for cell: Vector2i in cells:
		_map.set_ditch(cell, false)
	var queue: Array[Vector2i] = []
	for cell: Vector2i in cells:
		for dir: Vector2i in FOUR_DIRS:
			if _map.is_water(cell + dir):
				queue.append(cell)
				break
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if _map.has_ditch_water(cell):
			continue
		_map.set_ditch(cell, true)
		for dir: Vector2i in FOUR_DIRS:
			var next: Vector2i = cell + dir
			if _map.is_ditch(next) and not _map.has_ditch_water(next):
				queue.append(next)
	queue_redraw()
	EventBus.ditches_changed.emit(cells)


# --- Drawing ---

func _draw() -> void:
	if _map == null:
		return
	var half: float = _map.tile_px / 2.0
	for cell: Vector2i in _map.get_ditch_cells():
		var c: Vector2 = _map.cell_to_world(cell) - global_position
		var flume: bool = _map.get_terrain(cell) == WorldMap.Terrain.BANK
		var wet: bool = _map.has_ditch_water(cell)
		var arms: Array[Vector2i] = []
		for dir: Vector2i in FOUR_DIRS:
			if _map.is_ditch(cell + dir) or _map.is_water(cell + dir):
				arms.append(dir)
		# banks of the channel (or the flume's wooden sides), then the inside
		var outer: float = CHANNEL + (6.0 if flume else 4.0)
		var side_color: Color = COLOR_WOOD_DARK if flume else COLOR_EARTH
		_channel(c, half, arms, outer, side_color)
		if flume:
			_channel(c, half, arms, CHANNEL + 2.0, COLOR_WOOD)
		_channel(c, half, arms, CHANNEL - (2.0 if flume else 0.0), COLOR_WATER if wet else COLOR_DRY)
		if wet:
			_ripples(cell, c, half, arms)


## A square in the middle plus an arm out to each connected side.
func _channel(c: Vector2, half: float, arms: Array[Vector2i], width: float, color: Color) -> void:
	var w: float = width / 2.0
	draw_rect(Rect2(c - Vector2(w, w), Vector2(width, width)), color)
	for dir: Vector2i in arms:
		var d := Vector2(dir)
		var end: Vector2 = c + d * half
		var rect := Rect2(c, Vector2.ZERO).expand(end)
		rect = rect.grow_individual(w if d.x == 0 else 0.0, w if d.y == 0 else 0.0, w if d.x == 0 else 0.0, w if d.y == 0 else 0.0)
		draw_rect(rect, color)


## A few light flecks that step along the channel so the water looks alive.
func _ripples(cell: Vector2i, c: Vector2, half: float, arms: Array[Vector2i]) -> void:
	var phase: int = (_ripple_step + cell.x * 3 + cell.y * 5) % 4
	for dir: Vector2i in arms:
		var d := Vector2(dir)
		var along: float = (phase / 4.0) * half
		var side: Vector2 = Vector2(-d.y, d.x) * (2.0 if (phase % 2) == 0 else -2.0)
		draw_rect(Rect2(c + d * along + side - Vector2(1.5, 1.5), Vector2(3, 3)), COLOR_RIPPLE)


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "ditches"


func save_state() -> Dictionary:
	return { "cells": _map.get_ditch_cells() if _map != null else [] }


func load_state(data: Dictionary) -> void:
	if _map == null:
		return
	for cell: Vector2i in _map.get_ditch_cells():
		_map.set_ditch(cell, false, true)
	for cell: Variant in data.get("cells", []):
		_map.set_ditch(cell as Vector2i, false)
	_update_flow()

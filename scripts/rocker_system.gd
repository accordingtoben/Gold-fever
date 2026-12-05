extends Node2D
## The rocker (cradle), a tier 2 tool from the general store: it does the
## washing for you, as long as you feed it, rock it and keep water in it.
##   G facing open ground at the river's edge: set the rocker down there
##     (it has to be next to water, for bucketing water in). G next to it:
##     pack it up.
##   E next to it: wash every bucket of paydirt you carry in the
##     RockerMinigame. The gold its riffles catch becomes one concentrate
##     pan, which you clean up with your pan at the river (Q).
## Time stops while you work and is added on at the end (hours_per_bucket).
## Where the rocker stands is saved. Numbers live in res://data/rocker.json.

const DATA_PATH: String = "res://data/rocker.json"
const SHEET_PATH: String = "res://assets/sprites/rocker.png"
const SHEET_FRAMES: int = 3
const FRAME_LEVEL: int = 1
## Frames played while rocking: level, tip right, level, tip left.
const ROCK_CYCLE: Array[int] = [1, 2, 1, 0]
const OBJECT_ID: String = "rocker"
const SPRITE_SCALE: float = 2.0
## The rocker node sits on the bottom edge of its square (for Y-sorting).
const BASE_OFFSET_Y: float = 16.0
const BODY_SIZE: Vector2 = Vector2(26, 10)

var _data: Dictionary = {}
var _map: WorldMap
var _modal_open: bool = false

var _placed: bool = false
var _cell: Vector2i
var _rocker: Node2D
var _sprite: Sprite2D
var _rock_time: float = 0.0

var _ui_layer: CanvasLayer
var _game: RockerMinigame
var _buckets: int = 0


func _ready() -> void:
	add_to_group("saveable")
	y_sort_enabled = true
	_data = DataLoader.load_json(DATA_PATH)
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 10 # like the panning minigame
	add_child(_ui_layer)

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.rocker_requested.connect(_on_rocker_requested)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)


## The world sprite rocks while you're working it.
func _process(delta: float) -> void:
	if _sprite == null:
		return
	if _game == null:
		_sprite.frame = FRAME_LEVEL
		return
	_rock_time += delta
	_sprite.frame = ROCK_CYCLE[floori(_rock_time * float(_data["rocking_frames_per_second"])) % ROCK_CYCLE.size()]


# --- Setting up and packing ---

func _on_rocker_requested(world_position: Vector2, facing: Vector2) -> void:
	if _map == null or _modal_open:
		return
	if not ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"])):
		EventBus.rocker_failed.emit("You don't have a rocker. The general store sells them once the town is a Boomtown.")
		return
	var here: Vector2i = _map.world_to_cell(world_position)
	if _placed:
		if _is_next_to_rocker(here):
			_pack()
			EventBus.message.emit("You pick up your rocker.")
		else:
			EventBus.rocker_failed.emit("Your rocker is set up somewhere else. Walk back to it to pack it up (G).")
		return

	var step := Vector2i(signi(roundi(facing.x)), 0) if absf(facing.x) > absf(facing.y) \
		else Vector2i(0, signi(roundi(facing.y)))
	if step == Vector2i.ZERO:
		step = Vector2i.DOWN
	var target: Vector2i = here + step
	if not _map.is_diggable(target) or not _map.is_near_water(target):
		EventBus.rocker_failed.emit("Set the rocker on open ground right at the river's edge (face the spot and press G).")
		return
	_place(target)
	EventBus.message.emit("You set your rocker by the river. Press E next to it to wash your buckets.")


func _place(cell: Vector2i) -> void:
	_cell = cell
	_placed = true
	_map.set_object(cell, OBJECT_ID)
	_rocker = Node2D.new()
	_rocker.position = _map.cell_to_world(cell) + Vector2(0, BASE_OFFSET_Y)
	add_child(_rocker)
	var sheet: Texture2D = load(SHEET_PATH)
	_sprite = Sprite2D.new()
	_sprite.texture = sheet
	_sprite.hframes = SHEET_FRAMES
	_sprite.frame = FRAME_LEVEL
	_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0, -sheet.get_height() / 2.0)
	_rocker.add_child(_sprite)
	# You can't walk through it.
	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = BODY_SIZE
	shape.shape = box
	shape.position = Vector2(0, -BODY_SIZE.y / 2.0)
	body.add_child(shape)
	_rocker.add_child(body)
	EventBus.rocker_placed.emit(cell)


func _pack() -> void:
	_placed = false
	_map.set_object(_cell, "")
	if _rocker != null:
		_rocker.queue_free()
		_rocker = null
		_sprite = null
	EventBus.rocker_packed.emit()


func _is_next_to_rocker(cell: Vector2i) -> bool:
	return _placed and absi(cell.x - _cell.x) <= 1 and absi(cell.y - _cell.y) <= 1


# --- Working it ---

func _on_interact_requested(world_position: Vector2) -> void:
	if _map == null or _modal_open or _game != null:
		return
	var cell: Vector2i = _map.world_to_cell(world_position)
	if not _is_next_to_rocker(cell) or _map.get_building_near(cell) != "":
		return
	if Inventory.get_paydirt_count() == 0:
		EventBus.rocker_failed.emit("No buckets of paydirt to wash. The rocker takes raw buckets: dig some (Space).")
		return
	var buckets: Array[float] = []
	while Inventory.get_paydirt_count() > 0:
		buckets.append(Inventory.take_paydirt())
	_buckets = buckets.size()
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	_game = RockerMinigame.new()
	_game.setup(_data, buckets)
	_game.finished.connect(_on_finished)
	_ui_layer.add_child(_game)
	_rock_time = 0.0
	EventBus.rocker_started.emit()


func _on_finished(caught: float, leftover: Array[float]) -> void:
	var washed: float = _game.buckets_washed()
	_game.queue_free()
	_game = null
	for grams: float in leftover:
		Inventory.add_paydirt(grams)
	if caught > 0.0:
		Inventory.add_concentrate(caught)
	GameState.pass_time(washed * float(_data["hours_per_bucket"]))
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()
	EventBus.rocker_finished.emit(caught)
	if caught > 0.0:
		EventBus.message.emit("Your rocker caught %.2f g. Clean up the concentrate with your pan at the river (Q)." % caught)
	else:
		EventBus.message.emit("Nothing washed through the rocker.")


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "rocker"


func save_state() -> Dictionary:
	return { "placed": _placed, "cell": _cell }


func load_state(data: Dictionary) -> void:
	if _placed:
		_pack()
	if bool(data.get("placed", false)) and _map != null:
		_place(data["cell"] as Vector2i)

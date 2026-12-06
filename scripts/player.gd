extends CharacterBody2D
## Top-down player: 8-direction movement with acceleration/friction,
## a smoothed follow camera (child node "Camera2D"), and the miner sprite
## (child node "Sprite2D" showing assets/sprites/miner.png), which faces the
## way you walk and plays a walk cycle while moving. While a dig is in
## progress (EventBus.dig_started) the miner stands still and swings the
## shovel, sending EventBus.dig_stroke each time it hits the ground. The
## same shovel swing feeds the sluice box (EventBus.sluice_run_started),
## sending sluice_stroke instead.
## Sleeping in the tent (CampSystem): he walks to the door and vanishes
## inside, then in the morning climbs out and walks clear of it.
## Sends dig/classify/pan/sample/interact requests on EventBus; stands still while a
## minigame or shop window is open.
## Tuning values are loaded from res://data/player.json.

const DATA_PATH: String = "res://data/player.json"

## Layout of miner.png (see assets/sprites/generate_miner.py).
const SHEET_COLUMNS: int = 3
const SHEET_ROWS: int = 6
const ROW_DOWN: int = 0
const ROW_LEFT: int = 1
const ROW_RIGHT: int = 2
const ROW_UP: int = 3
const ROW_DIG_LEFT: int = 4
const ROW_DIG_RIGHT: int = 5
## Dig columns: shovel raised, strikes the ground, lifts the dirt.
const DIG_CYCLE: Array[int] = [0, 1, 2]
const DIG_STRIKE_COLUMN: int = 1
## Columns to step through while walking: left foot, stand, right foot, stand.
const WALK_CYCLE: Array[int] = [1, 0, 2, 0]
## Lifts the sprite so the boots, not the middle, sit on the player's spot.
const SPRITE_OFFSET: Vector2 = Vector2(0, -4)
## Slower than this (pixels/second) counts as standing still.
const WALK_MIN_SPEED: float = 10.0
## How long it takes to duck into / out of the tent.
const TENT_FADE_SECONDS: float = 0.35
## Report the position (for the minimap) after moving this far.
const REPORT_DISTANCE: float = 4.0

var move_speed: float = 0.0
var acceleration: float = 0.0
var friction: float = 0.0
var walk_fps: float = 0.0
var dig_fps: float = 0.0
var _walk_time: float = 0.0

var _digging: bool = false
var _dig_time: float = 0.0
var _dig_column: int = -1
## Which way to dig: the dig frames only face left or right, so this keeps
## the last sideways direction walked (-1 left, 1 right).
var _dig_side: int = 1
## The shovel is feeding the sluice rather than digging the ground.
var _sluicing: bool = false
## Walking under script control (into or out of the tent).
var _auto_walking: bool = false
var _reported_position: Vector2 = Vector2.INF
var _reported_facing: Vector2 = Vector2.ZERO

## Last non-zero direction moved; later steps use this for dig/pan targeting.
var facing: Vector2 = Vector2.DOWN

## True while a minigame or shop window has taken over input.
var _busy: bool = false

@onready var camera: Camera2D = $Camera2D
@onready var sprite: Sprite2D = $Sprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	add_to_group("saveable")
	_ensure_input_actions()
	EventBus.player_spawn_requested.connect(_on_spawn_requested)
	EventBus.modal_opened.connect(func() -> void: _busy = true)
	EventBus.modal_closed.connect(func() -> void: _busy = false)
	EventBus.dig_started.connect(_on_dig_started)
	EventBus.sluice_run_started.connect(_on_sluice_run_started)
	EventBus.sluice_ran.connect(func(_loads: int) -> void:
		_digging = false
		_sluicing = false)
	# The long tom is fed the same way (strokes count as sluice_stroke).
	EventBus.long_tom_run_started.connect(_on_sluice_run_started)
	EventBus.long_tom_ran.connect(func(_buckets: int) -> void:
		_digging = false
		_sluicing = false)
	EventBus.ditch_dug.connect(func(_cell: Vector2i, _dug: bool) -> void: _digging = false)
	EventBus.coyote_sunk.connect(func(_cell: Vector2i) -> void: _digging = false)
	EventBus.coyote_filled.connect(func(_cell: Vector2i) -> void: _digging = false)
	EventBus.coyote_run_started.connect(_on_coyote_run_started)
	EventBus.coyote_run_finished.connect(func(_buckets: int) -> void: _digging = false)
	EventBus.dug.connect(func(_cell: Vector2i) -> void: _digging = false)
	EventBus.dig_cancelled.connect(func() -> void: _digging = false)
	EventBus.camp_sleep_started.connect(_on_camp_sleep_started)
	EventBus.camp_sleep_finished.connect(_on_camp_sleep_finished)
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	move_speed = float(data["move_speed"])
	acceleration = float(data["acceleration"])
	friction = float(data["friction"])
	walk_fps = float(data["walk_frames_per_second"])
	dig_fps = float(data["dig_frames_per_second"])

	sprite.hframes = SHEET_COLUMNS
	sprite.vframes = SHEET_ROWS
	sprite.offset = SPRITE_OFFSET
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST # crisp pixels

	var zoom: float = float(data["camera_zoom"])
	camera.zoom = Vector2(zoom, zoom)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = float(data["camera_smoothing_speed"])
	camera.make_current()


func _physics_process(delta: float) -> void:
	# get_vector already normalizes, so diagonals aren't faster.
	var input_dir: Vector2 = Vector2.ZERO
	if not _busy and not _digging:
		input_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if input_dir != Vector2.ZERO:
		facing = input_dir
		if absf(input_dir.x) > 0.1:
			_dig_side = -1 if input_dir.x < 0.0 else 1
		velocity = velocity.move_toward(input_dir * move_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	move_and_slide()
	_report_position()
	_animate(delta)


func _on_sluice_run_started(_seconds: float, sluice_position: Vector2) -> void:
	_on_dig_started(0.0)
	_sluicing = true
	var dx: float = sluice_position.x - global_position.x
	if absf(dx) > 4.0:
		_dig_side = -1 if dx < 0.0 else 1


## Digging gravel out of a coyote hole: swing the shovel facing the hole.
func _on_coyote_run_started(hole_position: Vector2) -> void:
	_on_dig_started(0.0)
	var dx: float = hole_position.x - global_position.x
	if absf(dx) > 4.0:
		_dig_side = -1 if dx < 0.0 else 1


func _on_dig_started(_seconds: float) -> void:
	_digging = true
	_dig_time = 0.0
	_dig_column = -1


## Picks the sprite row from the facing direction and steps the walk cycle
## while moving; stands still on the "stand" frame otherwise. While digging,
## plays the shovel cycle instead.
func _animate(delta: float) -> void:
	if _digging:
		_dig_time += delta
		var dig_column: int = DIG_CYCLE[floori(_dig_time * dig_fps) % DIG_CYCLE.size()]
		if dig_column != _dig_column and dig_column == DIG_STRIKE_COLUMN:
			if _sluicing:
				EventBus.sluice_stroke.emit()
			else:
				EventBus.dig_stroke.emit()
		_dig_column = dig_column
		sprite.frame_coords = Vector2i(dig_column, ROW_DIG_LEFT if _dig_side < 0 else ROW_DIG_RIGHT)
		return

	var row: int
	if absf(facing.x) > absf(facing.y):
		row = ROW_LEFT if facing.x < 0.0 else ROW_RIGHT
	else:
		row = ROW_UP if facing.y < 0.0 else ROW_DOWN

	var column: int = 0
	if velocity.length() > WALK_MIN_SPEED or _auto_walking:
		_walk_time += delta
		column = WALK_CYCLE[floori(_walk_time * walk_fps) % WALK_CYCLE.size()]
	else:
		_walk_time = 0.0
	sprite.frame_coords = Vector2i(column, row)


func _unhandled_input(event: InputEvent) -> void:
	if _busy or _digging:
		return
	if event.is_action_pressed("dig"):
		EventBus.dig_requested.emit(global_position)
	elif event.is_action_pressed("classify"):
		EventBus.classify_requested.emit(global_position)
	elif event.is_action_pressed("tent"):
		EventBus.tent_requested.emit(global_position, facing)
	elif event.is_action_pressed("sluice"):
		EventBus.sluice_requested.emit(global_position, facing)
	elif event.is_action_pressed("rocker"):
		EventBus.rocker_requested.emit(global_position, facing)
	elif event.is_action_pressed("ditch"):
		EventBus.ditch_requested.emit(global_position, facing)
	elif event.is_action_pressed("long_tom"):
		EventBus.long_tom_requested.emit(global_position, facing)
	elif event.is_action_pressed("coyote"):
		EventBus.coyote_requested.emit(global_position, facing)
	elif event.is_action_pressed("water_wheel"):
		EventBus.water_wheel_requested.emit(global_position, facing)
	elif event.is_action_pressed("arrastra"):
		EventBus.arrastra_requested.emit(global_position, facing)
	elif event.is_action_pressed("pan"):
		EventBus.pan_requested.emit(global_position)
	elif event.is_action_pressed("sample"):
		EventBus.sample_requested.emit(global_position)
	elif event.is_action_pressed("interact"):
		EventBus.interact_requested.emit(global_position)


# --- Tent ---

func _on_camp_sleep_started(door: Vector2) -> void:
	collision.disabled = true # step through the tent's own blocking box
	await _walk_to(door)
	var fade_out := create_tween()
	fade_out.tween_property(sprite, "modulate:a", 0.0, TENT_FADE_SECONDS)
	await fade_out.finished
	EventBus.player_in_tent.emit()


func _on_camp_sleep_finished(door: Vector2, outside: Vector2) -> void:
	global_position = door
	facing = Vector2.DOWN
	var fade_in := create_tween()
	fade_in.tween_property(sprite, "modulate:a", 1.0, TENT_FADE_SECONDS)
	await fade_in.finished
	await _walk_to(outside)
	collision.disabled = false
	EventBus.player_left_tent.emit()


## Walks (with the walk animation) straight to `target` at normal speed.
func _walk_to(target: Vector2) -> void:
	var to_target: Vector2 = target - global_position
	if to_target.length() < 1.0:
		return
	facing = to_target.normalized()
	_auto_walking = true
	var walk := create_tween()
	walk.tween_property(self, "global_position", target, to_target.length() / move_speed)
	await walk.finished
	_auto_walking = false


## Moves to the spawn point, keeps the camera inside the map, and snaps the
## camera there (so it doesn't glide in from the origin).
func _on_spawn_requested(world_position: Vector2, world_bounds: Rect2) -> void:
	global_position = world_position
	velocity = Vector2.ZERO
	camera.limit_left = int(world_bounds.position.x)
	camera.limit_top = int(world_bounds.position.y)
	camera.limit_right = int(world_bounds.end.x)
	camera.limit_bottom = int(world_bounds.end.y)
	camera.reset_smoothing()
	_report_position()


## Tells the minimap where he is, whenever he's moved a little or turned.
func _report_position() -> void:
	if global_position.distance_to(_reported_position) < REPORT_DISTANCE and facing == _reported_facing:
		return
	_reported_position = global_position
	_reported_facing = facing
	EventBus.player_moved.emit(global_position, facing)


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "player"


func save_state() -> Dictionary:
	return { "position": global_position, "facing": facing }


func load_state(data: Dictionary) -> void:
	global_position = data["position"]
	facing = data.get("facing", Vector2.DOWN)
	velocity = Vector2.ZERO
	camera.reset_smoothing()


## Registers default keys for any action not already defined in
## Project Settings > Input Map (rebinding there takes precedence):
## WASD/arrows move, Space dig, F classify, Q pan, R soil sample, T tent,
## B sluice box, G rocker, V ditch, L long tom, K coyote hole, N water wheel, X arrastra,
## Tab big map,
## E interact (shops, tent),
## Space tilts the pan in the minigame, H skips the tutorial, M mutes sound,
## C opens the character screen, J the journal, Esc opens the pause menu.
func _ensure_input_actions() -> void:
	var bindings: Dictionary = {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"dig": [KEY_SPACE],
		"pan": [KEY_Q],
		"pan_tilt": [KEY_SPACE],
		"interact": [KEY_E],
		"sample": [KEY_R],
		"classify": [KEY_F],
		"character": [KEY_C],
		"journal": [KEY_J],
		"tent": [KEY_T],
		"sluice": [KEY_B],
		"rocker": [KEY_G],
		"ditch": [KEY_V],
		"long_tom": [KEY_L],
		"coyote": [KEY_K],
		"water_wheel": [KEY_N],
		"arrastra": [KEY_X],
		"map": [KEY_TAB],
		"skip_tutorial": [KEY_H],
		"mute": [KEY_M],
		"pause_menu": [KEY_ESCAPE],
	}
	for action: String in bindings:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: int in bindings[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)

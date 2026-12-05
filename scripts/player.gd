extends CharacterBody2D
## Top-down player: 8-direction movement with acceleration/friction,
## and a smoothed follow camera (child node "Camera2D").
## Sends dig/classify/pan/sample/interact requests on EventBus; stands still while a
## minigame or shop window is open.
## Tuning values are loaded from res://data/player.json.

const DATA_PATH: String = "res://data/player.json"

var move_speed: float = 0.0
var acceleration: float = 0.0
var friction: float = 0.0

## Last non-zero direction moved; later steps use this for dig/pan targeting.
var facing: Vector2 = Vector2.DOWN

## True while a minigame or shop window has taken over input.
var _busy: bool = false

@onready var camera: Camera2D = $Camera2D


func _ready() -> void:
	add_to_group("saveable")
	_ensure_input_actions()
	EventBus.player_spawn_requested.connect(_on_spawn_requested)
	EventBus.modal_opened.connect(func() -> void: _busy = true)
	EventBus.modal_closed.connect(func() -> void: _busy = false)
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	move_speed = float(data["move_speed"])
	acceleration = float(data["acceleration"])
	friction = float(data["friction"])

	var zoom: float = float(data["camera_zoom"])
	camera.zoom = Vector2(zoom, zoom)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = float(data["camera_smoothing_speed"])
	camera.make_current()


func _physics_process(delta: float) -> void:
	# get_vector already normalizes, so diagonals aren't faster.
	var input_dir: Vector2 = Vector2.ZERO
	if not _busy:
		input_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if input_dir != Vector2.ZERO:
		facing = input_dir
		velocity = velocity.move_toward(input_dir * move_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	move_and_slide()


func _unhandled_input(event: InputEvent) -> void:
	if _busy:
		return
	if event.is_action_pressed("dig"):
		EventBus.dig_requested.emit(global_position)
	elif event.is_action_pressed("classify"):
		EventBus.classify_requested.emit(global_position)
	elif event.is_action_pressed("pan"):
		EventBus.pan_requested.emit(global_position)
	elif event.is_action_pressed("sample"):
		EventBus.sample_requested.emit(global_position)
	elif event.is_action_pressed("interact"):
		EventBus.interact_requested.emit(global_position)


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
## WASD/arrows move, Space dig, C classify, Q pan, R soil sample, E interact (shops),
## Space tilts the pan in the minigame, H skips the tutorial, M mutes sound,
## Esc opens the pause menu.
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
		"classify": [KEY_C],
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

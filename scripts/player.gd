extends CharacterBody2D
## Top-down player: 8-direction movement with acceleration/friction,
## and a smoothed follow camera (child node "Camera2D").
## Tuning values are loaded from res://data/player.json.

const DATA_PATH: String = "res://data/player.json"

var move_speed: float = 0.0
var acceleration: float = 0.0
var friction: float = 0.0

## Last non-zero direction moved; later steps use this for dig/pan targeting.
var facing: Vector2 = Vector2.DOWN

@onready var camera: Camera2D = $Camera2D


func _enter_tree() -> void:
	# Joined here (not _ready) so the map can find us during its own setup.
	add_to_group("player")


func _ready() -> void:
	_ensure_input_actions()
	var data: Dictionary = _load_data()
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
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if input_dir != Vector2.ZERO:
		facing = input_dir
		velocity = velocity.move_toward(input_dir * move_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	move_and_slide()


## Keeps the camera inside the map and snaps it to the player's current
## position (so it doesn't glide in from the origin after a teleport).
func set_camera_limits(world_rect: Rect2) -> void:
	camera.limit_left = int(world_rect.position.x)
	camera.limit_top = int(world_rect.position.y)
	camera.limit_right = int(world_rect.end.x)
	camera.limit_bottom = int(world_rect.end.y)
	camera.reset_smoothing()


func _load_data() -> Dictionary:
	var file: FileAccess = FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not open %s" % DATA_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("%s is not a JSON object" % DATA_PATH)
		return {}
	return parsed


## Registers WASD + arrow keys if the actions aren't already defined in
## Project Settings > Input Map. Rebinding there takes precedence.
func _ensure_input_actions() -> void:
	var bindings: Dictionary = {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
	}
	for action: String in bindings:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: int in bindings[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)

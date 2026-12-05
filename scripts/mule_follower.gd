extends Node2D
## The pack mule: once you own one (general store, tier 2), it follows you
## everywhere on a short lead. It's an animal, not a hired hand: all it does
## is carry. Its extra bucket capacity comes from its "paydirt_capacity_bonus"
## stat in data/tools.json, like the wheelbarrow's.
## It walks the path you walked (EventBus.player_moved), so it goes round
## trees and along the bank instead of cutting through them, keeps
## follow_distance behind you, trots to catch up when it falls behind, and
## simply appears behind you after a long jump (sleeping, loading, passing
## out). It's only a picture: it never blocks you.
## Numbers live in res://data/mule.json.

const DATA_PATH: String = "res://data/mule.json"
const SHEET_PATH: String = "res://assets/sprites/mule.png"
const SHEET_FRAMES: int = 4
const FRAME_STAND: int = 0
const WALK_FRAMES: Array[int] = [1, 0, 2, 0]
const FRAME_SWISH: int = 3
const SPRITE_SCALE: float = 2.0
## How far apart the remembered path points are.
const TRAIL_STEP: float = 4.0
const TRAIL_MAX_POINTS: int = 200

var _data: Dictionary = {}
var _owned: bool = false
var _placed: bool = false
## Where the miner has been, oldest first; the mule walks along it.
var _trail: PackedVector2Array = PackedVector2Array()
var _player_facing: Vector2 = Vector2.DOWN
var _sprite: Sprite2D
var _walk_time: float = 0.0
var _idle_time: float = 0.0


func _ready() -> void:
	_data = DataLoader.load_json(DATA_PATH)
	_sprite = Sprite2D.new()
	var sheet: Texture2D = load(SHEET_PATH)
	_sprite.texture = sheet
	_sprite.hframes = SHEET_FRAMES
	_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Hooves on this node's position, so it Y-sorts with the miner.
	_sprite.offset = Vector2(0, -sheet.get_height() / 2.0 + 1.0)
	add_child(_sprite)
	visible = false

	EventBus.tools_changed.connect(_on_tools_changed)
	EventBus.player_moved.connect(_on_player_moved)
	EventBus.tool_bought.connect(func(tool_id: String) -> void:
		if ToolCatalog.get_info(tool_id).get("kind", "") == _data["required_tool_kind"]:
			EventBus.message.emit("Your new mule follows you out of the store. It carries 8 more buckets."))
	_on_tools_changed(Inventory.get_tools())


## Shown while you own a mule that's with you (not hitched to the arrastra).
func _on_tools_changed(tools: Array[String]) -> void:
	_owned = false
	for tool_id: String in tools:
		var is_mule: bool = str(ToolCatalog.get_info(tool_id).get("kind", "")) == str(_data["required_tool_kind"])
		if is_mule and not Inventory.is_tool_away(tool_id):
			_owned = true
	visible = _owned and _placed
	if not _owned:
		_placed = false # turn up behind the miner when it's back


func _on_player_moved(world_position: Vector2, facing: Vector2) -> void:
	_player_facing = facing
	# First sighting, or the miner jumped far (slept, loaded, passed out):
	# the mule just turns up behind him.
	if not _placed or position.distance_to(world_position) > float(_data["teleport_distance"]):
		_appear_behind(world_position, facing)
		return
	if _trail.is_empty() or _trail[_trail.size() - 1].distance_to(world_position) >= TRAIL_STEP:
		_trail.append(world_position)
		if _trail.size() > TRAIL_MAX_POINTS:
			_trail.remove_at(0)


func _appear_behind(world_position: Vector2, facing: Vector2) -> void:
	var back: Vector2 = -facing.normalized() if facing != Vector2.ZERO else Vector2.UP
	position = world_position + back * float(_data["follow_distance"])
	_trail = PackedVector2Array([world_position])
	_placed = true
	visible = _owned
	_face(world_position.x - position.x)


func _process(delta: float) -> void:
	if not visible or _trail.is_empty():
		return
	var follow: float = float(_data["follow_distance"])
	var left: float = _path_left()
	var moving: bool = false
	if left > follow:
		var speed: float = float(_data["catch_up_speed" if left > follow * 2.5 else "walk_speed"])
		var step: float = minf(speed * delta, left - follow)
		while step > 0.0 and _trail.size() > 1:
			var next: Vector2 = _trail[0]
			var gap: float = position.distance_to(next)
			if gap <= step:
				position = next
				step -= gap
				_trail.remove_at(0)
			else:
				_face(next.x - position.x)
				position += (next - position) / gap * step
				step = 0.0
		if step > 0.0 and _trail.size() == 1:
			position = position.move_toward(_trail[0], step)
		moving = true
	_animate(delta, moving)


## How far the mule still has to walk along the trail to reach the miner.
func _path_left() -> float:
	var total: float = position.distance_to(_trail[0])
	for i: int in range(1, _trail.size()):
		total += _trail[i - 1].distance_to(_trail[i])
	return total


func _face(dx: float) -> void:
	if absf(dx) > 0.5:
		_sprite.flip_h = dx < 0.0


func _animate(delta: float, moving: bool) -> void:
	if moving:
		_walk_time += delta
		_idle_time = 0.0
		_sprite.frame = WALK_FRAMES[floori(_walk_time * float(_data["walk_frames_per_second"])) % WALK_FRAMES.size()]
		return
	_walk_time = 0.0
	_idle_time += delta
	# Now and then it swishes its tail while it waits.
	var every: float = float(_data["tail_swish_every_seconds"])
	var swishing: bool = fmod(_idle_time, every) > every - float(_data["tail_swish_seconds"])
	_sprite.frame = FRAME_SWISH if swishing else FRAME_STAND

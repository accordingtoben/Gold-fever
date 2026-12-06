extends Node2D
## The tent (bought at the general store). Press T to pitch it on the square
## in front of you, and T again next to it to pack it up; to move it, pack it
## and pitch it somewhere else. Press E next to it to open a small window:
## sleep until morning, rest for a couple of hours, pack up, or leave.
## Resting (a nap) works like sleeping but stays the same day: the clock
## moves on data "nap.hours" and you get back part of your stamina, never
## more than "nap.max_fraction" of it (a full night gives more).
## Sleeping: the miner walks in (Player handles that), the flap closes, Z's
## float up for a few seconds, the screen fades to black, a new day starts
## with part of your stamina back, and he climbs out in the morning. The
## clock stands still from opening the window until he's out again.
## The tent fills one map square and blocks walking. Where it's pitched is
## saved. Numbers live in res://data/camp.json.

const DATA_PATH: String = "res://data/camp.json"
const SHEET_PATH: String = "res://assets/sprites/tent.png"
const FRAME_OPEN: int = 0
const FRAME_CLOSED: int = 1
const OBJECT_ID: String = "tent"
const SPRITE_SCALE: float = 2.0
## The tent node sits on the bottom edge of its square, so it Y-sorts with
## the player like the trees do.
const BASE_OFFSET_Y: float = 15.0
## Where the door is, relative to the tent's base (world pixels).
const DOOR_OFFSET: Vector2 = Vector2(-5, -4)
## Blocking box at the foot of the tent.
const BODY_SIZE: Vector2 = Vector2(28, 18)
const PANEL_WIDTH: float = 340.0
const ZZ_FONT_SIZES: Array[int] = [14, 20]

var _data: Dictionary = {}
var _map: WorldMap
var _modal_open: bool = false

var _pitched: bool = false
var _cell: Vector2i
var _tent: Node2D
var _tent_sprite: Sprite2D

var _ui_layer: CanvasLayer
var _window: Control
var _fade: ColorRect
var _zz_timer: Timer
var _zz_count: int = 0
## Where the player stood before climbing in (fallback exit spot).
var _player_spot: Vector2
## The current trip into the tent is a short rest, not a night's sleep.
var _napping: bool = false
var _nap_gained: float = 0.0


func _ready() -> void:
	add_to_group("saveable")
	y_sort_enabled = true
	_data = DataLoader.load_json(DATA_PATH)

	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 15 # above the HUD and shops, below the Esc menu
	add_child(_ui_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.add_child(_fade)

	_zz_timer = Timer.new()
	_zz_timer.timeout.connect(_spawn_z)
	add_child(_zz_timer)

	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.tent_requested.connect(_on_tent_requested)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)
	EventBus.player_in_tent.connect(_on_player_in_tent)
	EventBus.player_left_tent.connect(_on_player_left_tent)


func _unhandled_input(event: InputEvent) -> void:
	if _window != null and event.is_action_pressed("ui_cancel"):
		_close_window(true)
		get_viewport().set_input_as_handled()


# --- Pitching and packing ---

func _on_tent_requested(world_position: Vector2, facing: Vector2) -> void:
	if _map == null or _modal_open:
		return
	if not ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"])):
		EventBus.tent_failed.emit("You don't have a tent. The general store sells them.")
		return
	var here: Vector2i = _map.world_to_cell(world_position)
	if _pitched:
		if _is_next_to_tent(here):
			_pack()
			EventBus.message.emit("You pack up your tent.")
		else:
			EventBus.tent_failed.emit("Your tent is pitched somewhere else. Walk back to it to pack it up (T).")
		return

	var step := Vector2i(signi(roundi(facing.x)), 0) if absf(facing.x) > absf(facing.y) \
		else Vector2i(0, signi(roundi(facing.y)))
	if step == Vector2i.ZERO:
		step = Vector2i.DOWN
	var target: Vector2i = here + step
	if not _map.is_diggable(target):
		EventBus.tent_failed.emit("You can't pitch a tent there. Face open ground.")
		return
	_pitch(target)
	EventBus.message.emit("You pitch your tent. Press E next to it to sleep, T to pack it up.")


func _pitch(cell: Vector2i) -> void:
	_cell = cell
	_pitched = true
	_map.set_object(cell, OBJECT_ID)

	_tent = Node2D.new()
	_tent.position = _map.cell_to_world(cell) + Vector2(0, BASE_OFFSET_Y)
	add_child(_tent)

	var sheet: Texture2D = load(SHEET_PATH)
	_tent_sprite = Sprite2D.new()
	_tent_sprite.texture = sheet
	_tent_sprite.hframes = 2
	_tent_sprite.frame = FRAME_OPEN
	_tent_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_tent_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Bottom of the picture on the tent's base.
	_tent_sprite.offset = Vector2(0, -sheet.get_height() / 2.0 + 1.0)
	_tent.add_child(_tent_sprite)

	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = BODY_SIZE
	shape.shape = box
	shape.position = Vector2(0, -BODY_SIZE.y / 2.0)
	body.add_child(shape)
	_tent.add_child(body)
	EventBus.tent_pitched.emit(cell)


func _pack() -> void:
	_pitched = false
	_map.set_object(_cell, "")
	if _tent != null:
		_tent.queue_free()
		_tent = null
		_tent_sprite = null
	EventBus.tent_packed.emit()


func _is_next_to_tent(cell: Vector2i) -> bool:
	return _pitched and absi(cell.x - _cell.x) <= 1 and absi(cell.y - _cell.y) <= 1


# --- The tent window ---

func _on_interact_requested(world_position: Vector2) -> void:
	if _map == null or _modal_open or _window != null:
		return
	var cell: Vector2i = _map.world_to_cell(world_position)
	if not _is_next_to_tent(cell) or _map.get_building_near(cell) != "":
		return
	_player_spot = world_position
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	_build_window()


func _build_window() -> void:
	_window = CenterContainer.new()
	_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.add_child(_window)
	_ui_layer.move_child(_window, 0) # under the fade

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

	var title := Label.new()
	title.text = "YOUR TENT"
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(PANEL_WIDTH - 28.0, 0)
	info.text = "A night on the ground gets back %d%% of your stamina." \
		% roundi(float(_data["stamina_fraction"]) * 100.0)
	box.add_child(info)

	var sleep := Button.new()
	sleep.text = "Sleep until morning"
	sleep.pressed.connect(_start_sleep)
	box.add_child(sleep)
	var pack := Button.new()
	pack.text = "Pack up the tent"
	pack.pressed.connect(func() -> void:
		_close_window(true)
		_pack()
		EventBus.message.emit("You pack up your tent."))
	box.add_child(pack)
	box.add_child(HSeparator.new())
	var leave := Button.new()
	leave.text = "Leave (Esc)"
	leave.pressed.connect(_close_window.bind(true))
	box.add_child(leave)
	sleep.grab_focus.call_deferred()

	# A nap: a couple of hours, part of your stamina, same day.
	var nap: Dictionary = _data["nap"]
	var hours: float = float(nap["hours"])
	var gain: float = GameState.nap_gain(hours, float(nap["stamina_per_hour"]), float(nap["max_fraction"]))
	var rest := Button.new()
	rest.text = "Rest for %d hours (+%d stamina)" % [roundi(hours), roundi(gain)]
	rest.pressed.connect(_start_nap)
	box.add_child(rest)
	box.move_child(rest, sleep.get_index() + 1)
	var why: String = ""
	if not GameState.has_time_for_nap(hours):
		why = "It's too late for a nap. Sleep until morning."
	elif roundi(gain) <= 0:
		why = "You're not tired enough for a nap. A rest only gets you back to %d%%." \
			% roundi(float(nap["max_fraction"]) * 100.0)
	if why != "":
		rest.disabled = true
		rest.tooltip_text = why
		info.text += "\n" + why
	else:
		info.text += "\nA rest of %d hours gets back some stamina, but no more than %d%%." \
			% [roundi(hours), roundi(float(nap["max_fraction"]) * 100.0)]


## Removes the window; with `release`, gives control back to the player.
func _close_window(release: bool) -> void:
	if _window != null:
		_window.queue_free()
		_window = null
	if release:
		EventBus.clock_paused.emit(false)
		EventBus.modal_closed.emit()


# --- Sleeping ---

func _start_sleep() -> void:
	_napping = false
	_close_window(false) # stay modal: the player is busy until morning
	EventBus.camp_sleep_started.emit(_door())


## A short rest: in and out of the tent the same way, but the same day.
func _start_nap() -> void:
	_napping = true
	_close_window(false)
	EventBus.camp_sleep_started.emit(_door())


func _on_player_in_tent() -> void:
	if _tent_sprite == null:
		return
	var nap: Dictionary = _data["nap"]
	_tent_sprite.frame = FRAME_CLOSED
	_zz_count = 0
	_spawn_z()
	_zz_timer.start(float(_data["zz_interval_seconds"]))
	await get_tree().create_timer(float(nap["seconds"] if _napping else _data["sleep_seconds"])).timeout

	var fade_seconds: float = float(_data["fade_seconds"])
	var out := create_tween()
	# A nap only dims the screen; a night goes black.
	out.tween_property(_fade, "color:a", float(nap["fade_alpha"]) if _napping else 1.0, fade_seconds)
	await out.finished
	_zz_timer.stop()

	if _napping:
		_nap_gained = GameState.nap(float(nap["hours"]), float(nap["stamina_per_hour"]), float(nap["max_fraction"]))
	else:
		GameState.rest_until_morning(float(_data["stamina_fraction"]))
		EventBus.rested.emit()
	await get_tree().create_timer(0.6).timeout

	_tent_sprite.frame = FRAME_OPEN
	var back := create_tween()
	back.tween_property(_fade, "color:a", 0.0, fade_seconds)
	EventBus.camp_sleep_finished.emit(_door(), _exit_spot())


func _on_player_left_tent() -> void:
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()
	EventBus.save_requested.emit()
	if _napping:
		_napping = false
		EventBus.message.emit("You rest in your tent for %d hours and get back %d stamina. (Saved.)" \
			% [roundi(float(_data["nap"]["hours"])), roundi(_nap_gained)])
		return
	EventBus.message.emit("You wake in your tent. Day %d, gold at $%.2f/g. (Saved.)" \
		% [GameState.day, GameState.gold_price])


func _door() -> Vector2:
	return _tent.position + DOOR_OFFSET


## In front of the door if there's room, otherwise where he stood before.
func _exit_spot() -> Vector2:
	var below: Vector2i = _cell + Vector2i.DOWN
	if _map.is_walkable(below):
		return _map.cell_to_world(below) + Vector2(DOOR_OFFSET.x, 0)
	return _player_spot


## One "z" drifting up from the tent and fading away; they alternate small
## and big.
func _spawn_z() -> void:
	if _tent == null:
		return
	var z := Label.new()
	z.text = "z" if _zz_count % 2 == 0 else "Z"
	z.add_theme_font_size_override("font_size", ZZ_FONT_SIZES[_zz_count % 2])
	z.add_theme_color_override("font_color", Color.WHITE)
	z.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.2))
	z.add_theme_constant_override("outline_size", 4)
	z.z_index = 10 # over trees
	z.position = _tent.position + Vector2(-2 + 6 * (_zz_count % 2), -44)
	add_child(z)
	_zz_count += 1
	var drift := create_tween().set_parallel()
	drift.tween_property(z, "position", z.position + Vector2(10, -26), 1.6)
	drift.tween_property(z, "modulate:a", 0.0, 1.6).set_ease(Tween.EASE_IN)
	drift.chain().tween_callback(z.queue_free)


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "camp"


func save_state() -> Dictionary:
	return { "pitched": _pitched, "cell": _cell }


func load_state(data: Dictionary) -> void:
	if _pitched:
		_pack()
	if bool(data.get("pitched", false)) and _map != null:
		_pitch(data["cell"] as Vector2i)

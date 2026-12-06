extends CanvasLayer
## The store keeper's introduction. On a brand-new game (SaveGame
## take_fresh_start), once the morning card has faded, Cornelius P. Markup
## of the general store leans out with a few pages of advice: who he is,
## why you're here, the core loop, staying alive, and what the town needs
## to grow (filled in from TownTier, so it stays true to data/tiers.json).
## The store's "Chat with the store keeper" button plays it again
## (EventBus.intro_requested).
##
## His portrait talks while the text types out: the mouth flaps between
## three frames, closes on commas and full stops, and he blinks now and
## then (assets/sprites/storekeeper.png from generate_storekeeper.py; frame
## = mouth + 3 * blink). Each few letters sends EventBus.intro_talk for a
## soft murmur. Space, Enter or a click finishes the page or turns it; Esc
## skips the rest. The clock stops while he's talking.
## Words, name, timings and sizes live in res://data/intro.json.

const DATA_PATH: String = "res://data/intro.json"
const MORNING_PATH: String = "res://data/morning.json"
const FRAME_PX: int = 56
const WOOD: Color = Color("#2a1c14")
const WOOD_BORDER: Color = Color("#8a6a3a")
const TEXT: Color = Color("#f6e6c2")
const GOLD_TEXT: Color = Color("#f2c75c")
const SOFT: Color = Color("#c8b48c")

var _data: Dictionary = {}
var _pages: Array[String] = []
var _page: int = 0
var _root: Control
var _portrait: TextureRect
var _atlas: AtlasTexture
var _text: Label
var _counter: Label
var _hint: Label
var _rng := RandomNumberGenerator.new()

## Typing: characters shown so far, time banked toward the next one, and
## a pause after punctuation.
var _shown: int = 0
var _char_time: float = 0.0
var _pause: float = 0.0
var _letters_since_talk: int = 0
var _mouth: int = 0
var _mouth_time: float = 0.0
var _blink_in: float = 3.0
var _blink_left: float = 0.0


func _ready() -> void:
	layer = 8 # above the HUD, tutorial and character screen; below the morning card
	_rng.randomize()
	_data = DataLoader.load_json(DATA_PATH)
	EventBus.world_ready.connect(func() -> void: _check_fresh_start.call_deferred())
	EventBus.intro_requested.connect(_open)
	set_process(false)


## After New Game: wait for the morning card to fade, then say hello.
func _check_fresh_start() -> void:
	if not SaveGame.take_fresh_start():
		return
	var morning: Dictionary = DataLoader.load_json(MORNING_PATH)
	var wait: float = float(morning["text_fade_in_seconds"]) + float(morning["hold_seconds"]) \
		+ float(morning["fade_out_seconds"]) * 0.6
	await get_tree().create_timer(wait).timeout
	_open()


func _open() -> void:
	if _root != null:
		return
	_pages = _fill_pages()
	_page = 0
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	EventBus.intro_started.emit()
	_build()
	_start_page()
	set_process(true)


func _close() -> void:
	set_process(false)
	if _root != null:
		_root.queue_free()
		_root = null
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()


# --- The words ---

## The pages with {placeholders} filled in from the game's data. A page
## about the next tier is left out once the town is fully grown.
func _fill_pages() -> Array[String]:
	var progress: Dictionary = TownTier.get_progress()
	var values: Dictionary = {
		"tier": TownTier.get_tier_name(),
		"money": str(GameState.money),
		"last_tier": str(TownTier.get_tier_data(TownTier.get_max_tier()).get("name", "")),
	}
	if not progress.is_empty():
		values["next_tier"] = str(progress["next_name"])
		values["gold_need"] = str(progress["gold"]["need"])
		values["fund_need"] = str(progress["fund"]["need"])
		var project: Variant = progress["fund_project"]
		values["fund_project"] = str(project["name"]) if project is Dictionary else "town"
		values["milestone"] = _milestone_text(progress["milestone"]["id"])
	var out: Array[String] = []
	for page: Variant in _data["pages"]:
		var text: String = str(page)
		if progress.is_empty() and text.contains("{next_tier}"):
			continue
		for key: String in values:
			text = text.replace("{%s}" % key, str(values[key]))
		out.append(text)
	return out


## "Pan out a good showing of gold" -> "pan out a good showing of gold".
func _milestone_text(milestone_id: Variant) -> String:
	if milestone_id == null:
		return "keep at it"
	var text: String = str(TownTier.get_milestone(str(milestone_id)).get("description", milestone_id))
	return text.left(1).to_lower() + text.substr(1)


# --- Looks ---

## A wooden dialogue box along the bottom of the screen: his portrait on the
## left, his name, the words, and a page count with the keys to press.
func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_click)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.4)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = WOOD
	style.border_color = WOOD_BORDER
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size.x = float(_data["panel_width"])
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -20
	_root.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)

	# Portrait in a brass frame.
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color("#1a120c")
	frame_style.border_color = GOLD_TEXT
	frame_style.set_border_width_all(3)
	frame_style.set_content_margin_all(0)
	frame.add_theme_stylebox_override("panel", frame_style)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(frame)
	_atlas = AtlasTexture.new()
	_atlas.atlas = load(str(_data["portrait"]))
	_portrait = TextureRect.new()
	_portrait.texture = _atlas
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.custom_minimum_size = Vector2.ONE * FRAME_PX * float(_data["portrait_scale"])
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_portrait)
	_set_frame()

	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(name_row)
	_label(name_row, str(_data["name"]), 22, GOLD_TEXT)
	var title: Label = _label(name_row, "  " + str(_data["title"]), 14, SOFT)
	title.size_flags_vertical = Control.SIZE_SHRINK_END
	_text = _label(words, "", 17, TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.custom_minimum_size = Vector2(0, 170) # room for the longest page, so the box doesn't jump
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(footer)
	_counter = _label(footer, "", 13, SOFT)
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint = _label(footer, "", 13, SOFT)


func _label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _set_frame() -> void:
	var frame: int = _mouth + (3 if _blink_left > 0.0 else 0)
	_atlas.region = Rect2(frame * FRAME_PX, 0, FRAME_PX, FRAME_PX)


# --- Talking ---

func _start_page() -> void:
	_text.text = _pages[_page]
	_text.visible_characters = 0
	_shown = 0
	_char_time = 0.0
	_pause = 0.0
	_letters_since_talk = int(_data["talk_every_chars"]) # first letter makes a sound
	_counter.text = "%d / %d" % [_page + 1, _pages.size()]
	_hint.text = "SPACE: skip ahead     ESC: skip intro"


func _typing() -> bool:
	return _shown < _text.text.length()


func _process(delta: float) -> void:
	if _root == null:
		return
	_type(delta)
	_animate_face(delta)


## Reveals the page a letter at a time, pausing after punctuation.
func _type(delta: float) -> void:
	if not _typing():
		return
	if _pause > 0.0:
		_pause -= delta
		return
	_char_time += delta
	var step: float = 1.0 / float(_data["chars_per_second"])
	while _char_time >= step and _typing() and _pause <= 0.0:
		_char_time -= step
		var ch: String = _text.text[_shown]
		_shown += 1
		_text.visible_characters = _shown
		var next: String = _text.text[_shown] if _shown < _text.text.length() else " "
		if ch in [".", "!", "?"] and next in [" ", "\n"]:
			_pause = float(_data["stop_pause"])
		elif ch in [",", ":", ";"]:
			_pause = float(_data["comma_pause"])
		if ch.to_lower() != ch.to_upper(): # a letter
			_letters_since_talk += 1
			if _letters_since_talk >= int(_data["talk_every_chars"]):
				_letters_since_talk = 0
				EventBus.intro_talk.emit()
	if not _typing():
		_hint.text = ("SPACE: next     ESC: skip intro" if _page < _pages.size() - 1
			else "SPACE: off you go!")


## The mouth flaps while words are coming out and shuts in pauses; he
## blinks every few seconds.
func _animate_face(delta: float) -> void:
	var talking: bool = _typing() and _pause <= 0.0
	_mouth_time -= delta
	if not talking:
		_mouth = 0
	elif _mouth_time <= 0.0:
		_mouth_time = float(_data["mouth_seconds"])
		var choices: Array = [1, 2, 1, 2, 0] if _mouth != 0 else [1, 2]
		_mouth = int(choices[_rng.randi() % choices.size()])
	if _blink_left > 0.0:
		_blink_left -= delta
	else:
		_blink_in -= delta
		if _blink_in <= 0.0:
			_blink_left = float(_data["blink_seconds"])
			var gap: Array = _data["blink_every"]
			_blink_in = _rng.randf_range(float(gap[0]), float(gap[1]))
	_set_frame()


## Finish the page if it's still typing, otherwise turn to the next one
## (or close after the last).
func _advance() -> void:
	if _typing():
		_shown = _text.text.length()
		_text.visible_characters = -1
		_pause = 0.0
		_hint.text = ("SPACE: next     ESC: skip intro" if _page < _pages.size() - 1
			else "SPACE: off you go!")
		return
	_page += 1
	if _page >= _pages.size():
		_close()
	else:
		_start_page()


func _unhandled_input(event: InputEvent) -> void:
	if _root == null:
		return
	if event.is_action_pressed("ui_cancel"):
		_close()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("pan_tilt"):
		_advance()
	else:
		return
	get_viewport().set_input_as_handled()


func _on_click(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_advance()

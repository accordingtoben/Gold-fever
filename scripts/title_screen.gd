extends Control
## The title screen (scenes/title.tscn, the game's main scene): sunset over
## the river with the GOLD FEVER logo, and a menu:
##   Load Game    carry on from your save (shows its day, money and gold;
##                greyed out with no save)
##   New Game     a fresh map (asks you to click twice if it would replace
##                a save)
##   How to Play  the core loop in a few lines
##   Settings     volume, fullscreen, key help, tutorial tips
##   Exit         close the game
## Everything is built in code; the art comes from
## assets/sprites/generate_title.py. Text, sizes and colours live in
## res://data/title.json.

const DATA_PATH: String = "res://data/title.json"
## Where the river runs in the background art (must match
## generate_title.py's HORIZON, SUN_X and river_edges()).
const ART_HORIZON: float = 120.0
const ART_SUN_X: float = 236.0

var _data: Dictionary = {}
var _art_scale: float = 1.0
var _art_offset: Vector2 = Vector2.ZERO

var _background: TextureRect
var _logo: TextureRect
var _subtitle: Label
var _menu: PanelContainer
var _menu_box: VBoxContainer
var _status: Label
var _overlay: CenterContainer
## Darkens the title behind How to Play and Settings.
var _dim: ColorRect
var _fade: ColorRect
var _glint_layer: Control
var _bob: Tween
var _buttons: Dictionary = {} # id -> Button
var _labels: Dictionary = {} # id -> normal button text
## The button waiting for a second click to confirm ("" if none).
var _armed: String = ""
var _leaving: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_data = DataLoader.load_json(DATA_PATH)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	# No game is running: hold the clock until a world loads.
	EventBus.clock_paused.emit(true)
	get_tree().paused = false

	_build_art()
	_build_menu()
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	add_child(_dim)
	_overlay = CenterContainer.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, float(_data["fade_in_seconds"]))

	_start_ambience()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_start_glints()


# --- Art ---

func _build_art() -> void:
	_background = TextureRect.new()
	_background.texture = load(str(_data["background"]))
	_background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	_glint_layer = Control.new()
	_glint_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glint_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_glint_layer)

	_logo = TextureRect.new()
	_logo.texture = load(str(_data["logo"]))
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)

	_subtitle = Label.new()
	_subtitle.text = str(_data["subtitle"])
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 18)
	_subtitle.add_theme_color_override("font_color", _color("text"))
	_subtitle.add_theme_color_override("font_outline_color", Color(0.12, 0.06, 0.1))
	_subtitle.add_theme_constant_override("outline_size", 6)
	add_child(_subtitle)


## Fits the art to the window (covering it, cropping the edges if the window
## is a different shape), then places the logo and the menu.
func _layout() -> void:
	var screen: Vector2 = get_viewport_rect().size
	var art := Vector2(float(_data["art_width"]), float(_data["art_height"]))
	_art_scale = maxf(screen.x / art.x, screen.y / art.y)
	_art_offset = (screen - art * _art_scale) / 2.0
	_background.position = _art_offset
	_background.size = art * _art_scale

	var logo_scale: float = _art_scale * float(_data["logo_art_scale"])
	_logo.size = _logo.texture.get_size() * logo_scale
	var logo_y: float = _art_offset.y + float(_data["logo_top"]) * _art_scale
	_logo.position = Vector2((screen.x - _logo.size.x) / 2.0, logo_y)
	_logo.pivot_offset = _logo.size / 2.0
	_bob_logo(logo_y)

	_subtitle.position = Vector2(0, logo_y + _logo.size.y + 6)
	_subtitle.size = Vector2(screen.x, 30)

	_menu.custom_minimum_size.x = float(_data["menu_width"])
	_menu.reset_size()
	_menu.position = Vector2(screen.x - _menu.size.x - float(_data["menu_right_margin"]),
		screen.y * float(_data["menu_top_fraction"]))


## The logo floats gently up and down.
func _bob_logo(rest_y: float) -> void:
	if _bob != null:
		_bob.kill()
	var lift: float = float(_data["logo_bob_pixels"])
	var half: float = float(_data["logo_bob_seconds"]) / 2.0
	_bob = create_tween().set_loops()
	_bob.tween_property(_logo, "position:y", rest_y - lift, half).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob.tween_property(_logo, "position:y", rest_y, half).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Little sparkles twinkling on the river where the sunset hits it.
func _start_glints() -> void:
	for i: int in int(_data["glints"]):
		_glint(_rng.randf() * float(_data["glint_seconds"]) * 2.0)


func _glint(delay: float) -> void:
	var art_h: float = float(_data["art_height"])
	var y: float = _rng.randf_range(ART_HORIZON + 6.0, art_h - 6.0)
	var t: float = (y - ART_HORIZON) / (art_h - ART_HORIZON)
	var center: float = ART_SUN_X - 6.0 + 70.0 * sin(t * 2.6) * t - 40.0 * t * t
	var spread: float = 4.0 + 22.0 * t
	var x: float = center + _rng.randf_range(-spread, spread)
	var dot := ColorRect.new()
	dot.color = Color(1.0, 0.96, 0.75, 0.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var length: float = 1.0 + floorf(_rng.randf() * (1.0 + 3.0 * t))
	dot.size = Vector2(length, 1.0) * _art_scale
	dot.position = _art_offset + Vector2(floorf(x), floorf(y)) * _art_scale
	_glint_layer.add_child(dot)
	var half: float = float(_data["glint_seconds"]) / 2.0
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_property(dot, "color:a", 1.0, half)
	tween.tween_property(dot, "color:a", 0.0, half)
	tween.tween_callback(func() -> void:
		dot.queue_free()
		_glint(_rng.randf() * 0.4))


# --- Menu ---

func _build_menu() -> void:
	_menu = PanelContainer.new()
	add_child(_menu)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	_menu.add_child(margin)
	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 8)
	margin.add_child(_menu_box)

	var summary: Dictionary = SaveGame.save_summary()
	for entry: Array in [
		["load", "Load Game"],
		["new", "New Game"],
		["how", "How to Play"],
		["settings", "Settings"],
		["exit", "Exit"],
	]:
		var id: String = entry[0]
		var button := Button.new()
		button.text = entry[1]
		button.pressed.connect(_on_pressed.bind(id))
		_menu_box.add_child(button)
		_buttons[id] = button
		_labels[id] = entry[1]
		if id == "load":
			button.disabled = summary.is_empty()
			var info := Label.new()
			info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			info.add_theme_font_size_override("font_size", 14)
			info.add_theme_color_override("font_color", _color("gold" if not summary.is_empty() else "disabled_text"))
			info.text = "No saved game yet" if summary.is_empty() \
				else "Day %d   $%d   %.2f g of gold" % [summary["day"], summary["money"], summary["gold"]]
			_menu_box.add_child(info)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 14)
	_status.custom_minimum_size = Vector2(float(_data["menu_width"]) - 32.0, 0)
	_status.visible = false
	_menu_box.add_child(_status)

	var first: Button = _buttons["new" if summary.is_empty() else "load"]
	first.grab_focus.call_deferred()


func _on_pressed(id: String) -> void:
	if _leaving:
		return
	match id:
		"load":
			_disarm()
			_leave(SaveGame.load_game)
		"new":
			if not SaveGame.has_save() or _confirm(id, "Click to confirm",
					"This starts a new game on a fresh map. Your saved game will be replaced the next time the game saves."):
				_leave(SaveGame.new_game)
		"how":
			_disarm()
			_open_how_to_play()
		"settings":
			_disarm()
			var panel := SettingsPanel.new()
			panel.closed.connect(_close_overlay)
			_open_overlay(panel)
		"exit":
			get_tree().quit()


## Fades to black, then runs `action` (it changes the scene).
func _leave(action: Callable) -> void:
	_leaving = true
	var out := create_tween()
	out.tween_property(_fade, "color:a", 1.0, float(_data["fade_out_seconds"]))
	out.tween_callback(action)


## First click arms the button (shows `prompt` and `warning`), second click
## confirms.
func _confirm(id: String, prompt: String, warning: String) -> bool:
	if _armed == id:
		_disarm()
		return true
	_disarm()
	_armed = id
	(_buttons[id] as Button).text = prompt
	_status.text = warning
	_status.visible = true
	return false


func _disarm() -> void:
	if _armed != "":
		(_buttons[_armed] as Button).text = _labels[_armed]
	_armed = ""
	_status.visible = false


# --- Windows over the title (How to Play, Settings) ---

func _open_overlay(panel: Control) -> void:
	_menu.visible = false
	_dim.visible = true
	_overlay.visible = true
	_overlay.add_child(panel)


func _close_overlay() -> void:
	for child: Node in _overlay.get_children():
		child.queue_free()
	_overlay.visible = false
	_dim.visible = false
	_menu.visible = true
	(_buttons["settings"] as Button).grab_focus()


func _open_how_to_play() -> void:
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var title := Label.new()
	title.text = "How to Play"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", _color("gold"))
	box.add_child(title)
	for paragraph: Variant in _data["how_to_play"]:
		var text := Label.new()
		text.text = str(paragraph)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = 560
		text.add_theme_font_size_override("font_size", 15)
		box.add_child(text)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func() -> void:
		_close_overlay()
		(_buttons["how"] as Button).grab_focus())
	box.add_child(back)
	back.grab_focus.call_deferred()
	_open_overlay(panel)


func _unhandled_input(event: InputEvent) -> void:
	# Esc closes How to Play (the Settings panel handles its own Esc).
	if event.is_action_pressed("ui_cancel") and _overlay.visible:
		get_viewport().set_input_as_handled()
		_close_overlay()


# --- Sound and looks ---

func _start_ambience() -> void:
	var info: Dictionary = _data["ambience"]
	var path: String = str(info["file"])
	if not ResourceLoader.exists(path):
		return
	var stream: AudioStream = load(path)
	var wav := stream as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = float(info["volume_db"])
	add_child(player)
	player.play()


func _color(key: String) -> Color:
	return Color(str(_data["colors"][key]))


## Dark wood-and-brass buttons and panels for the title and its windows.
func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_color("font_color", "Label", _color("text"))
	t.set_color("font_color", "Button", _color("text"))
	t.set_color("font_hover_color", "Button", _color("gold"))
	t.set_color("font_focus_color", "Button", _color("gold"))
	t.set_color("font_pressed_color", "Button", _color("gold"))
	t.set_color("font_disabled_color", "Button", _color("disabled_text"))
	t.set_color("font_color", "CheckButton", _color("text"))
	t.set_color("font_hover_color", "CheckButton", _color("gold"))
	t.set_color("font_focus_color", "CheckButton", _color("gold"))
	t.set_color("font_pressed_color", "CheckButton", _color("text"))
	t.set_color("font_hover_pressed_color", "CheckButton", _color("gold"))
	t.set_font_size("font_size", "Button", 20)

	t.set_stylebox("panel", "PanelContainer", _box(_color("panel"), _color("panel_border"), 2))
	var normal: StyleBoxFlat = _box(_color("button"), _color("button_border"), 2)
	var hover: StyleBoxFlat = _box(_color("button_hover"), _color("gold"), 2)
	var disabled: StyleBoxFlat = _box(Color(_color("button"), 0.5), Color(_color("button_border"), 0.4), 2)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", hover)
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), _color("gold"), 2))
	t.set_stylebox("disabled", "Button", disabled)
	return t


func _box(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(3)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box

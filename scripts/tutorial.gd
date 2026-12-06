extends CanvasLayer
## First-time tutorial: a tip panel at the bottom of the screen that walks
## through the core loop one step at a time. Each step lists EventBus signal
## names in "complete_on"; when one of them fires, the next tip shows.
## After the last step a closing line shows briefly, then the panel hides.
## Press H to skip. Progress is saved (see SaveGame); a new game restarts it.
## Text and steps live in res://data/tutorial.json.

const DATA_PATH: String = "res://data/tutorial.json"
const PANEL_WIDTH: float = 600.0
const BOTTOM_MARGIN: float = 16.0

var _steps: Array[Dictionary] = []
var _finish_text: String = ""
var _finish_seconds: float = 0.0
## Index of the current step; == _steps.size() once finished or skipped.
var _step: int = 0

var _panel: PanelContainer
var _label: Label
var _hide_timer: Timer


func _ready() -> void:
	layer = 4 # above the HUD, below shop windows and the pan
	add_to_group("saveable")
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	for step: Variant in data["steps"]:
		var signals: Array[String] = []
		for name: Variant in step["complete_on"]:
			signals.append(str(name))
		_steps.append({ "text": str(step["text"]), "complete_on": signals })
	_finish_text = str(data["finish_text"])
	_finish_seconds = float(data["finish_seconds"])

	_build_ui()
	# Hidden (but still keeping track) when "Show tutorial tips" is off.
	visible = Settings.show_tips()
	EventBus.settings_changed.connect(func() -> void: visible = Settings.show_tips())
	_connect_step_signals()
	_show_current()


func _unhandled_input(event: InputEvent) -> void:
	if _step < _steps.size() and event.is_action_pressed("skip_tutorial"):
		_step = _steps.size()
		_panel.visible = false
		EventBus.message.emit("Tutorial skipped.")


## Listens to every signal any step needs. Signals carry different numbers
## of arguments, so each connection drops them and passes the signal name.
func _connect_step_signals() -> void:
	var arg_counts: Dictionary = {}
	for sig: Dictionary in EventBus.get_signal_list():
		arg_counts[sig["name"]] = (sig["args"] as Array).size()
	var connected: Dictionary = {}
	for step: Dictionary in _steps:
		for name: String in step["complete_on"]:
			if connected.has(name):
				continue
			if not arg_counts.has(name):
				push_warning("tutorial.json: EventBus has no signal '%s'" % name)
				continue
			var handler: Callable = _on_event.bind(name)
			if arg_counts[name] > 0:
				handler = handler.unbind(arg_counts[name])
			EventBus.connect(name, handler)
			connected[name] = true


func _on_event(signal_name: String) -> void:
	if _step >= _steps.size():
		return
	if signal_name in _steps[_step]["complete_on"]:
		_step += 1
		_show_current()


func _show_current() -> void:
	if _step < _steps.size():
		_label.text = "Tip %d of %d\n%s\n\n[H] skip tutorial" % [
			_step + 1, _steps.size(), _steps[_step]["text"]
		]
		_panel.visible = true
		_hide_timer.stop()
	elif _panel.visible:
		# Just finished: show the closing line for a moment.
		_label.text = _finish_text
		_hide_timer.start(_finish_seconds)


# --- Save / load (see SaveGame) ---

func save_key() -> String:
	return "tutorial"


func save_state() -> Dictionary:
	return { "step": _step }


func load_state(data: Dictionary) -> void:
	_step = clampi(int(data.get("step", 0)), 0, _steps.size())
	_panel.visible = _step < _steps.size()
	_show_current()


# --- UI ---

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Anchored to the bottom centre; grows upward as the text wraps.
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -PANEL_WIDTH / 2.0
	_panel.offset_right = PANEL_WIDTH / 2.0
	_panel.offset_top = -BOTTOM_MARGIN
	_panel.offset_bottom = -BOTTOM_MARGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_panel.add_child(margin)

	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(PANEL_WIDTH - 24.0, 0)
	_label.add_theme_font_size_override("font_size", 15)
	margin.add_child(_label)

	_hide_timer = Timer.new()
	_hide_timer.one_shot = true
	_hide_timer.timeout.connect(func() -> void: _panel.visible = false)
	add_child(_hide_timer)

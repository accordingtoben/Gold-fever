extends CanvasLayer
## The Esc menu. Press Esc to open it: the whole game pauses (clock,
## player, panning, sounds) until you resume. Built entirely in code.
##   Resume        close the menu (Esc does the same)
##   Save Game     save now
##   Load Game     go back to the last save (asks you to click twice)
##   New Game      start over on a fresh map (asks you to click twice)
##   Sound         mute / unmute (same as M)
##   Settings      volume, fullscreen, key help, tips (SettingsPanel)
##   Main Menu     save, then back to the title screen
##   Save & Quit   save, then close the game
## While a shop window is open, Esc closes the shop instead.

const PANEL_WIDTH: float = 320.0

## A shop window is open (it pauses the clock and owns Esc).
var _shop_open: bool = false
## The button waiting for a second click to confirm ("" if none).
var _armed: String = ""

var _subtitle: Label
var _panel: PanelContainer
var _center: CenterContainer
var _settings: SettingsPanel
var _status: Label
var _buttons: Dictionary = {} # id -> Button
var _labels: Dictionary = {} # id -> normal button text


func _ready() -> void:
	layer = 20 # above everything else
	process_mode = Node.PROCESS_MODE_ALWAYS # keeps working while paused
	visible = false
	EventBus.clock_paused.connect(func(paused: bool) -> void: _shop_open = paused)
	EventBus.message.connect(func(text: String) -> void:
		if visible:
			_status.text = text)
	_build_ui()


func _exit_tree() -> void:
	# Loading / New Game reload the scene; never leave the game paused.
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause_menu"):
		return
	if _settings != null:
		return # the settings window closes itself
	if visible:
		_close()
	elif not _shop_open:
		_open()
	else:
		return # let the shop close itself
	get_viewport().set_input_as_handled()


func _open() -> void:
	get_tree().paused = true
	visible = true
	_disarm()
	_status.text = ""
	var minutes: int = floori(GameState.time_of_day * 60.0)
	_subtitle.text = "Day %d, %02d:%02d" % [GameState.day, floori(minutes / 60.0), minutes % 60]
	_refresh_sound_label()
	(_buttons["resume"] as Button).grab_focus()


func _close() -> void:
	_close_settings()
	visible = false
	get_tree().paused = false


func _on_pressed(id: String) -> void:
	match id:
		"resume":
			_close()
		"save":
			_disarm()
			SaveGame.save_game() # its "Game saved." message shows below
		"load":
			if not SaveGame.has_save():
				_disarm()
				_status.text = "There's no saved game yet."
			elif _confirm(id, "Click again to load"):
				_close()
				SaveGame.load_game()
		"new":
			if _confirm(id, "Click again to start over"):
				_close()
				SaveGame.new_game()
		"sound":
			_disarm()
			EventBus.mute_toggle_requested.emit()
			_refresh_sound_label()
		"settings":
			_disarm()
			_open_settings()
		"title":
			_close()
			SaveGame.go_to_title()
		"quit":
			SaveGame.save_game()
			get_tree().quit()


func _open_settings() -> void:
	_panel.visible = false
	_settings = SettingsPanel.new()
	_settings.closed.connect(func() -> void:
		_close_settings()
		(_buttons["settings"] as Button).grab_focus())
	_center.add_child(_settings)


func _close_settings() -> void:
	if _settings != null:
		_settings.queue_free()
		_settings = null
	_panel.visible = true


## First click arms the button (shows `prompt`), second click confirms.
func _confirm(id: String, prompt: String) -> bool:
	if _armed == id:
		_disarm()
		return true
	_disarm()
	_armed = id
	(_buttons[id] as Button).text = prompt
	_status.text = "Anything since your last save will be lost."
	return false


func _disarm() -> void:
	if _armed != "":
		(_buttons[_armed] as Button).text = _labels[_armed]
	_armed = ""


func _refresh_sound_label() -> void:
	_labels["sound"] = "Sound: Off" if AudioServer.is_bus_mute(0) else "Sound: On"
	(_buttons["sound"] as Button).text = _labels["sound"]


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_center)

	_panel = PanelContainer.new()
	var panel: PanelContainer = _panel
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_center.add_child(panel)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)

	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_subtitle)

	for entry: Array in [
		["resume", "Resume"],
		["save", "Save Game"],
		["load", "Load Game"],
		["new", "New Game"],
		["sound", "Sound: On"],
		["settings", "Settings"],
		["title", "Save & Main Menu"],
		["quit", "Save & Quit"],
	]:
		var id: String = entry[0]
		var button := Button.new()
		button.text = entry[1]
		button.pressed.connect(_on_pressed.bind(id))
		box.add_child(button)
		_buttons[id] = button
		_labels[id] = entry[1]

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(PANEL_WIDTH - 32, 0)
	box.add_child(_status)

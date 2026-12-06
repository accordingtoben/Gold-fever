class_name SettingsPanel
extends PanelContainer
## The Settings window, built in code. Used by the title screen and the Esc
## menu: add one as a child, listen for `closed` and free it. Every change
## goes straight to the Settings autoload (which saves it).

## Back (or Esc) was pressed.
signal closed

const PANEL_WIDTH: float = 360.0

var _volume_label: Label
var _back: Button


func _ready() -> void:
	custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)

	# Volume: a slider with the number next to it.
	var volume_row := HBoxContainer.new()
	box.add_child(volume_row)
	var volume_name := Label.new()
	volume_name.text = "Volume"
	volume_name.custom_minimum_size.x = 90
	volume_row.add_child(volume_name)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 5
	slider.value = Settings.volume()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(value: float) -> void:
		Settings.set_value("volume", int(value))
		_volume_label.text = "%d%%" % int(value))
	volume_row.add_child(slider)
	_volume_label = Label.new()
	_volume_label.text = "%d%%" % Settings.volume()
	_volume_label.custom_minimum_size.x = 48
	_volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	volume_row.add_child(_volume_label)

	_toggle(box, "Fullscreen", "fullscreen")
	_toggle(box, "Show key help", "show_key_help")
	_toggle(box, "Show tutorial tips", "show_tips")

	var note := Label.new()
	note.text = "Press M in the game to mute quickly."
	note.add_theme_font_size_override("font_size", 13)
	note.modulate.a = 0.7
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)

	box.add_child(HSeparator.new())
	_back = Button.new()
	_back.text = "Back"
	_back.pressed.connect(closed.emit)
	box.add_child(_back)
	slider.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _toggle(box: VBoxContainer, text: String, key: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = text
	toggle.button_pressed = bool(Settings.get_value(key))
	toggle.toggled.connect(func(on: bool) -> void: Settings.set_value(key, on))
	box.add_child(toggle)

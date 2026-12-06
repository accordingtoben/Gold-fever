extends Node
## Player settings (Settings window on the title screen and in the Esc menu):
## volume, fullscreen, and whether the key help and tutorial tips show.
## Register as an autoload named "Settings" (Project Settings > Autoload),
## anywhere below EventBus. No class_name: it would clash with the autoload
## name.
##
## Settings belong to the player, not to a saved game: they're kept in their
## own file (data/settings.json "file", e.g. user://settings.cfg) and stay
## the same across new games. Defaults live in data/settings.json.
## Change one with set_value(); everything that cares listens for
## EventBus.settings_changed.

const DATA_PATH: String = "res://data/settings.json"
const SECTION: String = "settings"

var _data: Dictionary = {}
var _values: Dictionary = {}


func _ready() -> void:
	_data = DataLoader.load_json(DATA_PATH)
	_values = (_data["defaults"] as Dictionary).duplicate()
	var file := ConfigFile.new()
	if file.load(str(_data["file"])) == OK:
		for key: String in _values.keys():
			_values[key] = file.get_value(SECTION, key, _values[key])
	_apply()


func get_value(key: String) -> Variant:
	return _values.get(key)


## Volume from 0 (silent) to 100.
func volume() -> int:
	return int(_values["volume"])


func show_key_help() -> bool:
	return bool(_values["show_key_help"])


func show_tips() -> bool:
	return bool(_values["show_tips"])


func set_value(key: String, value: Variant) -> void:
	if not _values.has(key) or _values[key] == value:
		return
	_values[key] = value
	_apply()
	_write()
	EventBus.settings_changed.emit()


func _apply() -> void:
	var bus: int = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume() / 100.0, 0.0001)))
	# Not in the editor's embedded game window, which can't go fullscreen.
	if not Engine.is_embedded_in_editor():
		var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN \
			if bool(_values["fullscreen"]) else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)


func _write() -> void:
	var file := ConfigFile.new()
	for key: String in _values.keys():
		file.set_value(SECTION, key, _values[key])
	if file.save(str(_data["file"])) != OK:
		push_warning("Could not write %s" % _data["file"])

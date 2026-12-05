extends Node
## Saving and loading. Must be the LAST entry in the Autoload list.
##
## Anything with state to keep joins the "saveable" group and provides:
##   save_key() -> String           # its section name in the save file
##   save_state() -> Dictionary     # what to write
##   load_state(data: Dictionary)   # restore from what was written
##
## Loading (and New Game) reloads the main scene so the world is rebuilt
## cleanly: the map regenerates from the saved seed, then, once the world is
## ready (EventBus.world_ready), every saveable gets its section back.
## On launch, an existing save is loaded automatically.
##
## The game autosaves when you rest in town and when you close the window
## (not when you stop the game from the editor's Stop button).
## File: user://savegame.dat (on Windows: %APPDATA%\Godot\app_userdata\Gold Fever).

const SAVE_PATH: String = "user://savegame.dat"
const SAVE_VERSION: int = 1
const GROUP: String = "saveable"

## The save being loaded, until the world is ready to receive it.
var _pending: Dictionary = {}


func _ready() -> void:
	EventBus.world_ready.connect(_on_world_ready)
	EventBus.save_requested.connect(save_game)
	if has_save():
		_pending = _read()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## The pending save's section for `key` ({} if not loading). The map uses
## this during its own setup to regenerate from the saved seed.
func pending_section(key: String) -> Dictionary:
	return _pending.get(key, {})


func save_game() -> void:
	var data: Dictionary = { "version": SAVE_VERSION }
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		data[node.call("save_key")] = node.call("save_state")
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write %s" % SAVE_PATH)
		EventBus.message.emit("Couldn't save the game.")
		return
	file.store_var(data)
	EventBus.message.emit("Game saved.")


func load_game() -> void:
	if not has_save():
		EventBus.message.emit("There's no saved game yet.")
		return
	var data: Dictionary = _read()
	if data.is_empty():
		EventBus.message.emit("The save file couldn't be read.")
		return
	_pending = data
	get_tree().reload_current_scene.call_deferred()


## Fresh state and a fresh world. Doesn't touch the save file until the
## next save.
func new_game() -> void:
	_pending = {}
	GameState.new_game()
	get_tree().reload_current_scene.call_deferred()


func _on_world_ready() -> void:
	if _pending.is_empty():
		return
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var key: String = node.call("save_key")
		if _pending.has(key):
			node.call("load_state", _pending[key])
	_pending = {}
	EventBus.message.emit("Game loaded: day %d." % GameState.day)


func _read() -> Dictionary:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {}
	var data: Variant = file.get_var()
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", -1)) != SAVE_VERSION:
		push_warning("Ignoring save file: unreadable or from another version.")
		return {}
	return data

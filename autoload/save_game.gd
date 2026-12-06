extends Node
## Saving and loading. Must be the LAST entry in the Autoload list.
##
## Anything with state to keep joins the "saveable" group and provides:
##   save_key() -> String           # its section name in the save file
##   save_state() -> Dictionary     # what to write
##   load_state(data: Dictionary)   # restore from what was written
##
## Loading (and New Game) (re)loads the main scene so the world is rebuilt
## cleanly: the map regenerates from the saved seed, then, once the world is
## ready (EventBus.world_ready), every saveable gets its section back.
## The game starts on the title screen (scenes/title.tscn), which calls
## new_game() or load_game(); go_to_title() saves and goes back to it.
##
## The game autosaves when you rest in town and when you close the window
## (not when you stop the game from the editor's Stop button). Nothing is
## saved while you're on the title screen, so it can't overwrite your save
## with an empty game.
## File: user://savegame.dat (on Windows: %APPDATA%\Godot\app_userdata\Gold Fever).

const SAVE_PATH: String = "user://savegame.dat"
const SAVE_VERSION: int = 1
const GROUP: String = "saveable"
const MAIN_SCENE: String = "res://scenes/main.tscn"
const TITLE_SCENE: String = "res://scenes/title.tscn"

## The save being loaded, until the world is ready to receive it.
var _pending: Dictionary = {}
## True while a game world is loaded (not on the title screen).
var _in_world: bool = false
## True from New Game until the intro has taken it (take_fresh_start).
var _fresh_start: bool = false


func _ready() -> void:
	EventBus.world_ready.connect(_on_world_ready)
	EventBus.save_requested.connect(save_game)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _in_world:
		save_game()


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## The pending save's section for `key` ({} if not loading). The map uses
## this during its own setup to regenerate from the saved seed.
func pending_section(key: String) -> Dictionary:
	return _pending.get(key, {})


## A few facts about the saved game for the title screen ({} if none):
## "day", "money", "gold" (grams).
func save_summary() -> Dictionary:
	if not has_save():
		return {}
	var data: Dictionary = _read()
	var state: Dictionary = data.get("game_state", {})
	if state.is_empty():
		return {}
	return {
		"day": int(state.get("day", 1)),
		"money": int(state.get("money", 0)),
		"gold": float(data.get("inventory", {}).get("gold_grams", 0.0)),
	}


func save_game() -> void:
	if not _in_world:
		return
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
	_in_world = false # until the loaded world is ready
	_fresh_start = false
	get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)


## Fresh state and a fresh world. Doesn't touch the save file until the
## next save.
func new_game() -> void:
	_pending = {}
	_in_world = false
	_fresh_start = true
	GameState.new_game()
	get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)


## True once, right after New Game (not after a load): the store keeper's
## introduction uses this to greet a brand-new prospector.
func take_fresh_start() -> bool:
	var fresh: bool = _fresh_start
	_fresh_start = false
	return fresh


## Saves (if you're in a game) and goes back to the title screen.
func go_to_title() -> void:
	save_game()
	_in_world = false
	_pending = {}
	get_tree().change_scene_to_file.call_deferred(TITLE_SCENE)


func _on_world_ready() -> void:
	_in_world = true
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

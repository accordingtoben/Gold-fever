extends Node
## Plays sound effects when game events happen, plus a quiet looping
## ambience. Which EventBus signal plays which sound, and each sound's file,
## volume and random pitch wobble, live in res://data/audio.json.
## Press M to mute / unmute everything.
##
## The placeholder .wav files in assets/audio/ come from generate_sfx.py;
## drop in a real recording with the same file name to replace one.

const DATA_PATH: String = "res://data/audio.json"

## name -> { "stream": AudioStream, "volume_db": float, "pitch_jitter": float }
var _sounds: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _ambience: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	var folder: String = str(data["folder"])

	for sound_name: String in data["sounds"]:
		var info: Dictionary = data["sounds"][sound_name]
		var stream: AudioStream = _load_stream(folder + str(info["file"]))
		if stream == null:
			continue
		_sounds[sound_name] = {
			"stream": stream,
			"volume_db": float(info["volume_db"]),
			"pitch_jitter": float(info["pitch_jitter"]),
		}

	for i: int in int(data["voices"]):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_voices.append(player)

	_connect_events(data["events"])
	EventBus.mute_toggle_requested.connect(_toggle_mute)
	_start_ambience(folder, data["ambience"])


## Stop everything when leaving the tree (load, new game, quit).
func _exit_tree() -> void:
	if _ambience != null:
		_ambience.stop()
		_ambience.stream = null
	for player: AudioStreamPlayer in _voices:
		player.stop()
		player.stream = null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("mute"):
		_toggle_mute()


func _toggle_mute() -> void:
	var muted: bool = not AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, muted)
	EventBus.message.emit("Sound off." if muted else "Sound on.")


## Plays a named sound on the next free voice (or the oldest one).
func play(sound_name: String) -> void:
	if not _sounds.has(sound_name):
		return
	var sound: Dictionary = _sounds[sound_name]
	var player: AudioStreamPlayer = _free_voice()
	player.stream = sound["stream"]
	player.volume_db = sound["volume_db"]
	var jitter: float = sound["pitch_jitter"]
	player.pitch_scale = 1.0 + _rng.randf_range(-jitter, jitter)
	player.play()


func _free_voice() -> AudioStreamPlayer:
	for player: AudioStreamPlayer in _voices:
		if not player.playing:
			return player
	# All busy: reuse them in turn.
	var player: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	return player


## Like the tutorial: signals have different argument counts, so each
## connection drops the arguments and just plays its sound.
func _connect_events(events: Dictionary) -> void:
	var arg_counts: Dictionary = {}
	for sig: Dictionary in EventBus.get_signal_list():
		arg_counts[sig["name"]] = (sig["args"] as Array).size()
	for signal_name: String in events:
		if not arg_counts.has(signal_name):
			push_warning("audio.json: EventBus has no signal '%s'" % signal_name)
			continue
		var handler: Callable = play.bind(str(events[signal_name]))
		if arg_counts[signal_name] > 0:
			handler = handler.unbind(arg_counts[signal_name])
		EventBus.connect(signal_name, handler)


func _start_ambience(folder: String, info: Dictionary) -> void:
	var stream: AudioStream = _load_stream(folder + str(info["file"]))
	if stream == null:
		return
	var wav := stream as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
	_ambience = AudioStreamPlayer.new()
	_ambience.stream = stream
	_ambience.volume_db = float(info["volume_db"])
	add_child(_ambience)
	_ambience.play()


func _load_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		push_warning("Missing sound: %s (run assets/audio/generate_sfx.py)" % path)
		return null
	return load(path) as AudioStream

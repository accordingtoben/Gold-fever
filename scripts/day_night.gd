extends CanvasModulate
## Tints the whole world by time of day: dark blue at night, warm at dawn and
## dusk, untinted by day. Only affects the world, not the HUD or windows
## (those are on their own CanvasLayers).
## Colours are keyframes in res://data/time.json ("light_keys").

const DATA_PATH: String = "res://data/time.json"

## Each: { "hour": float, "color": Color }, sorted by hour.
var _keys: Array[Dictionary] = []


func _ready() -> void:
	var data: Dictionary = DataLoader.load_json(DATA_PATH)
	for key: Variant in data["light_keys"]:
		_keys.append({ "hour": float(key["hour"]), "color": Color(str(key["color"])) })
	_keys.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["hour"] < b["hour"])
	EventBus.time_changed.connect(_apply)
	_apply(GameState.time_of_day)


func _apply(hour: float) -> void:
	color = color_at(hour)


## Blends between the two keyframes either side of `hour`.
func color_at(hour: float) -> Color:
	if _keys.is_empty():
		return Color.WHITE
	if hour <= _keys[0]["hour"]:
		return _keys[0]["color"]
	for i: int in range(1, _keys.size()):
		var b: Dictionary = _keys[i]
		if hour <= b["hour"]:
			var a: Dictionary = _keys[i - 1]
			var t: float = inverse_lerp(a["hour"], b["hour"], hour)
			return (a["color"] as Color).lerp(b["color"], t)
	return _keys[-1]["color"]

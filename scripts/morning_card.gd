extends CanvasLayer
## The morning title card. Whenever a new day starts (sleeping in the tent,
## resting in town, passing out, or loading a game) the screen goes black,
## the day number, the gold you carry and today's gold price fade in big in
## the middle, with what you had for breakfast, the food you have left and
## how you're feeling (Health), then the whole card fades away.
## The game keeps running underneath; the card only covers the screen.
## Timings, sizes and colours live in res://data/morning.json.

const DATA_PATH: String = "res://data/morning.json"

var _data: Dictionary = {}
var _black: ColorRect
var _text_box: VBoxContainer
var _day_label: Label
var _gold_label: Label
var _price_label: Label
var _food_label: Label
var _health_label: Label
var _report_label: Label
var _tween: Tween
var _show_queued: bool = false
## The gold price the last card showed, to say whether it went up or down.
var _last_price: float = -1.0


func _ready() -> void:
	layer = 16 # above the tent's fade (15), below the Esc menu (20)
	_data = DataLoader.load_json(DATA_PATH)
	_build()
	EventBus.day_changed.connect(func(_day: int) -> void: _queue_show())
	EventBus.world_ready.connect(_queue_show)


## Several things can announce a new day in the same moment (and the gold
## price is only set just after day_changed), so wait a frame and show once.
func _queue_show() -> void:
	if _show_queued:
		return
	_show_queued = true
	# Black right away, so nothing flashes before the card appears.
	if _tween != null:
		_tween.kill()
	visible = true
	_black.modulate.a = 1.0
	_text_box.modulate.a = 0.0
	_show.call_deferred()


func _show() -> void:
	_show_queued = false
	_fill_in()
	_tween = create_tween()
	_tween.tween_property(_text_box, "modulate:a", 1.0, float(_data["text_fade_in_seconds"]))
	_tween.tween_interval(float(_data["hold_seconds"]))
	_tween.tween_property(_black, "modulate:a", 0.0, float(_data["fade_out_seconds"])) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(func() -> void: visible = false)


func _fill_in() -> void:
	_day_label.text = "Day %d" % GameState.day
	_gold_label.text = "Gold on hand: %.2f g" % Inventory.gold_grams
	var price: float = GameState.gold_price
	_price_label.text = "Gold price: $%.2f per gram" % price
	_price_label.remove_theme_color_override("font_color")
	_price_label.add_theme_color_override("font_color", Color(str(_data["text_color"])))
	if _last_price > 0.0 and not is_equal_approx(price, _last_price):
		var up: bool = price > _last_price
		_price_label.text += "  (%s $%.2f)" % ["up" if up else "down", absf(price - _last_price)]
		_price_label.add_theme_color_override("font_color", Color(str(_data["up_color" if up else "down_color"])))
	_last_price = price
	_food_label.text = "Food: %d day%s of rations, %d of fresh food" % [Health.rations, "" if Health.rations == 1 else "s", Health.fresh]
	var symptoms: PackedStringArray = Health.get_symptoms()
	_health_label.text = "In good health" if symptoms.is_empty() else "Feeling: " + ", ".join(symptoms)
	_health_label.add_theme_color_override("font_color",
		Color(str(_data["text_color"] if symptoms.is_empty() else _data["down_color"])))
	_report_label.text = Health.morning_report
	_report_label.visible = Health.morning_report != ""


func _build() -> void:
	# _black holds everything, so fading it fades the whole card.
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_black)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.add_child(center)
	_text_box = VBoxContainer.new()
	_text_box.add_theme_constant_override("separation", 10)
	center.add_child(_text_box)

	_day_label = _label(int(_data["day_font_size"]), Color(str(_data["title_color"])))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	_text_box.add_child(gap)
	_gold_label = _label(int(_data["line_font_size"]), Color(str(_data["text_color"])))
	_price_label = _label(int(_data["line_font_size"]), Color(str(_data["text_color"])))
	_food_label = _label(int(_data["line_font_size"]), Color(str(_data["text_color"])))
	_health_label = _label(int(_data["line_font_size"]), Color(str(_data["text_color"])))
	_report_label = _label(int(_data["report_font_size"]), Color(str(_data["text_color"])))
	_report_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_report_label.custom_minimum_size = Vector2(float(_data["report_width"]), 0)
	visible = false


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	_text_box.add_child(label)
	return label

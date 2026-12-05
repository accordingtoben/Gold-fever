class_name PanningMinigame
extends Control
## The panning minigame, drawn entirely in code. Created by PanningSystem.
##
## Hold the tilt key (Space) to tip the pan: the further it tips, the faster
## gravel washes out. But tip past the wobbling "safe line" and gold spills
## too. Fine gold also slowly floats off the whole time, so dawdling at a
## shallow tilt costs gold as well. The pan is done when the gravel is gone;
## whatever fraction of the gold survives is what you keep.
## Numbers come from res://data/panning.json (passed in via setup()).

signal finished(recovered_fraction: float)

const PANEL_SIZE: Vector2 = Vector2(440, 300)
const PAN_RADIUS: float = 100.0
const METER_SIZE: Vector2 = Vector2(28, 200)
const GRAVEL_PIECES: int = 80
const GOLD_FLECKS: int = 14
const FONT_SIZE: int = 16

const COLOR_PANEL: Color = Color(0.08, 0.1, 0.14, 0.92)
const COLOR_PAN_RIM: Color = Color("#4a4a4f")
const COLOR_PAN: Color = Color("#7c7c84")
const COLOR_WATER: Color = Color(0.35, 0.55, 0.8, 0.35)
const COLOR_GRAVEL: Color = Color("#5e5146")
const COLOR_GOLD: Color = Color("#ffd23f")
const COLOR_SAFE: Color = Color("#5fbf5f")
const COLOR_SPILL: Color = Color("#e04a3a")

var _tilt_speed: float = 0.0
var _level_speed: float = 0.0
var _wash_rate: float = 0.0
var _safe_base: float = 0.0
var _safe_wobble: float = 0.0
var _ambient_loss: float = 0.0
var _spill_loss: float = 0.0
var _result_seconds: float = 0.0

var _bucket_grams: float = 0.0
var _gravel: float = 1.0
var _gold: float = 1.0
var _tilt: float = 0.0
var _safe_line: float = 0.0
var _time: float = 0.0
var _done: bool = false
var _result_timer: float = 0.0
var _was_tilting: bool = false

var _gravel_spots: PackedVector2Array = PackedVector2Array()
var _gold_spots: PackedVector2Array = PackedVector2Array()


## Call before adding to the tree. `bucket_grams` is only used to show the
## result at the end.
func setup(data: Dictionary, bucket_grams: float) -> void:
	_tilt_speed = float(data["tilt_speed"])
	_level_speed = float(data["level_speed"])
	_wash_rate = float(data["wash_rate"])
	_safe_base = float(data["safe_line_base"])
	_safe_wobble = float(data["safe_line_wobble"])
	_ambient_loss = float(data["ambient_loss_per_second"])
	_spill_loss = float(data["spill_loss_per_second"])
	_result_seconds = float(data["result_seconds"])
	_bucket_grams = bucket_grams
	_gravel = float(data.get("start_gravel", 1.0)) # sluice concentrate starts low


func _ready() -> void:
	# Anchors AND offsets: anchors alone leave the size at 0x0, which
	# centres everything on the top-left corner.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_time = rng.randf() * 10.0 # so the wobble doesn't start the same every pan
	_gravel_spots = _scatter(rng, GRAVEL_PIECES, PAN_RADIUS - 16.0)
	_gold_spots = _scatter(rng, GOLD_FLECKS, PAN_RADIUS * 0.45) # gold sinks to the middle


func _process(delta: float) -> void:
	if _done:
		_result_timer -= delta
		if _result_timer <= 0.0:
			set_process(false)
			finished.emit(_gold)
		return

	_time += delta
	_safe_line = clampf(_safe_base + _safe_wobble * (sin(_time * 1.3) + 0.6 * sin(_time * 2.9 + 1.0)) / 1.6, 0.05, 0.95)

	var tilting: bool = Input.is_action_pressed("pan_tilt")
	if tilting and not _was_tilting:
		EventBus.pan_swished.emit() # each new press of Space sloshes the water
	_was_tilting = tilting
	if tilting:
		_tilt = minf(_tilt + _tilt_speed * delta, 1.0)
	else:
		_tilt = maxf(_tilt - _level_speed * delta, 0.0)

	_gravel = maxf(_gravel - _wash_rate * _tilt * _tilt * delta, 0.0)
	var spill: float = maxf(_tilt - _safe_line, 0.0)
	_gold = maxf(_gold - (_ambient_loss + _spill_loss * spill) * delta, 0.0)

	if _gravel <= 0.0:
		_done = true
		_result_timer = _result_seconds
	queue_redraw()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var center: Vector2 = size / 2.0
	var panel := Rect2(center - PANEL_SIZE / 2.0, PANEL_SIZE)
	draw_rect(panel, COLOR_PANEL)

	if _done:
		var kept: int = roundi(_gold * 100.0)
		_text(font, center + Vector2(0, -12), "You recover %.2f g of gold" % (_bucket_grams * _gold), COLOR_GOLD)
		_text(font, center + Vector2(0, 16), "(kept %d%% of the gold in the pan)" % kept, Color.WHITE)
		return

	_text(font, panel.position + Vector2(PANEL_SIZE.x / 2.0, 26), "Hold SPACE to tilt the pan and wash out the gravel.", Color.WHITE)
	_text(font, panel.position + Vector2(PANEL_SIZE.x / 2.0, 46), "Tip past the line and gold spills!", COLOR_SPILL)

	# The pan, squashed and turned a little as it tilts.
	var pan_center: Vector2 = center + Vector2(-50, 20)
	draw_set_transform(pan_center, -_tilt * 0.35, Vector2(1.0, 1.0 - _tilt * 0.35))
	draw_circle(Vector2.ZERO, PAN_RADIUS, COLOR_PAN_RIM)
	draw_circle(Vector2.ZERO, PAN_RADIUS - 8.0, COLOR_PAN)
	for i: int in ceili(_gold * GOLD_FLECKS):
		draw_circle(_gold_spots[i], 2.5, COLOR_GOLD)
	for i: int in ceili(_gravel * GRAVEL_PIECES):
		draw_circle(_gravel_spots[i], 4.0, COLOR_GRAVEL)
	draw_circle(Vector2.ZERO, PAN_RADIUS - 8.0, COLOR_WATER)
	draw_set_transform(Vector2.ZERO)

	# Tilt meter: fill shows tilt; red zone is above the (moving) safe line.
	var meter := Rect2(center + Vector2(130, -METER_SIZE.y / 2.0 + 20), METER_SIZE)
	draw_rect(meter, Color(0, 0, 0, 0.6))
	var safe_y: float = meter.end.y - _safe_line * METER_SIZE.y
	draw_rect(Rect2(meter.position, Vector2(METER_SIZE.x, safe_y - meter.position.y)), Color(COLOR_SPILL, 0.3))
	var fill_h: float = _tilt * METER_SIZE.y
	var fill_color: Color = COLOR_SPILL if _tilt > _safe_line else COLOR_SAFE
	draw_rect(Rect2(meter.position.x, meter.end.y - fill_h, METER_SIZE.x, fill_h), fill_color)
	draw_line(Vector2(meter.position.x - 6, safe_y), Vector2(meter.end.x + 6, safe_y), Color.WHITE, 2.0)
	draw_rect(meter, Color.WHITE, false, 1.0)

	_text(font, Vector2(center.x, panel.end.y - 16), "Gravel left: %d%%" % ceili(_gravel * 100.0), Color.WHITE)


func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	draw_string(font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


func _scatter(rng: RandomNumberGenerator, count: int, radius: float) -> PackedVector2Array:
	var spots := PackedVector2Array()
	for i: int in count:
		spots.append(Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * radius)
	return spots

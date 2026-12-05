class_name RockerMinigame
extends Control
## The rocker (cradle) minigame, drawn entirely in code. Created by
## RockerSystem. A one-man routine with three jobs to juggle:
##   SPACE  shovel a scoop of paydirt into the hopper,
##   A / D  (pressed in turn) rock the cradle; how hard follows your pace,
##          so a steady rhythm stays in the green and mashing goes red,
##   W      pour a bucket of water in.
## Dirt in the hopper only washes through while there's water in the cradle
## and it's rocking at a steady pace (the green band). Rock too hard and gold
## sloshes out with the water. The gold the riffles catch is the result.
## Esc stops early: any dirt not yet washed goes back in your buckets.
## Numbers come from res://data/rocker.json (passed in via setup()).

## `caught` grams of gold on the riffles; `leftover` grams per bucket of
## paydirt that wasn't washed (empty if all of it was).
signal finished(caught: float, leftover: Array[float])

const PANEL_SIZE: Vector2 = Vector2(560, 360)
const FONT_SIZE: int = 16
const METER_SIZE: Vector2 = Vector2(26, 170)
const TROUGH_SIZE: Vector2 = Vector2(220, 56)

const COLOR_PANEL: Color = Color(0.08, 0.1, 0.14, 0.97)
const COLOR_WOOD: Color = Color("#966c3e")
const COLOR_WOOD_DARK: Color = Color("#644426")
const COLOR_DIRT: Color = Color("#b08a56")
const COLOR_DIRT_DARK: Color = Color("#7a5a36")
const COLOR_WATER: Color = Color(0.35, 0.55, 0.8, 0.75)
const COLOR_GOLD: Color = Color("#ffd23f")
const COLOR_GOOD: Color = Color("#5fbf5f")
const COLOR_BAD: Color = Color("#e04a3a")
const COLOR_HINT: Color = Color("#f2e6c8")

var _d: Dictionary = {}
var _scoops_per_bucket: int = 4
## Grams of gold in each scoop still in the buckets, in shovelling order.
var _scoops: Array[float] = []
var _total_scoops: int = 0
var _hopper_dirt: float = 0.0 # in scoops
var _hopper_gold: float = 0.0 # grams
var _water: float = 0.0 # 0..1
var _rock: float = 0.0 # 0..1, how hard it's rocking
var _last_rock_key: int = 0 # -1 left, +1 right
## Your rocking pace: alternating presses per second (smoothed).
var _cadence: float = 0.0
## Seconds since the last alternating press.
var _since_press: float = 999.0
var _phase: float = 0.0
var _caught: float = 0.0
var _sloshed: bool = false
var _shovel_cooldown: float = 0.0
var _pour_cooldown: float = 0.0
var _tired: bool = false
var _done: bool = false
var _result_timer: float = 0.0
var _leftover: Array[float] = []


## Call before adding to the tree. `buckets` holds the grams of gold in each
## bucket of paydirt being washed.
func setup(data: Dictionary, buckets: Array[float]) -> void:
	_d = data
	_scoops_per_bucket = int(data["scoops_per_bucket"])
	for grams: float in buckets:
		for i: int in _scoops_per_bucket:
			_scoops.append(grams / _scoops_per_bucket)
	_total_scoops = _scoops.size()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unhandled_input(event: InputEvent) -> void:
	if not _done and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()


func _process(delta: float) -> void:
	if _done:
		_result_timer -= delta
		if _result_timer <= 0.0:
			set_process(false)
			finished.emit(_caught, _leftover)
		return

	_shovel_cooldown = maxf(_shovel_cooldown - delta, 0.0)
	_pour_cooldown = maxf(_pour_cooldown - delta, 0.0)

	# Shovel: one scoop from the buckets into the hopper.
	if Input.is_action_just_pressed("pan_tilt") and _shovel_cooldown <= 0.0 \
			and not _scoops.is_empty() and _hopper_dirt <= float(_d["hopper_capacity"]) - 1.0:
		if GameState.use_stamina(float(_d["stamina_per_scoop"])):
			var grams: float = _scoops.pop_front()
			_hopper_dirt += 1.0
			_hopper_gold += grams
			_shovel_cooldown = float(_d["shovel_seconds"])
			EventBus.rocker_shovelled.emit()
		else:
			_tired = true

	# Pour a bucket of water in.
	if Input.is_action_just_pressed("move_up") and _pour_cooldown <= 0.0 and _water < 1.0:
		if GameState.use_stamina(float(_d["stamina_per_pour"])):
			_water = minf(_water + float(_d["water_per_pour"]), 1.0)
			_pour_cooldown = float(_d["pour_seconds"])
			EventBus.rocker_poured.emit()
		else:
			_tired = true

	# Rock: how hard it rocks follows your PACE of pressing left and right
	# in turn, not how many times you press. A relaxed A, D, A, D sits in
	# the green; mashing them tips it into the red. Stop and it slows down.
	# The first press from rest gets it swinging at a gentle pace at once.
	_since_press += delta
	var key: int = 0
	if Input.is_action_just_pressed("move_left"):
		key = -1
	elif Input.is_action_just_pressed("move_right"):
		key = 1
	var stopped: bool = _since_press > float(_d["rock_stop_seconds"])
	# The same side twice in a row does nothing (unless starting from rest).
	if key != 0 and (key != _last_rock_key or stopped):
		var start_pace: float = float(_d["rock_start_presses_per_second"])
		if stopped:
			_cadence = start_pace
		else:
			var pace: float = 1.0 / maxf(_since_press, 0.05)
			_cadence = lerpf(_cadence, pace, float(_d["rock_pace_smoothing"]))
		_since_press = 0.0
		_last_rock_key = key
		EventBus.rocker_rocked.emit()
	# Without presses the pace falls away to nothing.
	var pace_now: float = _cadence if _since_press < float(_d["rock_stop_seconds"]) else 0.0
	pace_now = minf(pace_now, 1.0 / maxf(_since_press - 0.25, 0.01))
	var target: float = clampf(pace_now / float(_d["rock_full_presses_per_second"]), 0.0, 1.0)
	_rock = move_toward(_rock, target, float(_d["rock_meter_speed"]) * delta)
	_phase += delta * (2.0 + _rock * 8.0)

	# Wash: dirt runs through while there's water and it's rocking enough.
	_sloshed = false
	if _hopper_dirt > 0.0 and _water > 0.0 and _rock >= float(_d["rock_steady_min"]):
		var amount: float = minf(float(_d["wash_scoops_per_second"]) * delta, _hopper_dirt)
		amount = minf(amount, _water / float(_d["water_used_per_scoop"]))
		var gold: float = _hopper_gold * amount / _hopper_dirt
		_sloshed = _rock > float(_d["rock_steady_max"])
		var kept: float = float(_d["gold_kept_too_hard" if _sloshed else "gold_kept_steady"])
		_caught += gold * kept
		_hopper_gold -= gold
		_hopper_dirt -= amount
		_water = maxf(_water - amount * float(_d["water_used_per_scoop"]), 0.0)
		if _hopper_dirt < 0.0001:
			_hopper_dirt = 0.0
			_hopper_gold = 0.0

	if _scoops.is_empty() and _hopper_dirt <= 0.0:
		_finish()
	queue_redraw()


## Done (or stopped with Esc): unwashed dirt goes back into buckets.
func _finish() -> void:
	var left_scoops: float = _scoops.size() + _hopper_dirt
	var left_gold: float = _hopper_gold
	for grams: float in _scoops:
		left_gold += grams
	if left_scoops > 0.01:
		var buckets: int = maxi(1, roundi(left_scoops / _scoops_per_bucket))
		for i: int in buckets:
			_leftover.append(left_gold / buckets)
	_done = true
	_result_timer = float(_d["result_seconds"])
	queue_redraw()


## How many buckets' worth of dirt went through (for time spent).
func buckets_washed() -> float:
	return (_total_scoops - _scoops.size() - _hopper_dirt) / float(_scoops_per_bucket)


# --- Drawing ---

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var center: Vector2 = size / 2.0
	var panel := Rect2(center - PANEL_SIZE / 2.0, PANEL_SIZE)
	draw_rect(panel, COLOR_PANEL)

	if _done:
		_text(font, center + Vector2(0, -24), "The riffles caught %.2f g of gold" % _caught, COLOR_GOLD)
		_text(font, center + Vector2(0, 4), "It's in your concentrate pan: clean it up at the river (Q).", Color.WHITE)
		if not _leftover.is_empty():
			_text(font, center + Vector2(0, 30), "%d bucket%s of dirt went back unwashed." % [_leftover.size(), "" if _leftover.size() == 1 else "s"], COLOR_HINT)
		return

	var top: float = panel.position.y
	_text(font, Vector2(center.x, top + 26), "SPACE shovel dirt in    A / D rock (in turn)    W pour water", Color.WHITE)
	_text(font, Vector2(center.x, top + 48), "Keep it rocking in the green with water in, or nothing washes.", COLOR_HINT)

	_draw_rocker(center + Vector2(-60, 30))

	# Meters on the right: rocking speed and water.
	var rock_meter := Rect2(Vector2(panel.end.x - 120, center.y - METER_SIZE.y / 2.0 + 20), METER_SIZE)
	var lo: float = float(_d["rock_steady_min"])
	var hi: float = float(_d["rock_steady_max"])
	draw_rect(rock_meter, Color(0, 0, 0, 0.6))
	_band(rock_meter, lo, hi, Color(COLOR_GOOD, 0.3))
	_band(rock_meter, hi, 1.0, Color(COLOR_BAD, 0.3))
	var rock_color: Color = COLOR_BAD if _rock > hi else (COLOR_GOOD if _rock >= lo else Color(0.6, 0.6, 0.6))
	_band(rock_meter, 0.0, _rock, rock_color)
	draw_rect(rock_meter, Color.WHITE, false, 1.0)
	_text(font, Vector2(rock_meter.get_center().x, rock_meter.end.y + 20), "Rock", Color.WHITE)

	var water_meter := Rect2(rock_meter.position + Vector2(52, 0), METER_SIZE)
	draw_rect(water_meter, Color(0, 0, 0, 0.6))
	_band(water_meter, 0.0, _water, COLOR_WATER)
	draw_rect(water_meter, Color.WHITE, false, 1.0)
	_text(font, Vector2(water_meter.get_center().x, water_meter.end.y + 20), "Water", Color.WHITE)

	var buckets_left: int = ceili(_scoops.size() / float(_scoops_per_bucket))
	_text(font, Vector2(center.x - 60, panel.end.y - 40), _status(), COLOR_BAD if _status_is_bad() else COLOR_HINT)
	_text(font, Vector2(center.x, panel.end.y - 14),
		"Dirt left to shovel: %d bucket%s    Esc: stop" % [buckets_left, "" if buckets_left == 1 else "s"], Color.WHITE)


func _status() -> String:
	if _tired:
		return "Too tired to keep going. Esc to stop."
	if _sloshed:
		return "Too hard! Gold is sloshing out the end."
	if _hopper_dirt <= 0.0:
		return "Hopper's empty: shovel some dirt in (SPACE)."
	if _water <= 0.0:
		return "It's dry: pour some water in (W)."
	if _rock < float(_d["rock_steady_min"]):
		return "Rock it (A / D in turn)."
	return "Washing..."


func _status_is_bad() -> bool:
	return _tired or _sloshed


## The cradle from the side, tipping as it rocks: hopper of dirt on top,
## water inside, gold on the riffles.
func _draw_rocker(at: Vector2) -> void:
	var angle: float = sin(_phase) * _rock * 0.22
	draw_set_transform(at, angle)
	var half: Vector2 = TROUGH_SIZE / 2.0
	# runners
	var runner := PackedVector2Array()
	for i: int in 13:
		var x: float = lerpf(-half.x - 16.0, half.x + 16.0, i / 12.0)
		runner.append(Vector2(x, half.y + 6.0 + pow(x / (half.x + 16.0), 2.0) * -14.0 + 4.0))
	draw_polyline(runner, COLOR_WOOD_DARK, 7.0)
	# trough
	var trough := Rect2(-half, TROUGH_SIZE)
	draw_rect(trough, COLOR_WOOD)
	var inner := trough.grow(-6.0)
	draw_rect(inner, COLOR_WOOD_DARK)
	if _water > 0.0:
		var h: float = inner.size.y * _water
		draw_rect(Rect2(inner.position.x, inner.end.y - h, inner.size.x, h), COLOR_WATER)
	# riffles with the gold caught so far
	for i: int in 4:
		var x: float = lerpf(inner.position.x + 30.0, inner.end.x - 16.0, i / 3.0)
		draw_line(Vector2(x, inner.end.y), Vector2(x, inner.end.y - 9.0), COLOR_WOOD, 3.0)
	var flecks: int = mini(ceili(_caught * 6.0), 24)
	for i: int in flecks:
		var x: float = lerpf(inner.position.x + 22.0, inner.end.x - 22.0, fmod(i * 0.618, 1.0))
		draw_circle(Vector2(x, inner.end.y - 2.0), 2.2, COLOR_GOLD)
	draw_rect(trough, Color.BLACK, false, 2.0)
	# hopper (sieve box) on the left end
	var hopper := Rect2(Vector2(-half.x, -half.y - 46.0), Vector2(100, 46))
	draw_rect(hopper, COLOR_WOOD)
	draw_rect(hopper.grow(-4.0), Color(0.12, 0.09, 0.06))
	var fill: float = clampf(_hopper_dirt / float(_d["hopper_capacity"]), 0.0, 1.0)
	var dirt_h: float = (hopper.size.y - 8.0) * fill
	var dirt := Rect2(hopper.position.x + 4.0, hopper.end.y - 4.0 - dirt_h, hopper.size.x - 8.0, dirt_h)
	draw_rect(dirt, COLOR_DIRT)
	for i: int in int(dirt.size.x * dirt.size.y / 60.0): # pebbles
		var p := Vector2(fmod(i * 37.3, dirt.size.x), fmod(i * 17.9, dirt.size.y))
		draw_rect(Rect2(dirt.position + p, Vector2(3, 3)), COLOR_DIRT_DARK)
	draw_rect(hopper, Color.BLACK, false, 2.0)
	# handle
	draw_line(Vector2(half.x - 24.0, -half.y), Vector2(half.x - 24.0, -half.y - 60.0), COLOR_WOOD_DARK, 6.0)
	draw_line(Vector2(half.x - 40.0, -half.y - 60.0), Vector2(half.x - 8.0, -half.y - 60.0), COLOR_WOOD, 6.0)
	draw_set_transform(Vector2.ZERO)


## Fills a meter from `from` to `to` (0..1, bottom to top).
func _band(meter: Rect2, from: float, to: float, color: Color) -> void:
	if to <= from:
		return
	var y0: float = meter.end.y - to * meter.size.y
	draw_rect(Rect2(meter.position.x, y0, meter.size.x, (to - from) * meter.size.y), color)


func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	draw_string(font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)

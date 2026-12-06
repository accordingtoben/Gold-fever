class_name PanScene
extends Node2D
## The picture in the panning minigame: a close-up of the miner's arms
## holding a gold pan over a running stream. Drawn in code at low
## resolution (ART_SIZE) inside a SubViewport that PanningMinigame scales up,
## so it comes out as chunky pixel art like the rest of the game.
##
## PanningMinigame owns the rules; every frame it sets tilt, gravel, gold,
## safe_line and done here, and this only shows them:
##   - tipping the pan squashes it (the far rim dips toward the water),
##     the water runs to the far side and pours over the rim, and gravel
##     slides out and splashes into the stream,
##   - gravel washes away from the outside in, uncovering black sand and
##     the gold in the bottom,
##   - past the safe line (the brass marker on the gauge) the pan shakes and
##     specks of gold go over the rim too,
##   - at the end the pan levels out and the gold left in it glitters.
## The pan picture is the one you own (assets/sprites/panning/<id>.png,
## from generate_pans.py).

const ART_SIZE: Vector2 = Vector2(200, 120)
const PAN_CENTER: Vector2 = Vector2(84, 58)
const WALL_R: float = 38.0
const BOTTOM_R: float = 27.0
const GRAVEL_PIECES: int = 110
const GOLD_FLECKS: int = 16
const BLACK_SAND: int = 150
## The heap of muddy dirt: its radius at a full pan and once washed down.
const DIRT_FULL_R: float = 33.0
const DIRT_MIN_R: float = 4.0
const PEBBLES: int = 70
const STREAKS: int = 46
const BANK_Y: float = 108.0
const GAUGE: Rect2 = Rect2(168, 14, 14, 92)

const WATER: Color = Color8(34, 70, 94)
const WATER_LIGHT: Color = Color8(110, 160, 186)
const FOAM: Color = Color8(196, 226, 236)
const POOL: Color = Color8(46, 92, 128, 200)
const DIRT: Color = Color8(104, 82, 62)
const DIRT_DARK: Color = Color8(84, 66, 50)
const SHEEN: Color = Color8(120, 170, 200, 60)
const GOLD: Color = Color8(255, 210, 60)
const GOLD_LIGHT: Color = Color8(255, 246, 190)
const BLACK_SAND_COLORS: Array[Color] = [Color8(30, 28, 34), Color8(48, 44, 52), Color8(62, 58, 66)]
const GRAVEL_COLORS: Array[Color] = [Color8(112, 92, 72), Color8(92, 76, 62), Color8(136, 120, 100), Color8(84, 84, 90), Color8(150, 112, 80)]
const PEBBLE_COLORS: Array[Color] = [Color8(46, 78, 96), Color8(56, 86, 100), Color8(40, 62, 80), Color8(66, 92, 104)]
const SHIRT: Color = Color8(184, 64, 46)
const SHIRT_SHADE: Color = Color8(138, 44, 32)
const SKIN: Color = Color8(226, 172, 124)
const SKIN_SHADE: Color = Color8(186, 128, 84)
const OUTLINE: Color = Color8(43, 29, 20)
const WOOD: Color = Color8(104, 72, 40)
const BRASS: Color = Color8(236, 196, 96)
const SAFE: Color = Color8(84, 150, 74)
const DANGER: Color = Color8(170, 50, 36)

## Set by PanningMinigame every frame.
var tilt: float = 0.0
var gravel: float = 1.0
var gold: float = 1.0
var safe_line: float = 0.6
var done: bool = false
var pan_texture: Texture2D

var _time: float = 0.0
var _rng := RandomNumberGenerator.new()
## Pan contents, in the pan's own coordinates (centre = 0,0).
var _gravel: Array[Dictionary] = [] # { "pos", "size", "color" }, inner ones first
var _gold_spots: PackedVector2Array = PackedVector2Array()
var _gold_phase: PackedFloat32Array = PackedFloat32Array()
var _black: Array[Dictionary] = []
## The stream: still pebbles on the bed and moving streaks of light.
var _pebbles: Array[Dictionary] = []
var _streaks: Array[Dictionary] = []
## Flying bits (screen coordinates) and the rings they leave in the water.
var _particles: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _shown_gravel: int = 0
var _shown_gold: int = 0
var _xform: Transform2D = Transform2D.IDENTITY
var _sparkled: bool = false


func _ready() -> void:
	_rng.randomize()
	_time = _rng.randf() * 10.0
	for i: int in GRAVEL_PIECES:
		_gravel.append({
			"pos": _scatter(WALL_R - 4.0),
			"size": 1 + int(_rng.randf() < 0.45) + int(_rng.randf() < 0.15),
			"color": GRAVEL_COLORS[_rng.randi() % GRAVEL_COLORS.size()],
		})
	# Inner pieces first: the pan washes from the outside in.
	_gravel.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["pos"] as Vector2).length() < (b["pos"] as Vector2).length())
	for i: int in GOLD_FLECKS:
		_gold_spots.append(_scatter(11.0) + Vector2(0, 3)) # heavy gold sinks low
		_gold_phase.append(_rng.randf() * TAU)
	for i: int in BLACK_SAND:
		_black.append({ "pos": _scatter(15.0) * Vector2(1.0, 0.7) + Vector2(0, 5),
			"color": BLACK_SAND_COLORS[_rng.randi() % BLACK_SAND_COLORS.size()] })
	for i: int in PEBBLES:
		_pebbles.append({ "pos": Vector2(_rng.randf() * ART_SIZE.x, _rng.randf() * BANK_Y),
			"r": _rng.randf_range(0.8, 2.6), "color": PEBBLE_COLORS[_rng.randi() % PEBBLE_COLORS.size()] })
	for i: int in STREAKS:
		_streaks.append({ "x": _rng.randf() * (ART_SIZE.x + 40.0), "y": floorf(_rng.randf() * BANK_Y),
			"len": _rng.randf_range(3.0, 12.0), "speed": _rng.randf_range(14.0, 30.0),
			"bright": _rng.randf() < 0.3 })


## A random spot in a disc of `radius`, more of them toward the middle.
func _scatter(radius: float) -> Vector2:
	return Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * radius


func _process(delta: float) -> void:
	_time += delta
	_update_pan_transform()
	_spawn_spill(delta)
	_move_particles(delta)
	queue_redraw()


## Tipping squashes the pan (the far rim dips), turns it a little, and
## lifts it; past the safe line it shakes.
func _update_pan_transform() -> void:
	var t: float = 0.0 if done else tilt
	var shake := Vector2.ZERO
	if not done and tilt > safe_line:
		shake = Vector2(_rng.randi_range(-1, 1), _rng.randi_range(-1, 1))
	_xform = Transform2D(-0.12 * t, Vector2(1.0, 1.0 - 0.3 * t), 0.0,
		(PAN_CENTER + Vector2(0, -4.0 * t) + shake).round())


# --- Spills ---

func _spawn_spill(delta: float) -> void:
	if done:
		if not _sparkled:
			_sparkled = true
			for i: int in 14:
				_add_particle(_xform * (_scatter(12.0) + Vector2(0, 3)), Vector2.from_angle(_rng.randf() * TAU) * 18.0,
					GOLD_LIGHT, 0.6, false)
		return
	# Water pours over the far rim the further you tip.
	if tilt > 0.12 and _rng.randf() < 60.0 * tilt * tilt * delta:
		_add_particle(_rim_point(), Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-30, -16)),
			FOAM if _rng.randf() < 0.4 else WATER_LIGHT, 0.45, true)
	# Each piece of gravel that washes away goes over the rim...
	var gravel_now: int = ceili(gravel * GRAVEL_PIECES)
	while _shown_gravel > gravel_now and _shown_gravel > 0:
		_shown_gravel -= 1
		var piece: Dictionary = _gravel[_shown_gravel]
		_add_particle(_rim_point(), Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-26, -14)),
			piece["color"], 0.5, true)
	_shown_gravel = maxi(_shown_gravel, gravel_now)
	# ...and so does each speck of gold you lose.
	var gold_now: int = ceili(gold * GOLD_FLECKS)
	while _shown_gold > gold_now and _shown_gold > 0:
		_shown_gold -= 1
		_add_particle(_rim_point(), Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-24, -14)), GOLD, 0.7, true)
	_shown_gold = maxi(_shown_gold, gold_now)


## A spot on the far (top) rim, where things go over, in screen space.
func _rim_point() -> Vector2:
	var a: float = -PI / 2.0 + _rng.randf_range(-0.6, 0.6)
	return _xform * (Vector2.from_angle(a) * (WALL_R + 2.0))


func _add_particle(at: Vector2, velocity: Vector2, color: Color, life: float, splash: bool) -> void:
	_particles.append({ "pos": at, "vel": velocity, "color": color, "life": life, "max": life, "splash": splash })


func _move_particles(delta: float) -> void:
	for p: Dictionary in _particles:
		p["pos"] += p["vel"] * delta
		p["vel"] *= 1.0 - 2.5 * delta # slowing as it drops into the stream
		p["life"] -= delta
		if p["life"] <= 0.0 and p["splash"]:
			_rings.append({ "pos": p["pos"], "age": 0.0 })
	_particles = _particles.filter(func(p: Dictionary) -> bool: return p["life"] > 0.0)
	for ring: Dictionary in _rings:
		ring["age"] += delta
		ring["pos"] += Vector2(22.0 * delta, 0) # carried off downstream
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r["age"] < 0.6)


# --- Drawing ---

func _draw() -> void:
	_draw_stream()
	_draw_arms()
	_draw_pan()
	_draw_hands()
	for p: Dictionary in _particles:
		var fade: float = clampf(p["life"] / p["max"] * 1.5, 0.0, 1.0)
		draw_rect(Rect2((p["pos"] as Vector2).floor(), Vector2.ONE), Color(p["color"], fade))
	_draw_gauge()


func _draw_stream() -> void:
	draw_rect(Rect2(Vector2.ZERO, ART_SIZE), WATER)
	for pebble: Dictionary in _pebbles:
		var wobble := Vector2(sin(_time * 2.0 + pebble["pos"].y) * 0.6, 0)
		draw_circle((pebble["pos"] + wobble).floor(), pebble["r"], pebble["color"])
	for streak: Dictionary in _streaks:
		var x: float = fmod(streak["x"] + _time * streak["speed"], ART_SIZE.x + 40.0) - 20.0
		var color: Color = Color(FOAM, 0.55) if streak["bright"] else Color(WATER_LIGHT, 0.45)
		draw_rect(Rect2(floorf(x), streak["y"], floorf(streak["len"]), 1), color)
	# Splashes: two little dashes spreading apart on the water.
	for ring: Dictionary in _rings:
		var spread: float = floorf(1.0 + ring["age"] * 10.0)
		var at: Vector2 = (ring["pos"] as Vector2).floor()
		var color := Color(FOAM, 1.0 - ring["age"] / 0.6)
		draw_rect(Rect2(at + Vector2(-spread - 2, 0), Vector2(2, 1)), color)
		draw_rect(Rect2(at + Vector2(spread, 0), Vector2(2, 1)), color)
		if ring["age"] < 0.15:
			draw_rect(Rect2(at + Vector2(0, -1), Vector2.ONE), color)
	# The bank you're kneeling on.
	draw_rect(Rect2(0, BANK_Y, ART_SIZE.x, ART_SIZE.y - BANK_Y), Color8(150, 112, 80))
	draw_rect(Rect2(0, BANK_Y, ART_SIZE.x, 1), Color8(196, 226, 236, 140))
	draw_rect(Rect2(0, BANK_Y + 1, ART_SIZE.x, 2), Color8(112, 86, 66))
	for i: int in 24:
		draw_rect(Rect2(fmod(i * 37.0, ART_SIZE.x), BANK_Y + 4 + (i * 5) % 8, 2, 1), Color8(126, 94, 68))


## The pan's left and right handholds, in screen space.
func _grips() -> Array[Vector2]:
	return [_xform * Vector2(-WALL_R - 3.0, 6.0), _xform * Vector2(WALL_R + 3.0, 6.0)]


## Sleeves coming up from the bottom corners to the pan.
func _draw_arms() -> void:
	var grips: Array[Vector2] = _grips()
	var shoulders: Array[Vector2] = [Vector2(18, ART_SIZE.y + 6), Vector2(150, ART_SIZE.y + 6)]
	for i: int in 2:
		var from: Vector2 = shoulders[i]
		var to: Vector2 = grips[i] + Vector2(0, 6)
		draw_line(from, to, OUTLINE, 13.0)
		draw_line(from, to, SHIRT_SHADE, 11.0)
		draw_line(from + Vector2(-1, -1), to + Vector2(-1, -1), SHIRT, 7.0)
		# Cuff.
		draw_circle(to, 5.5, OUTLINE)
		draw_circle(to, 4.5, SHIRT_SHADE)


func _draw_pan() -> void:
	draw_set_transform_matrix(_xform)
	if pan_texture != null:
		draw_texture(pan_texture, -pan_texture.get_size() / 2.0)
	var t: float = 0.0 if done else tilt
	# A thin film of water over the whole bottom.
	draw_circle(Vector2.ZERO, WALL_R - 1.0, SHEEN)
	# Black sand, then gold, then the gravel over them.
	for grain: Dictionary in _black:
		draw_rect(Rect2((grain["pos"] as Vector2).floor(), Vector2(2, 1)), grain["color"])
	for i: int in ceili(gold * GOLD_FLECKS):
		var spot: Vector2 = _gold_spots[i].floor()
		draw_rect(Rect2(spot, Vector2.ONE), GOLD)
		var glint: float = sin(_time * (5.0 if done else 2.2) + _gold_phase[i])
		if glint > (0.6 if done else 0.93):
			draw_rect(Rect2(spot, Vector2.ONE), GOLD_LIGHT)
			if done:
				for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
					draw_rect(Rect2(spot + d, Vector2.ONE), Color(GOLD_LIGHT, 0.7))
	var slide: float = 7.0 * t
	_draw_dirt(slide)
	for i: int in ceili(gravel * GRAVEL_PIECES):
		var piece: Dictionary = _gravel[i]
		var pos: Vector2 = piece["pos"]
		# Loose gravel slides toward the low (far) side as you tip.
		var moved := Vector2(pos.x, pos.y - slide * (0.4 + pos.length() / WALL_R))
		if moved.length() > WALL_R - 3.0:
			moved = moved.normalized() * (WALL_R - 3.0)
		var s: int = piece["size"]
		draw_rect(Rect2(moved.floor(), Vector2(s, s)), piece["color"])
		if s > 1:
			draw_rect(Rect2(moved.floor(), Vector2.ONE), Color(piece["color"]).lightened(0.25))
	# The water pools on the low side when you tip, with a bright surface
	# line sloshing back and forth; level, it just ripples.
	var slosh: float = sin(_time * 6.0) * (1.0 + 2.0 * t)
	var line_y: float = lerpf(WALL_R - 6.0, -8.0, t) + slosh
	if t > 0.02 and line_y < WALL_R - 1.0:
		var half: float = sqrt(maxf((WALL_R - 1.0) ** 2 - line_y * line_y, 0.0))
		draw_colored_polygon(_pool(line_y, half), POOL)
		draw_rect(Rect2(Vector2(-half + 2.0, line_y).floor(), Vector2(maxf(half * 2.0 - 4.0, 0.0), 1)), Color(FOAM, 0.8))
	# Ripples drifting round the pan.
	for i: int in 6:
		var a: float = _time * 0.8 + i * TAU / 6.0
		var r: float = 12.0 + 18.0 * fmod(i * 0.37 + _time * 0.1, 1.0)
		var p: Vector2 = Vector2.from_angle(a) * r
		if t < 0.1 or p.y < line_y:
			draw_rect(Rect2(p.floor(), Vector2(3, 1)), Color(FOAM, 0.35))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## The muddy heap of dirt, shrinking toward the middle as it washes out
## and slumping toward the far side as you tip. Its edge is ragged.
func _draw_dirt(slide: float) -> void:
	if gravel <= 0.0:
		return
	var r: float = lerpf(DIRT_MIN_R, DIRT_FULL_R, sqrt(gravel))
	var center := Vector2(0, 3.0 - slide * 0.8)
	draw_circle(center, r, DIRT_DARK)
	draw_circle(center + Vector2(-1, -1), r - 2.0, DIRT)
	# Ragged edge: dirt clumps just past the rim of the heap.
	for i: int in 28:
		var a: float = i * TAU / 28.0 + sin(i * 7.3) * 0.2
		var reach: float = r + 0.5 + fmod(i * 1.7, 2.5)
		var p: Vector2 = center + Vector2.from_angle(a) * reach
		if p.length() < WALL_R - 2.0:
			draw_rect(Rect2(p.floor(), Vector2(2, 1)), DIRT_DARK)


## The water pooled on the far side: the pan's edge from where the surface
## meets it on the left, over the far rim, round to the right.
func _pool(line_y: float, half: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var start: float = atan2(line_y, -half)
	var end: float = atan2(line_y, half)
	if end < start:
		end += TAU
	var steps: int = 24
	for i: int in steps + 1:
		out.append(Vector2.from_angle(start + (end - start) * i / steps) * (WALL_R - 1.0))
	return out


## Fingers curled over the rim, drawn on top of the pan.
func _draw_hands() -> void:
	for grip: Vector2 in _grips():
		var g: Vector2 = grip.floor()
		draw_rect(Rect2(g + Vector2(-5, -4), Vector2(10, 9)), OUTLINE)
		draw_rect(Rect2(g + Vector2(-4, -3), Vector2(8, 7)), SKIN)
		draw_rect(Rect2(g + Vector2(-4, 2), Vector2(8, 2)), SKIN_SHADE)
		for k: int in 3: # knuckle lines
			draw_rect(Rect2(g + Vector2(-3 + k * 3, -3), Vector2(1, 2)), SKIN_SHADE)


## The tilt gauge: green below the brass safe-line marker, red above; the
## bar shows how far the pan is tipped.
func _draw_gauge() -> void:
	var g: Rect2 = GAUGE
	draw_rect(g.grow(2), OUTLINE)
	draw_rect(g.grow(1), WOOD)
	draw_rect(g, Color8(30, 24, 20))
	var safe_y: float = floorf(g.end.y - safe_line * g.size.y)
	draw_rect(Rect2(g.position, Vector2(g.size.x, safe_y - g.position.y)), Color(DANGER, 0.45))
	draw_rect(Rect2(g.position.x, safe_y, g.size.x, g.end.y - safe_y), Color(SAFE, 0.3))
	var fill: float = floorf((0.0 if done else tilt) * g.size.y)
	var over: bool = not done and tilt > safe_line
	draw_rect(Rect2(g.position.x + 3, g.end.y - fill, g.size.x - 6, fill), DANGER.lightened(0.2) if over else SAFE.lightened(0.25))
	# Brass marker with little arrow tips either side.
	draw_rect(Rect2(g.position.x - 3, safe_y - 1, g.size.x + 6, 2), BRASS)
	draw_rect(Rect2(g.position.x - 4, safe_y - 2, 2, 4), BRASS)
	draw_rect(Rect2(g.end.x + 2, safe_y - 2, 2, 4), BRASS)

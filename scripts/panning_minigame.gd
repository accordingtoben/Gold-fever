class_name PanningMinigame
extends Control
## The panning minigame. Created by PanningSystem. This script holds the
## rules and the frame around the picture; PanScene draws the pixel-art
## close-up of the pan over the stream.
##
## Hold the tilt key (Space) to tip the pan: the further it tips, the faster
## gravel washes out. But tip past the wobbling "safe line" and gold spills
## too. Fine gold also slowly floats off the whole time, so dawdling at a
## shallow tilt costs gold as well. The pan is done when the gravel is gone;
## whatever fraction of the gold survives is what you keep.
## Numbers come from res://data/panning.json (passed in via setup()).

signal finished(recovered_fraction: float)

## The pixel-art picture is drawn this many times smaller, then scaled up.
const PIXEL_SCALE: int = 3
const WOOD: Color = Color("#2a1c14")
const WOOD_BORDER: Color = Color("#8a6a3a")
const TEXT: Color = Color("#f6e6c2")
const GOLD_TEXT: Color = Color("#f2c75c")
const WARN: Color = Color("#ff7a5c")
const HINT: Color = Color("#c8b48c")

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

## How long the pan has sat level (for the "tip it" hint).
var _idle: float = 0.0
var _pan_texture: Texture2D
var _ratings: Array = []

var _scene: PanScene
var _status: Label
var _gravel_label: Label
var _result: VBoxContainer
var _result_grams: Label
var _result_note: Label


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
	_ratings = data.get("ratings", [])
	var sprite: String = str(data.get("pan_sprite", ""))
	if sprite != "" and ResourceLoader.exists(sprite):
		_pan_texture = load(sprite)


func _ready() -> void:
	# Anchors AND offsets: anchors alone leave the size at 0x0, which
	# centres everything on the top-left corner.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_time = rng.randf() * 10.0 # so the wobble doesn't start the same every pan
	_safe_line = _safe_base
	_build()
	_sync_scene()
	_update_labels(false)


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

	_idle = 0.0 if _tilt > 0.05 else _idle + delta
	_update_labels(spill > 0.0)
	if _gravel <= 0.0:
		_done = true
		_result_timer = _result_seconds
		_show_result()
	_sync_scene()


# --- Looks ---

## A dark wooden frame: a title, the pixel-art scene (with the result
## laid over it at the end), and a line of hints and gravel left below.
func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = WOOD
	style.border_color = WOOD_BORDER
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	frame.add_theme_stylebox_override("panel", style)
	center.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	frame.add_child(box)

	var title: Label = _label(box, "PANNING", 22, GOLD_TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var help: Label = _label(box, "Hold SPACE to tip the pan and wash out the gravel. Keep the gauge below the brass line, or gold spills over the rim!", 14, TEXT)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = PanScene.ART_SIZE.x * PIXEL_SCALE

	# The picture: drawn small in a SubViewport and scaled up with crisp pixels.
	var holder := Control.new()
	holder.custom_minimum_size = PanScene.ART_SIZE * PIXEL_SCALE
	box.add_child(holder)
	var view_box := SubViewportContainer.new()
	view_box.stretch = true
	view_box.stretch_shrink = PIXEL_SCALE
	view_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(view_box)
	var view := SubViewport.new()
	view.size = Vector2i(PanScene.ART_SIZE)
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	view.snap_2d_transforms_to_pixel = true
	view_box.add_child(view)
	_scene = PanScene.new()
	_scene.pan_texture = _pan_texture
	view.add_child(_scene)

	# The result, over the picture once the gravel is gone.
	_result = VBoxContainer.new()
	_result.visible = false
	_result.alignment = BoxContainer.ALIGNMENT_END
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.offset_bottom = -14
	holder.add_child(_result)
	_result_grams = _label(_result, "", 26, GOLD_TEXT)
	_result_note = _label(_result, "", 16, TEXT)
	for label: Label in [_result_grams, _result_note]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.04))
		label.add_theme_constant_override("outline_size", 8)

	var footer := HBoxContainer.new()
	box.add_child(footer)
	_status = _label(footer, "", 15, HINT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gravel_label = _label(footer, "", 15, TEXT)


## Hands the numbers to the picture.
func _sync_scene() -> void:
	_scene.tilt = _tilt
	_scene.gravel = _gravel
	_scene.gold = _gold
	_scene.safe_line = _safe_line
	_scene.done = _done


## The hint under the picture follows what you're doing.
func _update_labels(spilling: bool) -> void:
	_gravel_label.text = "Gravel left: %d%%" % ceili(_gravel * 100.0)
	_status.remove_theme_color_override("font_color")
	if spilling:
		_status.text = "Too steep! Gold is going over the rim!"
		_status.add_theme_color_override("font_color", WARN)
	elif _idle > 1.5:
		_status.text = "Tip the pan (SPACE): fine gold floats off while you wait."
		_status.add_theme_color_override("font_color", HINT)
	elif _tilt > 0.05:
		_status.text = "Washing the gravel out..."
		_status.add_theme_color_override("font_color", TEXT)
	else:
		_status.text = "Swirl and tip, a little at a time."
		_status.add_theme_color_override("font_color", HINT)


func _show_result() -> void:
	_result.visible = true
	_result_grams.text = "%.2f g of gold" % (_bucket_grams * _gold)
	var note: String = ""
	for rating: Variant in _ratings:
		if _gold >= float(rating["min"]):
			note = str(rating["text"])
			break
	_result_note.text = "Kept %d%% of the gold in the pan.  %s" % [roundi(_gold * 100.0), note]
	_status.text = "Panned out!"
	_status.add_theme_color_override("font_color", GOLD_TEXT)
	_gravel_label.text = "Gravel left: 0%"


func _label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

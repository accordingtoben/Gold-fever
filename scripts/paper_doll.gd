extends CanvasLayer
## The character screen: press C to open or close it (Esc closes it too).
## A big picture of the miner with equipment slots around him, and a pack
## row below showing what he's carrying. Hover a slot to see what's in it.
## Empty slots show a faint picture of what could go there; Hat, Coat and
## Boots are ready for gear that doesn't exist yet.
##
## Everything is laid out from res://data/paper_doll.json: each slot takes
## tools of the listed kinds (see data/tools.json). To add a slot, add an
## entry there; to add a tool, give it a kind and an icon named after its id
## in assets/sprites/items/ (see generate_items.py). A tool whose kind has no
## slot still shows up, in an "Other gear" row.
## The game clock stops while the screen is open, like in the shops.

const DATA_PATH: String = "res://data/paper_doll.json"
const ICON_DIR: String = "res://assets/sprites/items/"
const MINER_SHEET: String = "res://assets/sprites/miner.png"
## The miner facing the camera, standing (see generate_miner.py).
const MINER_FRAME: Rect2 = Rect2(0, 0, 16, 20)
const DOLL_SCALE: float = 8.0
## Slot frames and icons are pixel art drawn at 3x.
const PIXEL_SCALE: float = 3.0
const SLOT_PX: float = 20.0
const ICON_PX: float = 16.0

const PARCHMENT: Color = Color("#e2d0a6")
const INK: Color = Color("#3b2a1c")
const INK_SOFT: Color = Color("#6b5640")
const BORDER: Color = Color("#5a3e26")

var _data: Dictionary = {}
var _root: Control
var _modal_open: bool = false
var _digging: bool = false


func _ready() -> void:
	layer = 7 # above the HUD and the tutorial
	_data = DataLoader.load_json(DATA_PATH)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)
	EventBus.dig_started.connect(func(_s: float) -> void: _digging = true)
	EventBus.dug.connect(func(_c: Vector2i) -> void: _digging = false)
	EventBus.dig_cancelled.connect(func() -> void: _digging = false)
	EventBus.ditch_dug.connect(func(_c: Vector2i, _d: bool) -> void: _digging = false)
	EventBus.coyote_sunk.connect(func(_c: Vector2i) -> void: _digging = false)
	EventBus.coyote_filled.connect(func(_c: Vector2i) -> void: _digging = false)


func _unhandled_input(event: InputEvent) -> void:
	if _root != null:
		if event.is_action_pressed("character") or event.is_action_pressed("ui_cancel"):
			_close()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("character") and not _modal_open and not _digging:
		_open()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _root != null


func _open() -> void:
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	_build()


func _close() -> void:
	_root.queue_free()
	_root = null
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()


# --- Layout ---

func _build() -> void:
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0, 0, 0, 0.45) # dim the game behind
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PARCHMENT
	style.border_color = BORDER
	style.set_border_width_all(4)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	panel.add_child(page)
	_text(page, "PROSPECTOR", 22, HORIZONTAL_ALIGNMENT_CENTER)

	# Which owned tool goes in which slot; the rest are "other gear".
	var by_slot: Dictionary = {}
	var leftovers: Array[String] = []
	for tool_id: String in Inventory.get_tools():
		var slot_id: String = _slot_for(str(ToolCatalog.get_info(tool_id).get("kind", "")))
		if slot_id == "" or by_slot.has(slot_id):
			leftovers.append(tool_id)
		else:
			by_slot[slot_id] = tool_id

	# Slots either side of the big miner; "bottom" slots sit under him.
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 18)
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(middle)
	middle.add_child(_slot_column("left", by_slot))
	var centre := VBoxContainer.new()
	centre.add_theme_constant_override("separation", 12)
	centre.alignment = BoxContainer.ALIGNMENT_CENTER
	centre.add_child(_doll())
	# Slots under him, wrapped into rows of bottom_slots_per_row.
	var per_row: int = int(_data.get("bottom_slots_per_row", 6))
	var bottom := VBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	var row: HBoxContainer = null
	for slot: Dictionary in _data["slots"]:
		if slot["side"] == "bottom":
			if row == null or row.get_child_count() >= per_row:
				row = _row()
				bottom.add_child(row)
			row.add_child(_equipment_slot(slot, by_slot.get(slot["id"], "")))
	centre.add_child(bottom)
	middle.add_child(centre)
	middle.add_child(_slot_column("right", by_slot))

	if not leftovers.is_empty():
		_text(page, "Other gear", 14, HORIZONTAL_ALIGNMENT_LEFT)
		var other := _row()
		for tool_id: String in leftovers:
			other.add_child(_slot_widget(tool_id, ToolCatalog.display_name(tool_id), 1.0,
				ToolCatalog.display_name(tool_id) + "\n" + str(ToolCatalog.get_info(tool_id).get("description", ""))))
		page.add_child(other)

	page.add_child(_divider())
	_text(page, "Pack", 16, HORIZONTAL_ALIGNMENT_LEFT)
	var pack := _row()
	for item: Dictionary in _data["pack"]:
		var value: Array = _pack_value(str(item["id"]))
		pack.add_child(_slot_widget(str(item["icon"]), str(item["label"]), 1.0, value[1], str(value[0])))
	page.add_child(pack)

	_text(page, "[C] or [Esc] to close", 12, HORIZONTAL_ALIGNMENT_CENTER, INK_SOFT)
	_fit_to_screen.call_deferred(center, panel)


## Shrinks the page (never grows it) so all of it fits in the window, however
## much gear you own or however small the window is. Waits a frame for the
## layout, then scales the full-screen centring box around the middle of the
## screen (a container would undo a scale set on the page itself).
func _fit_to_screen(center: Control, panel: Control) -> void:
	if not is_instance_valid(panel):
		return
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var room: Vector2 = screen - Vector2.ONE * 2.0 * float(_data["screen_margin"])
	var needed: Vector2 = panel.get_combined_minimum_size()
	var fit: float = minf(1.0, minf(room.x / needed.x, room.y / needed.y))
	# The box grows to the page's size if the page is bigger than the
	# screen, so centre the box on the screen, then shrink it in place.
	center.position = (screen - center.size) / 2.0
	center.pivot_offset = center.size / 2.0
	center.scale = Vector2(fit, fit)


func _slot_for(kind: String) -> String:
	for slot: Dictionary in _data["slots"]:
		if kind in (slot["kinds"] as Array):
			return str(slot["id"])
	return ""


func _slot_column(side: String, by_slot: Dictionary) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	for slot: Dictionary in _data["slots"]:
		if slot["side"] == side:
			column.add_child(_equipment_slot(slot, by_slot.get(slot["id"], "")))
	return column


## A slot from paper_doll.json, holding `tool_id` or empty ("").
func _equipment_slot(slot: Dictionary, tool_id: String) -> Control:
	if tool_id == "":
		return _slot_widget(str(slot["placeholder"]), str(slot["label"]),
			float(_data["placeholder_alpha"]), "%s: empty" % slot["label"])
	var info: Dictionary = ToolCatalog.get_info(tool_id)
	return _slot_widget(tool_id, str(slot["label"]), 1.0,
		"%s\n%s" % [info.get("name", tool_id), info.get("description", "")])


## Frame + icon, a caption underneath, an optional count in the corner,
## and a tooltip.
func _slot_widget(icon_name: String, caption: String, icon_alpha: float, tooltip: String, count: String = "") -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.tooltip_text = tooltip
	box.mouse_filter = Control.MOUSE_FILTER_STOP

	var frame := TextureRect.new()
	frame.texture = load(ICON_DIR + "slot.png")
	frame.custom_minimum_size = Vector2(SLOT_PX, SLOT_PX) * PIXEL_SCALE
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(frame)

	var icon := TextureRect.new()
	icon.texture = _icon(icon_name)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.modulate.a = icon_alpha
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset: float = (SLOT_PX - ICON_PX) / 2.0 * PIXEL_SCALE
	icon.position = Vector2(inset, inset)
	icon.size = Vector2(ICON_PX, ICON_PX) * PIXEL_SCALE
	frame.add_child(icon)

	if count != "":
		var badge := Label.new()
		badge.text = count
		badge.add_theme_font_size_override("font_size", 12)
		badge.add_theme_color_override("font_color", Color.WHITE)
		badge.add_theme_color_override("font_outline_color", Color.BLACK)
		badge.add_theme_constant_override("outline_size", 4)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		badge.offset_right = -4
		badge.offset_bottom = -2
		frame.add_child(badge)

	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", INK if icon_alpha >= 1.0 else INK_SOFT)
	label.custom_minimum_size = Vector2(SLOT_PX * PIXEL_SCALE + 12, 0)
	box.add_child(label)
	return box


func _doll() -> Control:
	var atlas := AtlasTexture.new()
	atlas.atlas = load(MINER_SHEET)
	atlas.region = MINER_FRAME
	var doll := TextureRect.new()
	doll.texture = atlas
	doll.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	doll.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	doll.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	doll.custom_minimum_size = MINER_FRAME.size * DOLL_SCALE
	doll.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return doll


## [count text, tooltip] for a pack entry.
func _pack_value(id: String) -> Array:
	match id:
		"gold":
			return ["%.2f g" % Inventory.gold_grams, "Gold: %.2f g\nSell it at the assay office." % Inventory.gold_grams]
		"paydirt":
			return ["%d/%d" % [Inventory.get_paydirt_count(), Inventory.paydirt_capacity],
				"Paydirt: %d of %d buckets\nClassify (F) or pan (Q) it at the river." % [Inventory.get_paydirt_count(), Inventory.paydirt_capacity]]
		"pan_loads":
			return [str(Inventory.get_pan_load_count()), "Pan loads: %d\nPan them at the river (Q)." % Inventory.get_pan_load_count()]
		"concentrate":
			return [str(Inventory.get_concentrate_count()), "Concentrate: %d\nFrom the sluice box. Quick to pan out (Q)." % Inventory.get_concentrate_count()]
		"food":
			return ["%d+%d" % [Health.rations, Health.fresh],
				"Food: %d days of rations, %d of fresh food\nYou eat one meal every morning. Buy more at the general store." % [Health.rations, Health.fresh]]
		"cash":
			return ["$%d" % GameState.money, "Cash: $%d" % GameState.money]
	return ["", id]


func _icon(icon_name: String) -> Texture2D:
	var path: String = ICON_DIR + icon_name + ".png"
	if ResourceLoader.exists(path):
		return load(path)
	push_warning("Paper doll: no icon at %s (add one in generate_items.py)" % path)
	return null


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	return row


func _divider() -> HSeparator:
	var line := HSeparator.new()
	var style := StyleBoxLine.new()
	style.color = BORDER
	style.thickness = 2
	line.add_theme_stylebox_override("separator", style)
	return line


func _text(parent: Container, text: String, size: int, align: HorizontalAlignment, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

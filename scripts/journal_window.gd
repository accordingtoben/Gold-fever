extends CanvasLayer
## The journal: press J to open or close it (Esc closes it too). An open
## book with one day per spread:
##   left page   - the day's numbers (gold found, spots tested, buckets
##                 dug...), grouped as in data/journal.json; rows that are
##                 zero are left out unless marked "always".
##   right page  - what happened, with times, then your own notes for that
##                 day (type anything: "rich spot by the big bend"), then
##                 where you slept.
## The buttons along the top (or the Left / Right arrow keys) turn the
## pages; "Totals" shows every day added up and your best day.
## The game clock stops while the journal is open, like in the shops.
## The numbers come from the Journal autoload.

const PARCHMENT: Color = Color("#e2d0a6")
const PAGE: Color = Color("#ead9b1")
const INK: Color = Color("#3b2a1c")
const INK_SOFT: Color = Color("#6b5640")
const RED_INK: Color = Color("#8a2a1c")
const BORDER: Color = Color("#5a3e26")
const PAGE_SIZE: Vector2 = Vector2(400, 430)

var _root: Control
var _modal_open: bool = false
var _digging: bool = false
## Which day is showing (index into Journal.get_days()), or -1 for Totals.
var _index: int = 0
var _left: VBoxContainer
var _right: VBoxContainer
var _heading: Label
var _prev: Button
var _next: Button
var _totals: Button
var _notes: TextEdit


func _ready() -> void:
	layer = 7 # like the character screen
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
		if event.is_action_pressed("journal") or event.is_action_pressed("ui_cancel"):
			_close()
		elif event.is_action_pressed("ui_left"):
			_turn(-1)
		elif event.is_action_pressed("ui_right"):
			_turn(1)
		else:
			return
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal") and not _modal_open and not _digging:
		_open()
		get_viewport().set_input_as_handled()


func _open() -> void:
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	_build()
	_index = Journal.get_days().size() - 1 # today
	_show()


func _close() -> void:
	_save_notes()
	_root.queue_free()
	_root = null
	_notes = null
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()


## Back (-1) or forward (+1) a day. Forward from today goes to Totals.
func _turn(step: int) -> void:
	var last: int = Journal.get_days().size() - 1
	var target: int = (last + 1 if _index < 0 else _index) + step
	_save_notes()
	_index = -1 if target > last else clampi(target, 0, last)
	_show()


# --- Layout ---

func _build() -> void:
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0, 0, 0, 0.45) # dim the game behind
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var book := PanelContainer.new()
	book.add_theme_stylebox_override("panel", _style(PARCHMENT, BORDER, 4, 12))
	center.add_child(book)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	book.add_child(box)

	# Along the top: turn back, which day, turn forward, totals.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	box.add_child(bar)
	_prev = _button(bar, "< Earlier", _turn.bind(-1))
	_heading = _label(bar, "", 22)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next = _button(bar, "Later >", _turn.bind(1))
	_totals = _button(bar, "Totals", func() -> void:
		_save_notes()
		_index = -1
		_show())
	_button(bar, "Close (J)", _close)

	# The two pages.
	var pages := HBoxContainer.new()
	pages.add_theme_constant_override("separation", 10)
	box.add_child(pages)
	_left = _page(pages)
	_right = _page(pages)


func _page(parent: Control) -> VBoxContainer:
	var page := PanelContainer.new()
	page.add_theme_stylebox_override("panel", _style(PAGE, Color(BORDER, 0.5), 1, 10))
	page.custom_minimum_size = PAGE_SIZE
	parent.add_child(page)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


## Fills both pages for the day (or totals) that's showing.
func _show() -> void:
	for page: VBoxContainer in [_left, _right]:
		for child: Node in page.get_children():
			page.remove_child(child)
			child.queue_free()
	_notes = null
	var days: Array[Dictionary] = Journal.get_days()
	_prev.disabled = _index == 0
	_next.disabled = _index < 0
	_totals.disabled = _index < 0
	if _index < 0:
		_show_totals(days)
	else:
		_show_day(days[_index], _index == days.size() - 1)


func _show_day(entry: Dictionary, is_today: bool) -> void:
	_heading.text = "Day %d%s" % [entry["day"], "  (today)" if is_today else ""]
	_label(_left, "Gold was $%.2f a gram." % float(entry["gold_price"]), 14, INK_SOFT)
	_stats(_left, entry["stats"])

	_label(_right, "WHAT HAPPENED", 15, RED_INK)
	var entries: Array = entry["entries"]
	if entries.is_empty():
		_label(_right, "Nothing worth writing down yet.", 14, INK_SOFT)
	for line: Dictionary in entries:
		_label(_right, "%s  %s" % [_clock(float(line["hour"])), line["text"]], 14)
	var slept: String = Journal.slept_text(str(entry["slept"]))
	if not is_today and slept != "":
		_label(_right, slept, 14, INK_SOFT)

	_right.add_child(HSeparator.new())
	_label(_right, "YOUR NOTES", 15, RED_INK)
	_notes = TextEdit.new()
	_notes.text = str(entry["notes"])
	_notes.placeholder_text = "Write anything here: where the good ground was, what to buy next..."
	_notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_notes.custom_minimum_size = Vector2(0, 110)
	_notes.add_theme_color_override("font_color", INK)
	_notes.add_theme_color_override("font_placeholder_color", Color(INK_SOFT, 0.7))
	_notes.add_theme_color_override("caret_color", INK)
	_notes.add_theme_font_size_override("font_size", 14)
	_notes.add_theme_stylebox_override("normal", _style(Color(1, 1, 1, 0.35), Color(BORDER, 0.4), 1, 6))
	_notes.add_theme_stylebox_override("focus", _style(Color(1, 1, 1, 0.5), BORDER, 1, 6))
	_notes.set_meta("day", int(entry["day"]))
	_right.add_child(_notes)


func _show_totals(days: Array[Dictionary]) -> void:
	_heading.text = "Totals: %d day%s" % [days.size(), "" if days.size() == 1 else "s"]
	_label(_left, "Every day added up.", 14, INK_SOFT)
	_stats(_left, Journal.get_totals())

	_label(_right, "RECORDS", 15, RED_INK)
	var best: Dictionary = Journal.get_best_day()
	if best.is_empty():
		_label(_right, "No gold found yet. Keep at it!", 14, INK_SOFT)
	else:
		_label(_right, "Best day: Day %d, %.2f g of gold." % [best["day"], best["grams"]], 14)
	var totals: Dictionary = Journal.get_totals()
	if float(totals.get("best_pan", 0.0)) > 0.0:
		_label(_right, "Best single pan: %.2f g." % float(totals["best_pan"]), 14)
	var rank: int = int(totals.get("best_sample", 0.0))
	if rank > 0:
		_label(_right, "Best soil sample: %s." % Journal.sample_name(rank), 14)
	var found: float = float(totals.get("gold_found", 0.0))
	if found > 0.0 and days.size() > 0:
		_label(_right, "Average: %.2f g of gold a day." % (found / days.size()), 14)
	var yards: float = float(totals.get("yards_walked", 0.0))
	if yards > 0.0:
		_label(_right, "You've walked %s." % _distance(yards), 14)


## One block per section in data/journal.json, skipping rows that are zero
## (unless the row is marked "always") and sections left empty.
func _stats(page: VBoxContainer, stats: Dictionary) -> void:
	for section: Dictionary in Journal.get_sections():
		var rows: Array[Array] = []
		for row: Dictionary in section["rows"]:
			var value: float = float(stats.get(str(row["key"]), 0.0))
			if value == 0.0 and not bool(row.get("always", false)):
				continue
			rows.append([str(row["label"]), _format(value, str(row["format"]))])
		if rows.is_empty():
			continue
		_label(page, str(section["title"]).to_upper(), 15, RED_INK)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 0)
		page.add_child(grid)
		for pair: Array in rows:
			var name: Label = _label(grid, pair[0], 14)
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var value_label: Label = _label(grid, pair[1], 14)
			value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var gap := Control.new()
		gap.custom_minimum_size.y = 4
		page.add_child(gap)


func _format(value: float, format: String) -> String:
	match format:
		"grams":
			return "%.2f g" % value
		"money":
			return "$%d" % roundi(value)
		"distance":
			return _distance(value)
		"sample":
			return Journal.sample_name(int(value))
	return str(roundi(value))


## Yards, or miles once it's far enough.
func _distance(yards: float) -> String:
	if yards >= 1760.0:
		return "%.1f miles" % (yards / 1760.0)
	return "%d yards" % roundi(yards)


func _clock(hour: float) -> String:
	var minutes: int = floori(hour * 60.0)
	return "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]


func _save_notes() -> void:
	if _notes != null:
		Journal.set_notes(int(_notes.get_meta("day")), _notes.text)


# --- Small helpers ---

func _label(parent: Control, text: String, size: int, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if parent is VBoxContainer else TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE # keep arrow keys for turning pages
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _style(fill: Color, border: Color, width: int, margin: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(margin)
	return style

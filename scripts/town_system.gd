extends CanvasLayer
## The town's two buildings. Press interact (E) next to one to open its
## window (built in code; Esc or Leave closes it):
##   Assay office: sell all carried gold at today's price, minus the fee.
##   General store: buy tool upgrades (data/tools.json), or rest until
##   tomorrow (restores stamina; costs lodging, or free in the stable if
##   broke). Resting autosaves.
## Prices and fees live in res://data/economy.json and res://data/tools.json.

const PANEL_WIDTH: float = 420.0

var _map: WorldMap
## Which window is open ("assay", "store"), or "" if none.
var _open_id: String = ""
var _root: Control


func _ready() -> void:
	layer = 5 # above the HUD, below the panning minigame
	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.interact_requested.connect(_on_interact_requested)


func _unhandled_input(event: InputEvent) -> void:
	if _open_id != "" and event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _on_interact_requested(world_position: Vector2) -> void:
	if _map == null or _open_id != "":
		return
	var building: String = _map.get_building_near(_map.world_to_cell(world_position))
	if building == "":
		if _map.get_object_near(_map.world_to_cell(world_position)) == "":
			EventBus.message.emit("Nothing to interact with here.")
		return # (the camp handles the tent)
	_open_id = building
	EventBus.modal_opened.emit()
	EventBus.clock_paused.emit(true)
	_rebuild()


func _close() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
	_open_id = ""
	EventBus.clock_paused.emit(false)
	EventBus.modal_closed.emit()


## (Re)draws the open window from current state; called after every purchase.
func _rebuild() -> void:
	if _root != null:
		_root.queue_free()
	_root = CenterContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_root.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	match _open_id:
		"assay":
			_build_assay(box)
		"store":
			_build_store(box)

	box.add_child(HSeparator.new())
	var leave: Button = _button(box, "Leave (Esc)", _close)
	leave.grab_focus.call_deferred()


# --- Assay office ---

func _build_assay(box: VBoxContainer) -> void:
	_label(box, "ASSAY OFFICE", 20)
	_label(box, "Today's price: $%.2f per gram" % GameState.gold_price)
	_label(box, "Assay fee: %d%%" % roundi(_fee_percent()))
	var grams: float = Inventory.gold_grams
	var payout: int = _payout(grams)
	_label(box, "You carry %.2f g of gold, worth $%d after the fee." % [grams, payout])
	var sell: Button = _button(box, "Sell all gold for $%d" % payout, _sell_all)
	sell.disabled = payout < 1


func _fee_percent() -> float:
	return float(GameState.economy["assay_fee_percent"])


func _payout(grams: float) -> int:
	return floori(grams * GameState.gold_price * (1.0 - _fee_percent() / 100.0))


func _sell_all() -> void:
	var grams: float = Inventory.gold_grams
	var payout: int = _payout(grams)
	if payout < 1 or not Inventory.remove_gold(grams):
		return
	GameState.add_money(payout)
	EventBus.gold_sold.emit(grams, payout)
	EventBus.message.emit("Sold %.2f g of gold for $%d." % [grams, payout])
	_rebuild()


# --- General store ---

func _build_store(box: VBoxContainer) -> void:
	_label(box, "GENERAL STORE", 20)
	_label(box, "You have $%d." % GameState.money)

	var items: Array[String] = ToolCatalog.shop_items(Inventory.get_tools())
	if items.is_empty():
		_label(box, "Nothing left to buy: you own every upgrade.")
	for tool_id: String in items:
		var price: int = ToolCatalog.price(tool_id)
		var info: Dictionary = ToolCatalog.get_info(tool_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var text: Label = _label(row, "%s  ($%d)\n%s" % [info["name"], price, info["description"]])
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var buy: Button = _button(row, "Buy", _buy.bind(tool_id))
		buy.disabled = GameState.money < price
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	box.add_child(HSeparator.new())
	var cost: int = int(GameState.economy["lodging_cost"])
	if GameState.money >= cost:
		_button(box, "Rest at the boarding house until morning ($%d)" % cost, _rest.bind(cost))
	else:
		_button(box, "Sleep in the stable until morning (free)", _rest.bind(0))


func _buy(tool_id: String) -> void:
	if not GameState.spend_money(ToolCatalog.price(tool_id)):
		EventBus.message.emit("You can't afford that.")
		return
	var replaces: String = str(ToolCatalog.get_info(tool_id).get("replaces", ""))
	if replaces != "":
		Inventory.remove_tool(replaces)
	Inventory.add_tool(tool_id)
	EventBus.tool_bought.emit(tool_id)
	EventBus.message.emit("You bought: %s." % ToolCatalog.display_name(tool_id))
	_rebuild()


func _rest(cost: int) -> void:
	if cost > 0 and not GameState.spend_money(cost):
		return
	GameState.advance_day()
	_close()
	EventBus.rested.emit()
	EventBus.save_requested.emit()
	EventBus.message.emit("You wake rested. Day %d, gold at $%.2f/g. (Saved.)" % [GameState.day, GameState.gold_price])


# --- UI helpers ---

func _label(parent: Container, text: String, font_size: int = 14) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(PANEL_WIDTH - 120.0, 0) if parent is HBoxContainer else Vector2(PANEL_WIDTH - 28.0, 0)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Container, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(on_press)
	parent.add_child(button)
	return button

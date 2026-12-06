extends CanvasLayer
## The town's two buildings. Press interact (E) next to one to open its
## window (built in code; Esc or Leave closes it):
##   Assay office: sell all carried gold at today's price, minus the fee
##   (each sale counts toward the next town tier), and see the town's
##   progress: the three gates for the next tier and the Town Fund, which
##   you can invest in.
##   General store: buy tool upgrades (data/tools.json) the town's tier
##   stocks, at prices scaled by the tier (TownTier), or rest until
##   tomorrow (restores stamina; costs lodging, or free in the stable if
##   broke). Resting autosaves.
## Prices and fees live in res://data/economy.json and res://data/tools.json.

const PANEL_WIDTH: float = 480.0
## The store shows this many goods at once and scrolls the rest.
const STORE_ROWS_VISIBLE: int = 4
const STORE_ROW_HEIGHT: float = 76.0
## Store item pictures: the same 16x16 icons as the character screen
## (assets/sprites/items/<tool id>.png) in a 20x20 frame, drawn at 2x.
const ICON_DIR: String = "res://assets/sprites/items/"
const ICON_SCALE: float = 2.0
const ICON_FRAME_PX: float = 20.0
const ICON_PX: float = 16.0

var _map: WorldMap
## Which window is open ("assay", "store"), or "" if none.
var _open_id: String = ""
var _root: Control


func _ready() -> void:
	layer = 5 # above the HUD, below the panning minigame
	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.tier_changed.connect(_on_tier_changed)
	EventBus.milestone_completed.connect(_on_milestone_completed)


func _on_tier_changed(new_tier: int, tier_name: String) -> void:
	var year: int = int(TownTier.get_tier_data(new_tier).get("year", 0))
	EventBus.message.emit("The town has grown into %s (%d)! New goods at the store." % [tier_name, year])


func _on_milestone_completed(milestone_id: String) -> void:
	var info: Dictionary = TownTier.get_milestone(milestone_id)
	EventBus.message.emit("Milestone: %s." % str(info.get("description", milestone_id)))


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
	box.add_child(HSeparator.new())
	_build_town_progress(box)


## The town's tier and what it needs to grow, plus the Town Fund buttons.
func _build_town_progress(box: VBoxContainer) -> void:
	_label(box, "THE TOWN: %s (tier %d)" % [TownTier.get_tier_name(), TownTier.current_tier], 16)
	_label(box, "Store prices: x%.2f" % TownTier.get_price_multiplier())
	var progress: Dictionary = TownTier.get_progress()
	if progress.is_empty():
		_label(box, "The town is fully grown.")
		return
	var gold: Dictionary = progress["gold"]
	var fund: Dictionary = progress["fund"]
	var milestone: Dictionary = progress["milestone"]
	_label(box, "To grow into %s:" % progress["next_name"])
	_label(box, "%s Gold sold here: $%d of $%d" % [_tick(gold["met"]), gold["have"], gold["need"]])
	var project: Dictionary = progress["fund_project"] if progress["fund_project"] is Dictionary else {}
	_label(box, "%s Town Fund (%s): $%d of $%d" % [_tick(fund["met"]), str(project.get("name", "town project")), fund["have"], fund["need"]])
	if milestone["id"] != null:
		var info: Dictionary = TownTier.get_milestone(str(milestone["id"]))
		_label(box, "%s %s" % [_tick(milestone["met"]), str(info.get("description", milestone["id"]))])
	if fund["met"]:
		return
	if project.has("description"):
		_label(box, str(project["description"]))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var still_needed: int = int(fund["need"]) - int(fund["have"])
	for step: Variant in GameState.economy["town_fund_investments"]:
		var amount: int = mini(int(step), still_needed)
		var invest: Button = _button(row, "Invest $%d" % amount, _invest.bind(amount))
		invest.disabled = GameState.money < amount


func _tick(met: bool) -> String:
	return "[x]" if met else "[ ]"


## The shop takes the money; TownTier only records it.
func _invest(amount: int) -> void:
	if amount <= 0 or not GameState.spend_money(amount):
		EventBus.message.emit("You can't afford that.")
		return
	TownTier.add_to_fund(amount)
	EventBus.message.emit("You put $%d into the Town Fund." % amount)
	_rebuild()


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
	TownTier.register_sale(payout) # after the message, so a "town has grown" note shows
	_rebuild()


# --- General store ---

func _build_store(box: VBoxContainer) -> void:
	_label(box, "GENERAL STORE", 20)
	_label(box, "%s prices (x%.2f). You have $%d." % [TownTier.get_tier_name(), TownTier.get_price_multiplier(), GameState.money])

	var items: Array[String] = ToolCatalog.shop_items(Inventory.get_tools())
	var provisions: Array = Health.get_provisions()
	# The goods scroll, so a big store still fits on screen.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, mini(items.size() + provisions.size(), STORE_ROWS_VISIBLE) * STORE_ROW_HEIGHT)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	# Food first: you need it every day (see Health).
	for food: Dictionary in provisions:
		_provision_row(list, food)
	for tool_id: String in items:
		var price: int = ToolCatalog.store_price(tool_id)
		var info: Dictionary = ToolCatalog.get_info(tool_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		list.add_child(row)
		row.add_child(_item_picture(tool_id))
		var text: Label = _label(row, "%s  (Tier %d)  $%d\n%s" % [info["name"], ToolCatalog.tier(tool_id), price, info["description"]])
		text.custom_minimum_size.x -= ICON_FRAME_PX * ICON_SCALE + 10.0
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var buy: Button = _button(row, "Buy", _buy.bind(tool_id))
		buy.disabled = GameState.money < price
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	if items.is_empty():
		_label(box, "No new tools for now. The town will stock more as it grows.")
	box.add_child(HSeparator.new())
	var cost: int = int(GameState.economy["lodging_cost"])
	if GameState.money >= cost:
		_button(box, "Rest at the boarding house until morning ($%d)" % cost, _rest.bind(cost))
	else:
		_button(box, "Sleep in the stable until morning (free)", _rest.bind(0))
	# Hear the store keeper's introduction again (IntroWindow).
	_button(box, "Chat with the store keeper", func() -> void:
		_close()
		EventBus.intro_requested.emit())


## A row for a kind of food (data/health.json "provisions").
func _provision_row(list: VBoxContainer, food: Dictionary) -> void:
	var price: int = TownTier.get_price(int(food["price"]))
	var ration_days: int = int(food["rations"])
	var fresh_days: int = int(food["fresh"])
	var have: String = "You have %d day%s of rations." % [Health.rations, "" if Health.rations == 1 else "s"]
	if fresh_days > 0:
		have = "You have %d day%s of fresh food." % [Health.fresh, "" if Health.fresh == 1 else "s"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	list.add_child(row)
	row.add_child(_item_picture(str(food["icon"])))
	var text: Label = _label(row, "%s  $%d\n%s %s" % [food["name"], price, food["description"], have])
	text.custom_minimum_size.x -= ICON_FRAME_PX * ICON_SCALE + 10.0
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var full: bool = Health.room_for_rations() < ration_days or Health.room_for_fresh() < fresh_days
	var buy: Button = _button(row, "Full" if full else "Buy", _buy_food.bind(food))
	buy.disabled = full or GameState.money < price
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _buy_food(food: Dictionary) -> void:
	if not GameState.spend_money(TownTier.get_price(int(food["price"]))):
		EventBus.message.emit("You can't afford that.")
		return
	Health.add_food(int(food["rations"]), int(food["fresh"]))
	EventBus.food_bought.emit(str(food["id"]))
	EventBus.message.emit("You bought: %s." % food["name"])
	_rebuild()


## An item's icon (assets/sprites/items/<icon_name>.png) in a frame,
## centred beside its row.
func _item_picture(icon_name: String) -> Control:
	var frame := TextureRect.new()
	frame.texture = load(ICON_DIR + "slot.png")
	frame.custom_minimum_size = Vector2(ICON_FRAME_PX, ICON_FRAME_PX) * ICON_SCALE
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var path: String = ICON_DIR + icon_name + ".png"
	if ResourceLoader.exists(path):
		var icon := TextureRect.new()
		icon.texture = load(path)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var inset: float = (ICON_FRAME_PX - ICON_PX) / 2.0 * ICON_SCALE
		icon.position = Vector2(inset, inset)
		icon.size = Vector2(ICON_PX, ICON_PX) * ICON_SCALE
		frame.add_child(icon)
	return frame


func _buy(tool_id: String) -> void:
	if not GameState.spend_money(ToolCatalog.store_price(tool_id)):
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
	GameState.advance_day("bed" if cost > 0 else "stable")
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

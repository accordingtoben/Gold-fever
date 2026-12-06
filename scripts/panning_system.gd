extends CanvasLayer
## Handles panning. When the player asks to pan (EventBus.pan_requested),
## checks the rules (a pan, paydirt, standing at the water's edge), takes
## the best thing carried: a concentrate pan from the sluice (SluiceSystem;
## starts with little gravel), else a classified pan load (ClassifyingSystem),
## else a raw bucket of paydirt. Then it runs the PanningMinigame on screen;
## the share of the hidden gold that survives goes to Inventory.
## Rules and base numbers live in res://data/panning.json; a better pan
## (data/tools.json) raises the safe line and cuts gold losses.
## Away from water, Q hands over to DryWashSystem if you own a blanket.

const DATA_PATH: String = "res://data/panning.json"

var _data: Dictionary = {}
var _required_kind: String = ""
var _map: WorldMap
var _active: PanningMinigame
var _bucket_grams: float = 0.0
## How much gravel a sluice concentrate pan starts with (a raw pan has 1.0).
var _concentrate_gravel: float = 1.0


func _ready() -> void:
	layer = 10 # draw above the HUD
	_data = DataLoader.load_json(DATA_PATH)
	_required_kind = str(_data["required_tool_kind"])
	_concentrate_gravel = float(DataLoader.load_json("res://data/sluice.json")["concentrate_start_gravel"])
	EventBus.map_generated.connect(func(map: WorldMap) -> void: _map = map)
	EventBus.pan_requested.connect(_on_pan_requested)


func _on_pan_requested(world_position: Vector2) -> void:
	if _map == null or _active != null:
		return
	var tools: Array[String] = Inventory.get_tools()
	if not ToolCatalog.has_kind(tools, _required_kind):
		EventBus.pan_failed.emit("You need a %s to pan." % _required_kind)
		return
	if Inventory.get_concentrate_count() == 0 and Inventory.get_pan_load_count() == 0 \
			and Inventory.get_paydirt_count() == 0:
		EventBus.pan_failed.emit("No paydirt to pan. Dig some first (Space).")
		return
	if not _map.is_near_water(_map.world_to_cell(world_position)):
		# Away from water a dry-wash blanket can winnow the dirt instead.
		if ToolCatalog.has_kind(tools, str(_data["dry_tool_kind"])):
			EventBus.dry_wash_requested.emit(world_position)
		else:
			EventBus.pan_failed.emit("Stand at the water's edge to pan (or buy a dry-wash blanket to work away from water).")
		return

	var settings: Dictionary = _with_tool_stats(tools)
	if Inventory.get_concentrate_count() > 0:
		_bucket_grams = Inventory.take_concentrate()
		settings["start_gravel"] = _concentrate_gravel
	elif Inventory.get_pan_load_count() > 0:
		_bucket_grams = Inventory.take_pan_load()
	else:
		_bucket_grams = Inventory.take_paydirt()
	_active = PanningMinigame.new()
	_active.setup(settings, _bucket_grams)
	_active.finished.connect(_on_minigame_finished)
	add_child(_active)
	EventBus.modal_opened.emit()
	EventBus.pan_started.emit()


func _on_minigame_finished(recovered_fraction: float) -> void:
	var grams: float = _bucket_grams * recovered_fraction
	Inventory.add_gold(grams)
	_active.queue_free()
	_active = null
	EventBus.panned.emit(grams, recovered_fraction)
	EventBus.modal_closed.emit()
	# Town tier milestone (threshold in data/tiers.json).
	if grams >= float(TownTier.get_milestone("show_color").get("min_grams", INF)):
		TownTier.complete_milestone("show_color")


## panning.json numbers adjusted by the owned pan's stats.
func _with_tool_stats(tools: Array[String]) -> Dictionary:
	var d: Dictionary = _data.duplicate()
	# The picture of the best pan you own (first in "pan_sprites" order).
	for entry: Variant in _data.get("pan_sprites", []):
		if Inventory.has_tool(str(entry["tool"])):
			d["pan_sprite"] = str(entry["sprite"])
			break
	d["safe_line_base"] = float(d["safe_line_base"]) + ToolCatalog.bonus(tools, "safe_line_bonus")
	d["spill_loss_per_second"] = float(d["spill_loss_per_second"]) * ToolCatalog.multiplier(tools, "spill_loss_multiplier")
	d["ambient_loss_per_second"] = float(d["ambient_loss_per_second"]) * ToolCatalog.multiplier(tools, "ambient_loss_multiplier")
	return d


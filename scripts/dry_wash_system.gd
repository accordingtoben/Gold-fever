extends Node2D
## Dry washing: winnowing dirt in a blanket where there's no water. With a
## dry-wash blanket (general store), Q away from the river comes here
## (PanningSystem sends EventBus.dry_wash_requested). The miner lays the
## blanket out and tosses the dirt into the wind for a few seconds: the
## light dirt blows off as dust and the heavy gold stays behind. It takes
## one classified pan load (or else one raw bucket), costs stamina and game
## time, and keeps only gold_kept of the gold, so panning at the river is
## still better. Concentrate from the sluice needs water and isn't used.
## Numbers live in res://data/dry_wash.json.

const DATA_PATH: String = "res://data/dry_wash.json"
const BLANKET_TEXTURE: String = "res://assets/sprites/items/dry_wash_blanket.png"
const SPRITE_SCALE: float = 1.5
## Where the blanket sits relative to the miner's position.
const BLANKET_OFFSET: Vector2 = Vector2(0, 20)
const DUST_COLOR: Color = Color(0.62, 0.5, 0.34, 0.95)

var _data: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _busy: bool = false
var _modal_open: bool = false
var _blanket: Sprite2D
var _dust: CPUParticles2D


func _ready() -> void:
	y_sort_enabled = true # so the blanket sorts in front of the miner's feet
	_data = DataLoader.load_json(DATA_PATH)
	_rng.randomize()
	_build_visuals()
	EventBus.dry_wash_requested.connect(_on_dry_wash_requested)
	EventBus.modal_opened.connect(func() -> void: _modal_open = true)
	EventBus.modal_closed.connect(func() -> void: _modal_open = false)


func _on_dry_wash_requested(world_position: Vector2) -> void:
	if _busy or _modal_open:
		return
	if not ToolCatalog.has_kind(Inventory.get_tools(), str(_data["required_tool_kind"])):
		EventBus.dry_wash_failed.emit("You need a dry-wash blanket to work away from water.")
		return
	if Inventory.get_pan_load_count() == 0 and Inventory.get_paydirt_count() == 0:
		if Inventory.get_concentrate_count() > 0:
			EventBus.dry_wash_failed.emit("Sluice concentrate needs water. Pan it at the river.")
		else:
			EventBus.dry_wash_failed.emit("No paydirt to winnow. Dig some first (Space).")
		return
	if not GameState.use_stamina(float(_data["stamina_cost"])):
		EventBus.dry_wash_failed.emit("Too tired to winnow. Rest first.")
		return
	_run(world_position)


func _run(world_position: Vector2) -> void:
	_busy = true
	var grams: float = Inventory.take_pan_load() if Inventory.get_pan_load_count() > 0 else Inventory.take_paydirt()
	var seconds: float = float(_data["seconds"])
	EventBus.modal_opened.emit() # the miner stands still while he works
	EventBus.dry_wash_started.emit(seconds, world_position)

	_blanket.position = world_position + BLANKET_OFFSET
	_blanket.visible = true
	_dust.position = world_position + BLANKET_OFFSET + Vector2(0, -14)
	_dust.emitting = true

	# Toss the blanket a few times a second until the time is up.
	var tosses: int = maxi(1, roundi(seconds * float(_data["tosses_per_second"])))
	for i: int in tosses:
		_toss()
		await get_tree().create_timer(seconds / tosses).timeout

	_dust.emitting = false
	_blanket.visible = false
	var kept: float = float(_data["gold_kept"]) * (1.0 + _rng.randf_range(-1.0, 1.0) * float(_data["gold_kept_variance"]))
	var gold: float = grams * clampf(kept, 0.0, 1.0)
	Inventory.add_gold(gold)
	GameState.pass_time(float(_data["hours"]))
	_busy = false
	EventBus.modal_closed.emit()
	EventBus.dry_washed.emit(gold)
	EventBus.message.emit("The wind takes the dirt: you pick %.2f g of gold out of your blanket. (Panning at the river keeps more.)" % gold)


## One toss: the blanket hops up and a puff of dust blows away.
func _toss() -> void:
	EventBus.dry_wash_toss.emit()
	var base: Vector2 = _blanket.position
	var hop := create_tween()
	hop.tween_property(_blanket, "position", base + Vector2(0, -10), 0.12).set_ease(Tween.EASE_OUT)
	hop.tween_property(_blanket, "position", base, 0.18).set_ease(Tween.EASE_IN)
	_dust.restart()


func _build_visuals() -> void:
	_blanket = Sprite2D.new()
	_blanket.texture = load(BLANKET_TEXTURE)
	_blanket.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_blanket.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_blanket.visible = false
	add_child(_blanket)

	# Dust that drifts off downwind (to the right).
	_dust = CPUParticles2D.new()
	_dust.z_index = 5
	_dust.emitting = false
	_dust.one_shot = true
	_dust.amount = 40
	_dust.lifetime = 1.2
	_dust.explosiveness = 0.8
	_dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_dust.emission_rect_extents = Vector2(12, 3)
	_dust.direction = Vector2(1, -1.2)
	_dust.spread = 25.0
	_dust.initial_velocity_min = 20.0
	_dust.initial_velocity_max = 45.0
	_dust.gravity = Vector2(18, -4)
	_dust.scale_amount_min = 4.0
	_dust.scale_amount_max = 7.0
	_dust.color = DUST_COLOR
	var fade := Gradient.new()
	fade.set_color(0, DUST_COLOR)
	fade.set_color(1, Color(DUST_COLOR, 0.0))
	_dust.color_ramp = fade
	add_child(_dust)

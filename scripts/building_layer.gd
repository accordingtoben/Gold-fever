extends Node2D
## Draws the town's buildings over their map squares (WorldMap.get_buildings)
## with a name sign above each roof. Like the trees, they Y-sort with the
## player: walk behind a building and its roof covers you. The squares under
## them still do the blocking (see WorldMap).
## The town grows up with its tier (TownTier): canvas tents in the Tent
## Camp, log cabins in the Boomtown, painted frame buildings in the
## Settlement, brick and two storeys at the Prospector's Claim. When the
## tier changes, the new buildings fade in over the old.
## Pictures: res://assets/sprites/buildings/<id>_t<tier>.png, drawn by
## assets/sprites/generate_buildings.py. A tier with no picture uses the
## closest lower tier's; a building with none at all just shows its
## coloured map squares.

const SPRITE_DIR: String = "res://assets/sprites/buildings/"
## Pictures are drawn at 2x, like everything else.
const SPRITE_SCALE: float = 2.0
const SIGN_FONT_SIZE: int = 8
## Gap between the roof top and the sign (world pixels).
const SIGN_GAP: float = 2.0
## How long the new buildings take to fade in when the town grows.
const UPGRADE_FADE_SECONDS: float = 1.2

var _map: WorldMap
## The tier the buildings are drawn for (0 = not drawn yet).
var _shown_tier: int = 0


func _ready() -> void:
	y_sort_enabled = true
	EventBus.map_generated.connect(_on_map_generated)
	EventBus.tier_changed.connect(func(_tier: int, _name: String) -> void: _refresh(true))
	# New game and loading a save change the tier without tier_changed.
	TownTier.progress_changed.connect(func() -> void: _refresh(false))


func _on_map_generated(map: WorldMap) -> void:
	_map = map
	_shown_tier = 0
	_refresh(false)


## Redraws the buildings if the town's tier isn't the one shown.
func _refresh(fade_in: bool) -> void:
	if _map == null or TownTier.current_tier == _shown_tier:
		return
	_shown_tier = TownTier.current_tier
	for child: Node in get_children():
		child.queue_free()
	for building: Dictionary in _map.get_buildings():
		var cabin: Node2D = _make_building(building)
		if fade_in:
			cabin.modulate.a = 0.0
			create_tween().tween_property(cabin, "modulate:a", 1.0, UPGRADE_FADE_SECONDS)


func _make_building(building: Dictionary) -> Node2D:
	var rect: Rect2 = building["rect"]
	# Origin on the building's bottom edge, so it sorts by its front.
	var cabin := Node2D.new()
	cabin.position = Vector2(rect.get_center().x, rect.end.y)
	add_child(cabin)

	var roof_top: float = -rect.size.y
	var texture: Texture2D = _picture(str(building["id"]), _shown_tier)
	if texture != null:
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.offset = Vector2(0, -texture.get_height() / 2.0)
		cabin.add_child(sprite)
		roof_top = -texture.get_height() * SPRITE_SCALE

	var sign := Label.new()
	sign.text = str(building["label"])
	sign.add_theme_font_size_override("font_size", SIGN_FONT_SIZE)
	sign.add_theme_color_override("font_outline_color", Color.BLACK)
	sign.add_theme_constant_override("outline_size", 3)
	sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign.size = Vector2(rect.size.x * 2.0, SIGN_FONT_SIZE + 4)
	sign.position = Vector2(-sign.size.x / 2.0, roof_top - SIGN_GAP - sign.size.y)
	sign.z_index = 5 # readable over trees and the player
	cabin.add_child(sign)
	return cabin


## This building's picture for the tier, or the closest lower tier's.
func _picture(building_id: String, tier: int) -> Texture2D:
	for t: int in range(tier, 0, -1):
		var path: String = SPRITE_DIR + "%s_t%d.png" % [building_id, t]
		if ResourceLoader.exists(path):
			return load(path)
	return null

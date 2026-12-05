extends Node2D
## Draws the town's log cabins over their map squares (WorldMap.get_buildings)
## with a name sign above each roof. Like the trees, they Y-sort with the
## player: walk behind a cabin and its roof covers you. The squares under
## them still do the blocking (see WorldMap).
## Pictures: res://assets/sprites/buildings/<id>.png, drawn by
## assets/sprites/generate_buildings.py. A building without a picture just
## shows its coloured map squares.

const SPRITE_DIR: String = "res://assets/sprites/buildings/"
## Pictures are drawn at 2x, like everything else.
const SPRITE_SCALE: float = 2.0
const SIGN_FONT_SIZE: int = 8
## Gap between the roof top and the sign (world pixels).
const SIGN_GAP: float = 2.0


func _ready() -> void:
	y_sort_enabled = true
	EventBus.map_generated.connect(_on_map_generated)


func _on_map_generated(map: WorldMap) -> void:
	for child: Node in get_children():
		child.queue_free()
	for building: Dictionary in map.get_buildings():
		var rect: Rect2 = building["rect"]
		# Origin on the building's bottom edge, so it sorts by its front.
		var cabin := Node2D.new()
		cabin.position = Vector2(rect.get_center().x, rect.end.y)
		add_child(cabin)

		var roof_top: float = -rect.size.y
		var path: String = SPRITE_DIR + str(building["id"]) + ".png"
		if ResourceLoader.exists(path):
			var texture: Texture2D = load(path)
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

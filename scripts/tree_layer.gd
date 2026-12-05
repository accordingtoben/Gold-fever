extends Node2D
## Draws the trees the map placed (WorldMap.get_tree_cells) and gives each
## a small trunk to bump into. The canopy doesn't block: you can walk behind
## a tree and it covers you, or in front of it and you cover it. That needs
## Y-sorting: this node and its parent (Main) both have Y Sort Enabled, and
## each tree's origin is at its trunk base, like the player's is at his feet.
## Which picture each tree gets (pine, tall pine, oak) is fixed per cell,
## so the same map always looks the same.

const SHEET_PATH: String = "res://assets/sprites/trees.png"
const SHEET_COLUMNS: int = 3
## Pictures are drawn at 2x, like the miner.
const SPRITE_SCALE: float = 2.0
## Trunk base sits this far below the cell's centre (world pixels).
const BASE_OFFSET_Y: float = 8.0
## The trunk's base is 3 texture pixels above the bottom of the frame.
const TRUNK_BASE_FROM_BOTTOM: float = 3.0
const TRUNK_RADIUS: float = 5.0

var _sheet: Texture2D


func _ready() -> void:
	y_sort_enabled = true
	if not (get_parent() as CanvasItem).y_sort_enabled:
		push_warning("TreeLayer: turn on Y Sort Enabled on %s so the player can walk behind trees." % get_parent().name)
	_sheet = load(SHEET_PATH)
	EventBus.map_generated.connect(_on_map_generated)


func _on_map_generated(map: WorldMap) -> void:
	for child: Node in get_children():
		child.queue_free()
	var frame_h: float = _sheet.get_height()
	for cell: Vector2i in map.get_tree_cells():
		var tree := Node2D.new()
		tree.position = map.cell_to_world(cell) + Vector2(0, BASE_OFFSET_Y)
		add_child(tree)

		var sprite := Sprite2D.new()
		sprite.texture = _sheet
		sprite.hframes = SHEET_COLUMNS
		sprite.frame = absi(hash(cell)) % SHEET_COLUMNS
		sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Put the trunk base (not the picture's centre) on the tree's origin.
		sprite.offset = Vector2(0, -frame_h / 2.0 + TRUNK_BASE_FROM_BOTTOM)
		tree.add_child(sprite)

		var body := StaticBody2D.new()
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = TRUNK_RADIUS
		shape.shape = circle
		body.add_child(shape)
		tree.add_child(body)

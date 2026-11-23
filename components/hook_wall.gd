@tool
extends StaticBody2D
## 可钩墙模块：只有它的「竖直面」能被钩爪抓住
## tiles 控制高度（每格 16px），碰撞与贴图会一起更新

@export_range(1, 40) var tiles: int = 12:
	set(value):
		tiles = max(1, value)
		_apply()

@export var tile_size: int = 16:
	set(value):
		tile_size = max(1, value)
		_apply()


func _ready() -> void:
	_apply()


func _apply() -> void:
	if not is_inside_tree():
		return

	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col != null and col.shape is RectangleShape2D:
		var rect := col.shape as RectangleShape2D
		if not rect.resource_local_to_scene:
			rect = rect.duplicate()
			col.shape = rect
		rect.size = Vector2(tile_size, tile_size * tiles)

	var spr := get_node_or_null("Sprite2D") as Sprite2D
	if spr != null:
		spr.region_enabled = true
		spr.region_rect = Rect2(0, 0, tile_size, tile_size * tiles)
		spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

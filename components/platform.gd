@tool
extends StaticBody2D
## 地面 / 平台模块：拖进场景后改 tiles 就能改宽度（每格 16px）
## 碰撞与贴图会一起更新，不用手动对齐

@export_range(1, 64) var tiles: int = 4:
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

	# 碰撞：宽度 = 格数 × 16，高度固定一格
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col != null and col.shape is RectangleShape2D:
		var rect := col.shape as RectangleShape2D
		if not rect.resource_local_to_scene:
			rect = rect.duplicate()      # 防止多个平台共用同一个形状
			col.shape = rect
		rect.size = Vector2(tile_size * tiles, tile_size)

	# 贴图：用 region 平铺，砖块不会被拉伸变形
	var spr := get_node_or_null("Sprite2D") as Sprite2D
	if spr != null:
		spr.region_enabled = true
		spr.region_rect = Rect2(0, 0, tile_size * tiles, tile_size)
		spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

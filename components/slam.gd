extends Node2D
## 恶龙砸地：0.3 秒红色预警 → 落地冲击，判定范围内的玩家扣一格血
## 预警颜色闪烁 + 音效，给玩家明确的反应时间

const WARN_TIME := 0.30
const HIT_HALF_W := 22.0
const HIT_HEIGHT := 58.0

var t := 0.0
var hit_done := false
var player: Node2D
var warn: ColorRect
var impact: ColorRect


func setup(x: float, ground_y: float) -> void:
	position = Vector2(x, ground_y)


func _ready() -> void:
	add_to_group("slam")
	player = get_tree().get_first_node_in_group("player")

	warn = ColorRect.new()
	warn.position = Vector2(-HIT_HALF_W, -HIT_HEIGHT)
	warn.size = Vector2(HIT_HALF_W * 2.0, HIT_HEIGHT)
	warn.color = Color(0.95, 0.22, 0.18, 0.42)
	warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(warn)

	impact = ColorRect.new()
	impact.position = Vector2(-HIT_HALF_W - 4.0, -8.0)
	impact.size = Vector2((HIT_HALF_W + 4.0) * 2.0, 8.0)
	impact.color = Color(1.0, 0.72, 0.24, 0.95)
	impact.visible = false
	impact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(impact)

	_sfx("sfx_warn", -1.0)


func _process(delta: float) -> void:
	t += delta
	if t < WARN_TIME:
		warn.visible = (int(t / 0.06) % 2 == 0)
		warn.color.a = 0.30 + 0.22 * (1.0 - t / WARN_TIME)
		return

	if not hit_done:
		hit_done = true
		warn.visible = false
		impact.visible = true
		_sfx("sfx_slam", -1.0)
		if is_instance_valid(player) and player.has_method("take_damage"):
			var d: Vector2 = player.global_position - global_position
			if abs(d.x) < HIT_HALF_W + 4.0 and d.y < 8.0 and d.y > -HIT_HEIGHT - 12.0:
				player.take_damage(1)

	if t > WARN_TIME + 0.24:
		queue_free()


func _sfx(n: String, db: float = 0.0) -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play"):
		a.play(n, db)

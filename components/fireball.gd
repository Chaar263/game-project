extends Area2D
## 恶龙火球：朝发射瞬间的玩家位置缓慢飞去
## 碰到玩家扣一格血；可以被右键普攻或钩锁击落（打掉就不扣血了）

var vel := Vector2.ZERO
var life := 0.0
var hp := 1
var player: Node2D
var anim_t := 0.0

# fireball_sheet.png：4 帧 10x10（外焰明暗 + 火星环绕）
const FRAME_W := 10
const FRAME_H := 10
const FRAME_COUNT := 4
const FLAME_FPS := 12.0

@onready var spr: Sprite2D = $Sprite2D


func setup(from: Vector2, target: Vector2, spd: float) -> void:
	position = from
	vel = (target - from).normalized() * spd
	spr.rotation = vel.angle()


func _ready() -> void:
	add_to_group("hittable")
	add_to_group("fireball")
	player = get_tree().get_first_node_in_group("player")
	_sfx("sfx_fireball", -3.0)


func _physics_process(delta: float) -> void:
	if hp <= 0:
		return
	position += vel * delta
	life += delta
	spr.rotate(delta * 5.0)
	# 火焰闪烁：外焰明暗 + 火星绕圈
	anim_t += delta
	var f := int(anim_t * FLAME_FPS) % FRAME_COUNT
	spr.region_rect = Rect2(f * FRAME_W, 0, FRAME_W, FRAME_H)
	if life > 6.0:
		queue_free()
		return
	if is_instance_valid(player) and player.has_method("take_damage"):
		if global_position.distance_to(player.global_position) < 11.0:
			player.take_damage(1)
			_pop()


func is_dead() -> bool:
	return hp <= 0


func take_hit(amount: int, _source: String) -> void:
	if hp <= 0:
		return
	hp -= amount
	if hp <= 0:
		_pop(true)


func _pop(by_sword: bool = false) -> void:
	if by_sword:
		_sfx("sfx_hit", -2.0)
	queue_free()


func _sfx(n: String, db: float = 0.0) -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play"):
		a.play(n, db)

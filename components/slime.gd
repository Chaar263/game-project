extends Area2D
## 水滴兽 / 史莱姆：在平台上左右巡逻
## 由 story.gd 随机生成（位置、配色、速度、方向由 spawn 时决定）
## 碰到玩家扣一格血；右键普攻或钩锁一击必杀

signal killed

var hp := 1
var dir := 1.0
var patrol_left := 0.0
var patrol_right := 0.0
var speed := 24.0
var player: Node2D
var anim_t := 0.0

# slime_sheet.png：4 帧 12x10（正常 / 压扁 / 拉长 / 眨眼）
const FRAME_W := 12
const FRAME_H := 10
const FRAME_COUNT := 4
const BOUNCE_FPS := 6.0

@onready var spr: Sprite2D = $Sprite2D


func setup(x: float, y: float, left: float, right: float, tint: Color, d: float, spd: float) -> void:
	position = Vector2(x, y)
	patrol_left = left
	patrol_right = right
	dir = d
	speed = spd
	spr.modulate = tint
	spr.flip_h = dir < 0.0


func _ready() -> void:
	add_to_group("hittable")
	add_to_group("slime")
	player = get_tree().get_first_node_in_group("player")


func _physics_process(delta: float) -> void:
	if hp <= 0:
		return
	position.x += dir * speed * delta
	if position.x < patrol_left:
		position.x = patrol_left
		dir = 1.0
	elif position.x > patrol_right:
		position.x = patrol_right
		dir = -1.0
	spr.flip_h = dir < 0.0
	# 弹跳形变循环（每只史莱姆用自身计时，错开更自然）
	anim_t += delta
	var f := int(anim_t * BOUNCE_FPS) % FRAME_COUNT
	spr.region_rect = Rect2(f * FRAME_W, 0, FRAME_W, FRAME_H)

	if is_instance_valid(player) and player.has_method("take_damage"):
		if global_position.distance_to(player.global_position) < 13.0:
			player.take_damage(1)


func is_dead() -> bool:
	return hp <= 0


func take_hit(amount: int, _source: String) -> void:
	if hp <= 0:
		return
	hp -= amount
	if hp <= 0:
		_die()


func _die() -> void:
	_sfx("sfx_slime", -2.0)
	killed.emit()
	queue_free()


func _sfx(n: String, db: float = 0.0) -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play"):
		a.play(n, db)

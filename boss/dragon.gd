extends Area2D
## 恶龙 · 三阶段 BOSS（勇者斗恶龙）
##
## 一阶段：空中飞行，每 5 秒释放一颗火球
## 二阶段（HP ≤ 1/2）：火球 + 随机对正下方地面砸去，砸下前 0.3 秒红色预警
## 三阶段（HP ≤ 1/4）：攻击速度突然加快（火球 2.2s / 砸地 2.7s）
##
## 受伤来源：钩锁（主）、右键普攻（近身补刀）
## 钩锁射线先撞到龙时会在玩家脚本里立刻收钩，不会穿过龙去勾它后方的墙

signal phase_changed(p: int)
signal defeated
signal hp_changed(hp: int, max_hp: int)

const MAX_HP := 12
const FIREBALL := preload("res://components/fireball.tscn")
const SLAM := preload("res://components/slam.tscn")

# dragon_sheet.png：4 帧 64x40（扇翼 + 摆尾 + 嘴内火光）
const FRAME_W := 64
const FRAME_H := 40
const FRAME_COUNT := 4
const WING_FPS := 6.0

var hp := MAX_HP
var phase := 1
var active := false
var dead := false
var t := 0.0
var fire_t := 0.0
var slam_t := 0.0
var home := Vector2.ZERO
var ground_y := 0.0
var player: Node2D
var rng := RandomNumberGenerator.new()
var anim_t := 0.0
var anim_frame := 0

@onready var spr: Sprite2D = $Sprite2D


func _ready() -> void:
	add_to_group("boss")
	add_to_group("hittable")
	rng.randomize()
	home = position
	player = get_tree().get_first_node_in_group("player")
	collision_layer = 0                 # 未登场时不参与射线检测
	visible = false
	set_physics_process(false)


func activate(g_y: float) -> void:
	ground_y = g_y
	hp = MAX_HP
	phase = 1
	dead = false
	active = true
	t = 0.0
	fire_t = 0.0
	slam_t = 0.0
	position = home
	spr.modulate = Color(1, 1, 1, 1)
	anim_t = 0.0
	anim_frame = 0
	spr.region_rect = Rect2(0, 0, FRAME_W, FRAME_H)
	collision_layer = 4
	visible = true
	set_physics_process(true)
	_sfx("sfx_dragon")
	hp_changed.emit(hp, MAX_HP)
	phase_changed.emit(phase)


func _physics_process(delta: float) -> void:
	if not active or dead:
		return
	t += delta
	position.x = home.x + sin(t * 0.85) * 78.0
	position.y = home.y + sin(t * 1.6) * 12.0
	# 贴图默认头朝左：向右飞时才镜像成头朝右
	spr.flip_h = cos(t * 0.85) > 0.0

	# 扇翼 / 摆尾 / 嘴内火光：4 帧循环
	anim_t += delta
	if anim_t >= 1.0 / WING_FPS:
		anim_t = 0.0
		anim_frame = (anim_frame + 1) % FRAME_COUNT
		spr.region_rect = Rect2(anim_frame * FRAME_W, 0, FRAME_W, FRAME_H)

	var fire_iv := 5.0
	var slam_iv := 0.0
	match phase:
		1:
			fire_iv = 5.0
		2:
			fire_iv = 4.0
			slam_iv = 4.8
		3:
			fire_iv = 2.2
			slam_iv = 2.7

	fire_t += delta
	if fire_t >= fire_iv:
		fire_t = 0.0
		_spawn_fireball()
	if slam_iv > 0.0:
		slam_t += delta
		if slam_t >= slam_iv:
			slam_t = 0.0
			_spawn_slam()


func _spawn_fireball() -> void:
	if not is_instance_valid(player):
		return
	var f := FIREBALL.instantiate()
	get_parent().add_child(f)
	# 从张开的长吻（贴图左侧 x≈2，相对中心 -30）喷出
	var mouth_x: float = -26.0 if not spr.flip_h else 26.0
	f.setup(position + Vector2(mouth_x, 3.0),
			player.global_position + Vector2(0, -4),
			105.0 if phase < 3 else 125.0)


func _spawn_slam() -> void:
	if not is_instance_valid(player):
		return
	var x: float = player.global_position.x + rng.randf_range(-26.0, 26.0)
	x = max(36.0, min(284.0, x))
	var s := SLAM.instantiate()
	get_parent().add_child(s)
	s.setup(x, ground_y)


func take_hit(amount: int, _source: String) -> void:
	if dead or not active:
		return
	hp = max(hp - amount, 0)
	_sfx("sfx_hit")
	_flash()
	if hp <= 0:
		hp_changed.emit(hp, MAX_HP)
		_die()
		return

	var np := 1
	if hp <= MAX_HP / 4:
		np = 3
	elif hp <= MAX_HP / 2:
		np = 2
	if np != phase:
		phase = np
		_sfx("sfx_dragon", -2.0)
		phase_changed.emit(phase)
	# 最后再发 hp_changed：此时 phase 已是新值，顶部血条标签立即显示新阶段
	hp_changed.emit(hp, MAX_HP)


func is_dead() -> bool:
	return dead or hp <= 0


func _flash() -> void:
	spr.modulate = Color(2.1, 2.1, 2.1, 1.0)
	var tw := create_tween()
	tw.tween_property(spr, "modulate", Color(1, 1, 1, 1), 0.16)


func _die() -> void:
	dead = true
	active = false
	collision_layer = 0
	_sfx("sfx_dragon", 2.0)
	defeated.emit()
	var tw := create_tween()
	tw.tween_property(self, "position:y", position.y + 54.0, 0.9)
	tw.parallel().tween_property(spr, "modulate:a", 0.0, 0.9)


func _sfx(n: String, db: float = 0.0) -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play"):
		a.play(n, db)

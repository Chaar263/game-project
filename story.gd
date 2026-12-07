extends Node2D
## 剧情模式总管 · 暗黑尖塔 / 勇者斗恶龙
##
## 流程：开场旁白 → 攀爬 100m → 塔顶恶龙对话 → 三阶段 BOSS
##       → 恶龙倒下，提示进入后方房间 → 接近公主对话 → 胜利
##
## 【自己设计关卡】在检查器里改下面这组 @export 参数即可，不用碰代码：
##   target_height_m / px_per_meter   目标高度与像素换算
##   shaft_width / wall_tiles         竖井宽度、每段墙的格数
##   platform_* / floating_chance    平台宽度、悬浮/双平台/空段概率、垂直抖动
##   slime_chance                    出怪密度
##   random_seed                     填 0 每次随机，填固定数字可复现同一关

enum Phase { INTRO, CLIMB, BOSS_TALK, BOSS, SEEK, PRINCESS_TALK, WIN, LOSE }

@export var target_height_m := 100.0
@export var px_per_meter := 14.0
@export var shaft_width := 170.0
@export_range(2, 40) var wall_tiles := 12

# ===== 落脚平台：宽度 / 位置 / 数量全部随机，还能生成不贴墙的悬浮平台 =====
@export_range(1, 20) var platform_tiles := 3               # 平台最宽几格
@export_range(1, 6) var platform_min_tiles := 1            # 平台最窄几格
@export_range(0.0, 1.0) var floating_chance := 0.50        # 悬浮在竖井中间的概率
@export_range(0.0, 1.0) var extra_platform_chance := 0.35  # 同一段再补一个平台
@export_range(0.0, 1.0) var empty_chance := 0.10           # 空段：只能靠钩锁跨过
@export var height_jitter := 56.0                         # 平台在本段内的上下随机幅度

@export_range(0.0, 1.0) var slime_chance := 0.65
@export_range(1, 4) var slime_max_per_platform := 2
@export var random_seed := 0

const WALL := preload("res://components/hook_wall.tscn")
const PLATFORM := preload("res://components/platform.tscn")
const SLIME := preload("res://components/slime.tscn")
const PRINCESS := preload("res://components/princess.tscn")

const TITLE_SCREEN := "res://ui/title.tscn"
const SPAWN_Y := 148.0
const PRINCESS_X := 286.0
const TRIGGER_X := 268.0

var phase: int = Phase.INTRO
var elapsed := 0.0
var height_m := 0.0
var hits := 0
var hook_count := 0
var rng := RandomNumberGenerator.new()

var target_px := 1400.0
var ground_y := -1252.0
var princess: Node
var boss_floor: Node

# 悬浮平台的视觉浮动数据：只动贴图，不动碰撞
var floaters: Array = []

@onready var player = $Player
@onready var hud = $HUD
@onready var dragon = $Dragon
@onready var world = $World

var bg_spr: Sprite2D


func _ready() -> void:
	if random_seed == 0:
		rng.randomize()
	else:
		rng.seed = random_seed

	target_px = target_height_m * px_per_meter
	ground_y = SPAWN_Y - target_px

	player.position = Vector2(160, SPAWN_Y)
	dragon.position = Vector2(160, ground_y - 58.0)
	dragon.home = dragon.position

	_build_backdrop()
	_build_world()
	_apply_camera()
	_connect_signals()

	hud.setup_story("暗黑尖塔")
	player.frozen = true
	_start_intro()


# ===============================================================
# 关卡生成（模块化：改参数就是改关卡）
# ===============================================================
func _build_world() -> void:
	# 塔底地面
	_platform(160, 168, 20)

	var left_x := (320.0 - shaft_width) * 0.5
	var right_x := left_x + shaft_width
	var seg_h := 16.0 * float(wall_tiles)
	var count := int(ceil((target_px + 240.0) / seg_h)) + 1

	for i in range(count):
		var cy := 64.0 - i * seg_h
		var seg_top := cy - seg_h * 0.5
		var seg_bottom := cy + seg_h * 0.5
		_wall(left_x, cy)

		# 正对 BOSS 房的那一段右墙要「开门」：只在门洞上方留一截门楣，
		# 下方整段敞开，玩家打完龙才能按 D 走进后方房间碰到公主。
		# 原来的整堵墙会把玩家挡在 x≈231，而公主触发线在 x=268。
		if ground_y >= seg_top and ground_y <= seg_bottom:
			_wall_span(right_x, seg_top, ground_y - 96.0)
		else:
			_wall(right_x, cy)

		# 只在 100m 线以下生成平台，塔顶 BOSS 房保持干净
		if cy - height_jitter > ground_y + 20.0:
			_build_platform_group(left_x, right_x, cy, seg_h, i)

	# 塔顶 BOSS 房地面：攀爬阶段只显示贴图、不参与碰撞，
	# 否则它会横挡住最后一次钩的拉拽路径；进入 BOSS 战才启用。
	boss_floor = _platform(160, ground_y + 8.0, 20)
	boss_floor.collision_layer = 0
	_build_door()


func _wall(x: float, y: float) -> void:
	var w := WALL.instantiate()
	world.add_child(w)
	w.position = Vector2(x, y)
	w.tiles = wall_tiles


## 生成指定上下边界的一段墙（高度按整格取整，用于给门洞留口）
func _wall_span(x: float, a: float, b: float) -> void:
	var h := b - a
	if h < 16.0:
		return
	var tiles_h := int(round(h / 16.0))
	var w := WALL.instantiate()
	world.add_child(w)
	w.position = Vector2(x, (a + b) * 0.5)
	w.tiles = tiles_h


## 攀爬平台单独放在第 5 层（值 16）：玩家平时能站上去，
## 但钩锁飞行 / 拉拽时 player.gd 会临时把这一层从 collision_mask 摘掉，
## 于是绳索能穿过悬浮平台，不会被卡在半空。
func _platform(x: float, y: float, tiles_w: int, climb_only: bool = false) -> Node:
	var p := PLATFORM.instantiate()
	world.add_child(p)
	p.position = Vector2(x, y)
	p.tiles = tiles_w
	if climb_only:
		p.collision_layer = 16
	return p


## 一层里的平台组：数量 / 宽度 / 贴墙侧 / 高度 / 是否悬浮全部随机
func _build_platform_group(left_x: float, right_x: float, cy: float,
		seg_h: float, index: int) -> void:
	# 空段：这一层没有落脚点，只能靠钩锁跨过去，节奏有起伏
	if index > 0 and rng.randf() < empty_chance:
		return

	var n := 1
	if rng.randf() < extra_platform_chance:
		n = 2

	var lo_t: int = platform_min_tiles if platform_min_tiles <= platform_tiles else platform_tiles
	var span := seg_h * 0.5 - 18.0

	for k in range(n):
		var tiles_w: int = rng.randi_range(lo_t, platform_tiles)
		var half := float(tiles_w * 16) * 0.5
		var floating := rng.randf() < floating_chance

		var x: float
		if floating:
			# 悬浮平台：完全不贴墙，飘在竖井中间
			var lo := left_x + 30.0 + half
			var hi := right_x - 30.0 - half
			x = (lo + hi) * 0.5 if lo > hi else rng.randf_range(lo, hi)
		else:
			# 贴墙平台：随机贴左 / 贴右，再往井内随机探出一截
			var inset := rng.randf_range(0.0, 26.0)
			if rng.randf() < 0.5:
				x = left_x + 14.0 + half + inset
			else:
				x = right_x - 14.0 - half - inset

		var y: float
		if n == 1:
			y = cy + rng.randf_range(-height_jitter, height_jitter)
		elif k == 0:
			y = cy - seg_h * 0.42 + rng.randf_range(-14.0, 14.0)
		else:
			y = cy + seg_h * 0.42 + rng.randf_range(-14.0, 14.0)
		y = clamp(y, cy - span, cy + span)
		if y <= ground_y + 20.0:
			continue

		var p := _platform(x, y, tiles_w, true)
		if floating:
			_register_floater(p)
		# 窄平台站不住史莱姆，只在够宽的地方刷
		if tiles_w >= 2:
			_spawn_slimes(x, y - 8.0, half)


func _register_floater(p: Node) -> void:
	var spr := p.get_node_or_null("Sprite2D") as Sprite2D
	if spr == null:
		return
	floaters.append({
		"spr": spr,
		"t": rng.randf() * 6.283,
		"amp": rng.randf_range(1.0, 2.6),
	})


## 悬浮平台贴图轻微上下浮动；碰撞体不动，所以站上去不会被甩下去
func _animate_floaters(delta: float) -> void:
	if floaters.is_empty():
		return
	for f in floaters:
		var spr := f["spr"] as Sprite2D
		if not is_instance_valid(spr):
			continue
		var t: float = float(f["t"]) + delta * 1.7
		var amp: float = float(f["amp"])
		f["t"] = t
		spr.position.y = sin(t) * amp


func _spawn_slimes(px: float, top_y: float, half: float) -> void:
	if rng.randf() > slime_chance:
		return
	var n := 1 + rng.randi() % slime_max_per_platform
	var tints := [Color(1, 1, 1), Color(0.62, 0.86, 1.35),
				Color(1.28, 0.74, 1.30), Color(1.20, 1.14, 0.72)]
	var patrol: float = max(6.0, half - 4.0)
	for k in range(n):
		var s := SLIME.instantiate()
		world.add_child(s)
		var tint: Color = tints[rng.randi() % tints.size()]
		var d := 1.0 if rng.randf() < 0.5 else -1.0
		var spd := rng.randf_range(16.0, 29.0)
		s.setup(px + rng.randf_range(-patrol * 0.5, patrol * 0.5), top_y - 5.0,
				px - patrol, px + patrol, tint, d, spd)


func _build_door() -> void:
	# 后方房间的门：金色外框 + 深色门洞
	var outer := ColorRect.new()
	outer.position = Vector2(PRINCESS_X - 24.0, ground_y - 46.0)
	outer.size = Vector2(48, 46)
	outer.color = Color(0.55, 0.40, 0.16)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.add_child(outer)

	var inner := ColorRect.new()
	inner.position = Vector2(PRINCESS_X - 21.0, ground_y - 43.0)
	inner.size = Vector2(42, 43)
	inner.color = Color(0.05, 0.03, 0.10)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.add_child(inner)

	princess = PRINCESS.instantiate()
	world.add_child(princess)
	princess.position = Vector2(PRINCESS_X, ground_y - 12.0)


func _build_backdrop() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	bg_spr = Sprite2D.new()
	bg_spr.texture = preload("res://sprites/tower_bg.png")
	bg_spr.centered = false
	bg_spr.region_enabled = true
	bg_spr.region_rect = Rect2(0, 180, 320, 180)
	layer.add_child(bg_spr)


func _update_backdrop() -> void:
	if bg_spr == null:
		return
	var p: float = clamp(height_m / max(1.0, target_height_m), 0.0, 1.0)
	bg_spr.region_rect = Rect2(0, 180.0 * (1.0 - p), 320, 180)


func _apply_camera() -> void:
	var cam := player.get_node_or_null("Camera2D")
	if cam == null:
		return
	cam.limit_left = 0
	cam.limit_right = 320
	cam.limit_top = int(ground_y - 190.0)
	cam.limit_bottom = 200


func _connect_signals() -> void:
	player.hp_changed.connect(func(h, m): hud.set_hp(h, m))
	player.damaged.connect(func(): hits += 1)
	player.died.connect(_lose)
	player.hook_hit.connect(func(_t, _a): hook_count += 1)
	dragon.hp_changed.connect(func(h, m): hud.set_boss(h, m, dragon.phase))
	dragon.phase_changed.connect(_on_boss_phase)
	dragon.defeated.connect(_on_dragon_dead)


# ===============================================================
# 流程
# ===============================================================
func _start_intro() -> void:
	phase = Phase.INTRO
	player.frozen = true
	hud.show_dialog("旁白", [
		"暗黑尖塔。恶龙盘踞在 100m 高的塔顶。",
		"钩住两侧高墙向上爬，悬浮平台也能落脚，小心水滴兽。",
		"A / D 移动 · 空格跳跃 · 左键出钩 · 右键挥剑 · S 取消",
	])
	_bgm("bgm_climb")


func _start_climb() -> void:
	phase = Phase.CLIMB
	player.frozen = false
	hud.show_hint("向上攀爬 100m，抵达塔顶", 3.0)


func _enter_boss_talk() -> void:
	phase = Phase.BOSS_TALK
	player._cancel()
	player.position = Vector2(160, ground_y - 12.0)
	player.velocity = Vector2.ZERO
	player.frozen = true
	height_m = target_height_m
	hud.set_height(height_m, target_height_m)
	_sfx("sfx_dragon")
	hud.show_dialog("恶龙", [
		"吼——又来一个想救公主的勇者？",
		"爬上这座塔的人，没有一个活着下去。",
		"想伤我，只能用那根钩子；打中我，你就别想再借力了。",
		"我的火焰会送你回地面！",
	])


func _start_boss() -> void:
	phase = Phase.BOSS
	player.frozen = false
	if boss_floor != null:
		boss_floor.collision_layer = 1
	dragon.activate(ground_y)
	hud.show_boss(dragon.hp)
	# BOSS 战期间不再弹底部提示词：操作说明放在开场对话里，
	# 阶段切换改用顶部血条标签 + 龙吼音效 + 血条闪烁表达
	_bgm("bgm_boss")


func _on_boss_phase(_p: int) -> void:
	hud.flash_boss()


func _on_dragon_dead() -> void:
	phase = Phase.SEEK
	hud.hide_boss()
	# 解除可能的钉墙 / 拉拽状态，否则玩家位置会被每帧锁死，根本走不动
	player._cancel()
	# 收掉还没落地的火球与砸击预警，别让玩家死在去找公主的路上
	_clear_boss_hazards()
	hud.show_hint("恶龙倒下了！向右走，进后方房间找公主 →", 5.0)
	_bgm("bgm_climb")


func _clear_boss_hazards() -> void:
	for n in get_tree().get_nodes_in_group("fireball"):
		if is_instance_valid(n):
			n.queue_free()
	for n in get_tree().get_nodes_in_group("slam"):
		if is_instance_valid(n):
			n.queue_free()


func _princess_talk() -> void:
	phase = Phase.PRINCESS_TALK
	player.frozen = true
	hud.show_dialog("公主", [
		"谢谢你，勇者！我等这一刻很久了。",
		"塔终于安静了……我们回家吧。",
	])
	_sfx("sfx_win")


func _win() -> void:
	phase = Phase.WIN
	player.frozen = true
	hud.show_story_result(elapsed, player.hp, 3, hits)
	_bgm_stop()
	_sfx("sfx_win", 1.0)


func _lose() -> void:
	phase = Phase.LOSE
	player.frozen = true
	hud.show_fail()
	_bgm_stop()


## 对话推进（玩家按空格 / 左键，或自动测试直接调用）
func push_dialog() -> void:
	if not hud.dialog_active:
		return
	var more: bool = hud.advance_dialog()
	_sfx("sfx_menu", -8.0)
	if not more:
		_on_dialog_finished()


func _on_dialog_finished() -> void:
	match phase:
		Phase.INTRO:
			_start_climb()
		Phase.BOSS_TALK:
			_start_boss()
		Phase.PRINCESS_TALK:
			_win()


# ===============================================================
# 每帧 / 输入
# ===============================================================
func _process(delta: float) -> void:
	if phase == Phase.CLIMB or phase == Phase.BOSS or phase == Phase.SEEK:
		elapsed += delta
		hud.update_timer(elapsed)

	if phase == Phase.CLIMB:
		height_m = max(0.0, (SPAWN_Y - player.position.y) / px_per_meter)
		hud.set_height(height_m, target_height_m)
		if height_m >= target_height_m:
			_enter_boss_talk()

	elif phase == Phase.SEEK:
		if player.position.x > TRIGGER_X:
			_princess_talk()

	_animate_floaters(delta)
	_update_backdrop()


func _input(event: InputEvent) -> void:
	if hud.dialog_active:
		if _is_confirm(event):
			push_dialog()
		return

	if phase == Phase.WIN or phase == Phase.LOSE:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_R:
				get_tree().reload_current_scene()
			elif event.physical_keycode == KEY_T:
				get_tree().change_scene_to_file(TITLE_SCREEN)
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			get_tree().reload_current_scene()


func _is_confirm(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed and not e.echo:
		return (e.physical_keycode == KEY_SPACE or e.physical_keycode == KEY_ENTER
				or e.is_action_pressed("ui_accept"))
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		return true
	return false


# ===============================================================
# 音频（autoload 未就绪时静默跳过，不会报错）
# ===============================================================
func _sfx(n: String, db: float = 0.0) -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play"):
		a.play(n, db)


func _bgm(n: String) -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play_bgm"):
		a.play_bgm(n, -10.0)


func _bgm_stop() -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("stop_bgm"):
		a.stop_bgm()

extends Node2D
## 关卡总管：开局提示 → 计时 → 收集宝石 → 结算
##
## 挂在每个关卡场景的根节点上。它会自动：
##   1. 数出场景里所有宝石（Gem 场景自带 gem 组）
##   2. 玩家第一次操作时开始计时
##   3. 宝石全部到手的那一刻停表并弹出结算
##   4. 把最佳成绩存进 user://record.cfg
##
## 做一个新关卡 = 复制 levels/level_template.tscn，往里拖模块，改 level_title。

enum Phase { READY, PLAYING, FINISHED }

@export var level_title := "钩锁试炼"
## 标准用时：≤ par 拿 A，≤ 0.75×par 且零失误拿 S
@export var par_time := 30.0
## 勾上就跳过开始提示，进场景立刻计时
@export var auto_start := false
## 摄像机边界（左, 上, 宽, 高），和视口同宽时画面只会上下移动
@export var camera_bounds := Rect2i(0, -320, 320, 500)

var phase: int = Phase.READY
var elapsed := 0.0
var gems_total := 0
var gems_got := 0
var deaths := 0
var best_time := 0.0

const SAVE_PATH := "user://record.cfg"

@onready var hud = $HUD
@onready var player = $Player


func _ready() -> void:
	_apply_camera_bounds()

	var gems := get_tree().get_nodes_in_group("gem")
	gems_total = gems.size()
	for g in gems:
		if g.has_signal("collected"):
			g.collected.connect(_on_gem_collected)

	if player.has_signal("respawned"):
		player.respawned.connect(_on_player_respawned)

	best_time = _load_best()
	hud.setup(level_title, gems_total, best_time)

	if auto_start:
		start()
	else:
		player.frozen = true


func _process(delta: float) -> void:
	match phase:
		Phase.PLAYING:
			elapsed += delta
			hud.update_timer(elapsed)
		Phase.READY:
			if _start_pressed():
				start()


func _input(event: InputEvent) -> void:
	if phase != Phase.FINISHED:
		return
	var again := false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			again = true
		elif event.physical_keycode == KEY_T:
			get_tree().change_scene_to_file("res://ui/title.tscn")
			return
	if event.is_action_pressed("ui_accept"):
		again = true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		again = true
	if again:
		get_tree().reload_current_scene()


# ---------------------------------------------------------------
# 流程
# ---------------------------------------------------------------
func start() -> void:
	phase = Phase.PLAYING
	elapsed = 0.0
	player.frozen = false
	hud.hide_ready()


func _finish() -> void:
	phase = Phase.FINISHED
	player.frozen = true

	var is_new := best_time <= 0.0 or elapsed < best_time
	if is_new:
		best_time = elapsed
		_save_best(best_time)

	hud.show_result(elapsed, gems_got, gems_total, deaths, _rank(), is_new, best_time)


func _on_gem_collected() -> void:
	gems_got += 1
	hud.update_gems(gems_got, gems_total)
	if gems_total > 0 and gems_got >= gems_total:
		_finish()


func _on_player_respawned() -> void:
	deaths += 1


func _start_pressed() -> bool:
	return (
		Input.is_action_just_pressed("move_left")
		or Input.is_action_just_pressed("move_right")
		or Input.is_action_just_pressed("jump")
		or Input.is_action_just_pressed("hook")
	)


## S 要求又快又干净；C 是「完成了但很慢」
func _rank() -> String:
	if elapsed <= par_time * 0.75 and deaths == 0:
		return "S"
	if elapsed <= par_time:
		return "A"
	if elapsed <= par_time * 1.8:
		return "B"
	return "C"


# ---------------------------------------------------------------
# 工具
# ---------------------------------------------------------------
func _apply_camera_bounds() -> void:
	var cam := player.get_node_or_null("Camera2D")
	if cam == null or camera_bounds.size == Vector2i.ZERO:
		return
	cam.limit_left = camera_bounds.position.x
	cam.limit_top = camera_bounds.position.y
	cam.limit_right = camera_bounds.position.x + camera_bounds.size.x
	cam.limit_bottom = camera_bounds.position.y + camera_bounds.size.y


func _load_best() -> float:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return 0.0
	return float(cfg.get_value("record", level_title, 0.0))


func _save_best(t: float) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("record", level_title, t)
	cfg.save(SAVE_PATH)

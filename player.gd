extends CharacterBody2D
## 玩家（骑士）
##
## 钩锁四态：NORMAL → FIRING → PULLING → PINNED
##   · 左键 / J 出钩，方向朝鼠标（或 debug_aim）
##   · 钩爪飞行途中用 RayCast 逐帧推进；射线同时检测「可钩墙」与「可命中目标」
##   · 先撞到恶龙/怪物 → 造成伤害并立刻收钩，绝不穿过它去勾后面的墙
##   · 先撞到垂直墙面 → 拉过去并钉住，绳索与钩爪保留，直到下次出钩或取消
##
## 本轮新增：顶点滞空 + 短跳、三格血与无敌帧、右键普攻、钩锁可对敌造成伤害

signal respawned
signal hp_changed(hp: int, max_hp: int)
signal damaged
signal died
signal hook_hit(target: Node, amount: int)

# ===== 基础移动 =====
const SPEED := 300.0
const JUMP_VELOCITY := -400.0
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.1

# ===== 跳跃手感：顶点附近重力减半 → 有滞空，来得及反应 =====
const HANG_SPEED := 84.0
const HANG_GRAVITY_SCALE := 0.34
const SHORT_JUMP_CUT := 0.48          # 提前松开跳跃键 → 短跳

# ===== 钩锁 =====
const HOOK_SPEED := 900.0
const HOOK_MAX_DIST := 260.0
const PULL_SPEED := 700.0
const ARRIVE_DIST := 14.0
const PIN_GAP := 9.0
const HOOK_DAMAGE := 2

# ===== 动画：knight_sheet.png 6 帧 16x24 =====
const FRAME_W := 16
const FRAME_H := 24

# ===== 战斗 =====
const MAX_HP := 3
const IFRAME := 1.15
const ATTACK_CD := 0.30
const ATTACK_DAMAGE := 1
const ATTACK_REACH := 26.0

# ===== 碰撞层 =====
# 层1：墙 / 地面 / BOSS 房地面；层5（值16）：剧情模式的随机落脚平台。
# 钩锁飞行与拉拽期间摘掉层5，避免被悬浮平台挡在半空。
const MASK_FULL := 1 | 16
const MASK_HOOK := 1

# ===== 输入 =====
const ACTION_LEFT := "move_left"
const ACTION_RIGHT := "move_right"
const ACTION_JUMP := "jump"
const ACTION_HOOK := "hook"
const ACTION_CANCEL := "hook_cancel"
const ACTION_ATTACK := "attack"

enum State { NORMAL, FIRING, PULLING, PINNED }

var state: int = State.NORMAL
var gravity: float = 980.0
var coyote := 0.0
var jump_buffer := 0.0
var facing := 1.0
var spawn := Vector2.ZERO

var hp := MAX_HP
var invuln := 0.0
var attack_cd := 0.0
var dead := false
var anim_t := 0.0

## 关卡在 READY / 对话 / 结算阶段设为 true，玩家完全不动
var frozen := false

## 自动测试 / AI 用：设成世界坐标后出钩朝它而不是朝鼠标
var debug_aim := Vector2.INF

var pull_stuck := 0.0
var pull_last_dist := INF

var hook_tip := Vector2.ZERO
var hook_start := Vector2.ZERO
var hook_dir := Vector2.ZERO
var anchor := Vector2.ZERO
var pinned_pos := Vector2.ZERO

var rope: Line2D
var hook_sprite: Sprite2D
var slash_sprite: Sprite2D
var rc: RayCast2D

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D


func _ready() -> void:
	if ProjectSettings.has_setting("physics/2d/default_gravity"):
		gravity = ProjectSettings.get_setting("physics/2d/default_gravity")
	add_to_group("player")
	spawn = position
	_ensure_actions()

	rope = Line2D.new()
	rope.width = 2.0
	rope.default_color = Color(0.94, 0.71, 0.16)
	rope.z_index = 5
	get_parent().call_deferred("add_child", rope)

	hook_sprite = Sprite2D.new()
	hook_sprite.texture = preload("res://sprites/hook.png")
	hook_sprite.z_index = 6
	get_parent().call_deferred("add_child", hook_sprite)

	slash_sprite = Sprite2D.new()
	slash_sprite.texture = preload("res://sprites/slash.png")
	slash_sprite.z_index = 7
	slash_sprite.visible = false
	call_deferred("add_child", slash_sprite)

	# 物理层约定：2=可钩墙 3=恶龙 4=史莱姆/火球（体或 Area 都能被短射线命中）
	rc = RayCast2D.new()
	rc.enabled = true
	rc.collision_mask = 2 | 4
	rc.collide_with_bodies = true
	rc.collide_with_areas = true
	get_parent().call_deferred("add_child", rc)

	_update_rope()


# ---------------------------------------------------------------
# 运行时补注册按键（项目设置里没配也能直接玩）
# ---------------------------------------------------------------
func _ensure_actions() -> void:
	_bind(ACTION_LEFT, [KEY_A, KEY_LEFT])
	_bind(ACTION_RIGHT, [KEY_D, KEY_RIGHT])
	_bind(ACTION_JUMP, [KEY_SPACE, KEY_W, KEY_UP])
	_bind(ACTION_HOOK, [KEY_J])
	_bind(ACTION_CANCEL, [KEY_S, KEY_Q])
	_bind(ACTION_ATTACK, [KEY_K])
	_bind_mouse(ACTION_HOOK, MOUSE_BUTTON_LEFT)
	_bind_mouse(ACTION_ATTACK, MOUSE_BUTTON_RIGHT)


func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	elif not InputMap.action_get_events(action).is_empty():
		return                       # 你已经配过了，优先用你的设置
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		if not InputMap.action_has_event(action, ev):
			InputMap.action_add_event(action, ev)


func _bind_mouse(action: String, button: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)


func sfx(n: String, db: float = 0.0) -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play"):
		a.play(n, db)


# ---------------------------------------------------------------
# 主循环
# ---------------------------------------------------------------
func _physics_process(delta: float) -> void:
	var want_mask: int = MASK_HOOK if (state == State.FIRING or state == State.PULLING) else MASK_FULL
	if collision_mask != want_mask:
		collision_mask = want_mask

	invuln = max(invuln - delta, 0.0)
	attack_cd = max(attack_cd - delta, 0.0)
	jump_buffer = max(jump_buffer - delta, 0.0)

	if slash_sprite != null:
		slash_sprite.visible = attack_cd > ATTACK_CD - 0.11
		slash_sprite.position = Vector2(13.0 * facing, -6.0)
		slash_sprite.flip_h = facing < 0.0

	if sprite != null:
		var blink := invuln > 0.0 and (int(invuln * 14.0) % 2 == 0)
		sprite.modulate = Color(1, 1, 1, 0.42 if blink else 1.0)
	_update_anim(delta)

	if frozen or dead:
		velocity = Vector2.ZERO
		_update_rope()
		return

	# 出钩：任何状态按左键 / J 都会解除当前状态并重新出钩（二次出钩）
	if Input.is_action_just_pressed(ACTION_HOOK):
		_fire()
	if Input.is_action_just_pressed(ACTION_CANCEL):
		_cancel()
	if Input.is_action_just_pressed(ACTION_ATTACK):
		attack()

	match state:
		State.PINNED:
			velocity = Vector2.ZERO
			var d := Input.get_axis(ACTION_LEFT, ACTION_RIGHT)
			if abs(d) > 0.0:
				_face(1.0 if d > 0.0 else -1.0)
			position = pinned_pos

		State.PULLING:
			var to_anchor := anchor - position
			var d := to_anchor.length()
			velocity = to_anchor.normalized() * PULL_SPEED
			if abs(velocity.x) > 1.0:
				_face(1.0 if velocity.x > 0.0 else -1.0)
			move_and_slide()
			if d < ARRIVE_DIST:
				_pin()
			elif is_on_wall() and d < 60.0:
				_pin()
			elif abs(d - pull_last_dist) < 0.5:
				# 被地形挡住拉不动：不要永久卡在 PULLING，就地钉住。
				# 玩家仍可立刻二次出钩或按 S 取消，操作不会僵死。
				pull_stuck += delta
				if pull_stuck > 0.35:
					pull_stuck = 0.0
					_pin()
			else:
				pull_stuck = 0.0
			pull_last_dist = d

		_:
			# NORMAL / FIRING：身体照常跑跳，钩爪飞行途中仍可操作
			if is_on_floor():
				coyote = COYOTE_TIME
			else:
				coyote = max(coyote - delta, 0.0)
				var g := gravity
				if abs(velocity.y) < HANG_SPEED:      # 顶点滞空
					g *= HANG_GRAVITY_SCALE
				velocity.y += g * delta

			if Input.is_action_just_pressed(ACTION_JUMP):
				jump_buffer = JUMP_BUFFER
			if jump_buffer > 0.0 and (is_on_floor() or coyote > 0.0):
				velocity.y = JUMP_VELOCITY
				jump_buffer = 0.0
				coyote = 0.0
				sfx("sfx_jump", -4.0)
			if velocity.y < 0.0 and Input.is_action_just_released(ACTION_JUMP):
				velocity.y *= SHORT_JUMP_CUT

			var direction := Input.get_axis(ACTION_LEFT, ACTION_RIGHT)
			if abs(direction) > 0.0:
				velocity.x = direction * SPEED
				_face(1.0 if direction > 0.0 else -1.0)
			else:
				velocity.x = move_toward(velocity.x, 0.0, SPEED)

			move_and_slide()

			if state == State.FIRING:
				_update_hook_flight(delta)

	_update_rope()


## knight_sheet 帧序：0 待机 / 1 待机呼吸 / 2 跑1 / 3 跑2 / 4 跳跃 / 5 挥剑
func _update_anim(delta: float) -> void:
	if sprite == null:
		return
	anim_t += delta
	var f := 0
	if attack_cd > ATTACK_CD - 0.12:
		f = 5                                   # 挥剑
	elif state == State.PINNED or not is_on_floor():
		f = 4                                   # 滞空 / 钉墙
	elif abs(velocity.x) > 20.0:
		f = 2 + (int(anim_t * 9.0) % 2)        # 跑步两帧
	else:
		f = int(anim_t * 2.0) % 2              # 待机呼吸两帧
	sprite.region_rect = Rect2(f * FRAME_W, 0, FRAME_W, FRAME_H)


# ---------------------------------------------------------------
# 钩锁
# ---------------------------------------------------------------
func _fire() -> void:
	if dead:
		return
	state = State.FIRING
	var aim_point := get_global_mouse_position() if debug_aim == Vector2.INF else debug_aim
	var aim := aim_point - _hook_origin()
	if aim.length() < 4.0:
		aim = Vector2(facing, 0.0)
	hook_dir = aim.normalized()
	hook_start = _hook_origin()
	hook_tip = hook_start
	hook_sprite.visible = true
	sfx("sfx_hook", -3.0)


## 给自动测试 / 以后做 AI 用：朝指定世界坐标出钩
func fire_at(world_point: Vector2) -> void:
	debug_aim = world_point
	_fire()


func _cancel() -> void:
	if state == State.NORMAL:
		return
	var was_pinned := state == State.PINNED
	state = State.NORMAL
	if was_pinned:
		velocity = Vector2(0.0, 60.0)
	else:
		velocity *= 0.35
	_update_rope()


func _update_hook_flight(delta: float) -> void:
	var step := HOOK_SPEED * delta
	rc.position = hook_tip
	rc.target_position = hook_dir * step
	rc.force_raycast_update()

	if rc.is_colliding():
		var col := rc.get_collider()
		hook_tip = rc.get_collision_point()

		# ★ 大前提：先撞到恶龙/怪物就结算伤害并立刻收钩。
		#   射线在这里 return，永远不会继续延伸到它后方的墙 —— 不能「一钩两用」。
		if col != null and col is Node and col.is_in_group("hittable") and col.has_method("take_hit"):
			col.take_hit(HOOK_DAMAGE, "hook")
			hook_hit.emit(col, HOOK_DAMAGE)
			sfx("sfx_hit")
			state = State.NORMAL
			return

		var n: Vector2 = rc.get_collision_normal()
		if abs(n.x) > 0.7:              # 垂直墙面 → 拉过去
			anchor = hook_tip
			state = State.PULLING
			pull_stuck = 0.0
			pull_last_dist = INF
		else:                            # 地面 / 天花板 → 收回
			state = State.NORMAL
		return

	hook_tip += hook_dir * step
	if hook_tip.distance_to(hook_start) >= HOOK_MAX_DIST:
		state = State.NORMAL


func _pin() -> void:
	state = State.PINNED
	rc.position = anchor - hook_dir * 6.0
	rc.target_position = hook_dir * 14.0
	rc.force_raycast_update()
	var wall_n := Vector2(-hook_dir.x, 0.0)
	if rc.is_colliding():
		var n := rc.get_collision_normal()
		if abs(n.x) > 0.7:
			wall_n = n

	hook_tip = anchor
	pinned_pos = anchor + wall_n * PIN_GAP
	position = pinned_pos
	velocity = Vector2.ZERO
	_face(-1.0 if wall_n.x > 0.0 else 1.0)
	sfx("sfx_pin", -4.0)


func _update_rope() -> void:
	if rope == null or hook_sprite == null:
		return
	if state == State.NORMAL:
		if rope.points.size() > 0:
			rope.points = PackedVector2Array()
		hook_sprite.visible = false
		return
	rope.points = PackedVector2Array([_hook_origin(), hook_tip])
	hook_sprite.position = hook_tip
	hook_sprite.rotation = hook_dir.angle()


func _hook_origin() -> Vector2:
	return position + Vector2(6.0 if facing > 0.0 else -6.0, -6.0)


# ---------------------------------------------------------------
# 战斗：右键普攻 / 受伤
# ---------------------------------------------------------------
func attack() -> void:
	if attack_cd > 0.0 or dead:
		return
	attack_cd = ATTACK_CD
	sfx("sfx_swing", -2.0)
	if slash_sprite != null:
		slash_sprite.visible = true
		slash_sprite.position = Vector2(13.0 * facing, -6.0)
		slash_sprite.flip_h = facing < 0.0

	var hit := false
	for n in get_tree().get_nodes_in_group("hittable"):
		if not is_instance_valid(n):
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		var to: Vector2 = n.global_position - global_position
		var reach := ATTACK_REACH + (26.0 if n.is_in_group("boss") else 4.0)
		if to.length() > reach:
			continue
		if to.x * facing < -8.0:              # 必须在身前（略放宽）
			continue
		if n.has_method("take_hit"):
			n.take_hit(ATTACK_DAMAGE, "sword")
			hit = true
	if hit:
		sfx("sfx_hit")


func take_damage(amount: int = 1) -> void:
	if dead or frozen or invuln > 0.0:
		return
	hp = max(hp - amount, 0)
	invuln = IFRAME
	sfx("sfx_hurt", 1.0)
	damaged.emit()
	hp_changed.emit(hp, MAX_HP)
	if hp <= 0:
		dead = true
		velocity = Vector2.ZERO
		died.emit()


# 被尖刺扎到时由 Spike 调用（无尽模式用）
func respawn() -> void:
	state = State.NORMAL
	velocity = Vector2.ZERO
	position = spawn
	coyote = 0.0
	jump_buffer = 0.0
	_update_rope()
	respawned.emit()


func _face(dir: float) -> void:
	facing = 1.0 if dir > 0.0 else -1.0
	if sprite == null:
		return
	sprite.flip_h = facing < 0.0

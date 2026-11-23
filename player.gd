extends CharacterBody2D
## 玩家：基础移动 + 跳跃 + 钩锁状态机
## 钩锁四态：NORMAL（自由）→ FIRING（钩爪飞行）→ PULLING（被拉向墙）→ PINNED（钉在墙上）

signal respawned          # 被尖刺扎回出生点时发出，供关卡统计失误

# ===== 基础移动参数 =====
const SPEED = 300.0            # 水平速度
const JUMP_VELOCITY = -400.0   # 起跳速度（负值 = 向上）
const COYOTE_TIME = 0.12       # 土狼时间：刚走出平台 0.12 秒内仍可起跳
const JUMP_BUFFER = 0.1        # 预输入：落地前 0.1 秒按的跳会在落地瞬间生效

# ===== 钩锁参数（手感旋钮都在这里）=====
const HOOK_SPEED = 900.0       # 钩爪飞行速度
const HOOK_MAX_DIST = 260.0    # 最大射程，超出自动收回
const PULL_SPEED = 700.0       # 被拉向锚点的速度
const ARRIVE_DIST = 14.0       # 距锚点多近算「到达墙面」
const PIN_GAP = 9.0            # 钉墙时身体离墙面的距离

# ===== 输入动作名（项目设置 → 输入映射）=====
const ACTION_LEFT := "move_left"
const ACTION_RIGHT := "move_right"
const ACTION_JUMP := "jump"
const ACTION_HOOK := "hook"
const ACTION_CANCEL := "hook_cancel"

# 钩锁状态机
enum State { NORMAL, FIRING, PULLING, PINNED }

var state: int = State.NORMAL
var gravity: float = 980.0
var coyote := 0.0
var jump_buffer := 0.0
var facing := 1.0
var spawn := Vector2.ZERO

## 关卡在 READY / 结算阶段把它设为 true，玩家就完全不动
var frozen := false

## 调试 / 自动测试用：设成一个世界坐标，出钩就朝它而不是朝鼠标（Vector2.INF = 用鼠标）
var debug_aim := Vector2.INF

# 钩锁数据（全部为世界坐标）
var hook_tip := Vector2.ZERO      # 钩爪当前位置
var hook_start := Vector2.ZERO    # 本次出钩起点
var hook_dir := Vector2.ZERO      # 出钩方向（指向鼠标）
var anchor := Vector2.ZERO        # 命中的墙面锚点
var pinned_pos := Vector2.ZERO    # 钉在墙上的固定位置

# 视觉/探测节点：挂在世界层，用世界坐标
var rope: Line2D
var hook_sprite: Sprite2D
var rc: RayCast2D

@onready var sprite: Node = get_node_or_null("Sprite2D") if has_node("Sprite2D") else get_node_or_null("AnimatedSprite2D")


func _ready() -> void:
	if ProjectSettings.has_setting("physics/2d/default_gravity"):
		gravity = ProjectSettings.get_setting("physics/2d/default_gravity")
	add_to_group("player")
	spawn = position
	_ensure_actions()

	# 绳索（全屏画在世界层，所以挂在父节点上）
	rope = Line2D.new()
	rope.width = 2.0
	rope.default_color = Color(0.94, 0.71, 0.16)
	rope.z_index = 5
	get_parent().call_deferred("add_child", rope)

	# 钩爪头
	hook_sprite = Sprite2D.new()
	hook_sprite.texture = preload("res://sprites/hook.png")
	hook_sprite.z_index = 6
	get_parent().call_deferred("add_child", hook_sprite)

	# 射线：只检测第 2 物理层（可钩墙）
	rc = RayCast2D.new()
	rc.enabled = true
	rc.collision_mask = 2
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
	_bind(ACTION_CANCEL, [KEY_S])

	# 鼠标：左键出钩、右键取消
	_bind_mouse(ACTION_HOOK, MOUSE_BUTTON_LEFT)
	_bind_mouse(ACTION_CANCEL, MOUSE_BUTTON_RIGHT)


func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	elif not InputMap.action_get_events(action).is_empty():
		return                 # 你已经配过了，优先用你的设置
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


func _physics_process(delta: float) -> void:
	if frozen:
		velocity = Vector2.ZERO
		return

	jump_buffer = max(jump_buffer - delta, 0.0)

	# 【出钩】任何时候按 J / 左键 = 解除当前钩锁状态并重新朝鼠标出钩
	# 所以钩中、被拉、钉在墙上时都能二次出钩
	if Input.is_action_just_pressed(ACTION_HOOK):
		_fire()

	# 【取消】右键 / S：立刻松钩
	# 飞行中撤销、拉拽中松脱、钉墙时脱离墙面往下掉
	if Input.is_action_just_pressed(ACTION_CANCEL):
		_cancel()

	match state:
		State.PINNED:
			# 钉在墙上：重力关闭、位置锁定、绳索保留
			# A/D 只改变朝向，不改变位置；真正解锁靠下一次出钩或取消
			velocity = Vector2.ZERO
			var d := Input.get_axis(ACTION_LEFT, ACTION_RIGHT)
			if abs(d) > 0.0:
				_face(1.0 if d > 0.0 else -1.0)
			position = pinned_pos

		State.PULLING:
			var to_anchor := anchor - position
			velocity = to_anchor.normalized() * PULL_SPEED
			if abs(velocity.x) > 1.0:
				_face(1.0 if velocity.x > 0.0 else -1.0)
			move_and_slide()
			if to_anchor.length() < ARRIVE_DIST:
				_pin()
			elif is_on_wall() and to_anchor.length() < 60.0:
				_pin()

		_:
			# NORMAL / FIRING：身体照常跑跳（钩爪飞行途中仍可操作）
			if is_on_floor():
				coyote = COYOTE_TIME
			else:
				coyote = max(coyote - delta, 0.0)
				velocity.y += gravity * delta

			if Input.is_action_just_pressed(ACTION_JUMP):
				jump_buffer = JUMP_BUFFER
			if jump_buffer > 0.0 and (is_on_floor() or coyote > 0.0):
				velocity.y = JUMP_VELOCITY
				jump_buffer = 0.0
				coyote = 0.0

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


# ===== 出钩：方向由鼠标位置决定 =====
func _fire() -> void:
	state = State.FIRING
	var aim_point := get_global_mouse_position() if debug_aim == Vector2.INF else debug_aim
	var aim := aim_point - _hook_origin()
	if aim.length() < 4.0:              # 光标正好压在身上时，退化为面朝方向
		aim = Vector2(facing, 0.0)
	hook_dir = aim.normalized()
	hook_start = _hook_origin()
	hook_tip = hook_start
	hook_sprite.visible = true


# ===== 取消出钩：右键 / S =====
func _cancel() -> void:
	if state == State.NORMAL:
		return
	var was_pinned := state == State.PINNED
	state = State.NORMAL
	if was_pinned:
		velocity = Vector2(0.0, 60.0)   # 松钩后自然下落
	else:
		velocity *= 0.35                # 拉拽中取消：削掉大部分冲量，但不硬停
	_update_rope()


# ===== 钩爪飞行：用一小段射线逐帧推进，避免穿墙 =====
func _update_hook_flight(delta: float) -> void:
	var step := HOOK_SPEED * delta
	rc.position = hook_tip
	rc.target_position = hook_dir * step
	rc.force_raycast_update()

	if rc.is_colliding():
		var n: Vector2 = rc.get_collision_normal()
		if abs(n.x) > 0.7:              # 法线接近水平 → 命中垂直墙面，钩得住
			anchor = rc.get_collision_point()
			hook_tip = anchor
			state = State.PULLING
		else:                            # 打在地面 / 天花板 → 收回
			state = State.NORMAL
		return

	hook_tip += hook_dir * step
	if hook_tip.distance_to(hook_start) >= HOOK_MAX_DIST:
		state = State.NORMAL             # 超出射程 → 收回


# ===== 到达墙面：钩锁不消失，角色钉在墙上 =====
func _pin() -> void:
	state = State.PINNED

	# 从锚点向墙内补一发短射线，取墙面法线用于把身体贴在墙外侧
	rc.position = anchor - hook_dir * 6.0
	rc.target_position = hook_dir * 14.0
	rc.force_raycast_update()
	var wall_n := Vector2(-hook_dir.x, 0.0)
	if rc.is_colliding():
		var n := rc.get_collision_normal()
		if abs(n.x) > 0.7:
			wall_n = n

	hook_tip = anchor                    # 钩爪仍留在墙上
	pinned_pos = anchor + wall_n * PIN_GAP
	position = pinned_pos
	velocity = Vector2.ZERO
	# 面朝墙面：绳从胸口指向墙，视觉上更自然
	_face(-1.0 if wall_n.x > 0.0 else 1.0)


# ===== 绳索 / 钩爪视觉 =====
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


# 被尖刺扎到时由 Spike 调用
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
	if "flip_h" in sprite:
		sprite.flip_h = facing < 0.0

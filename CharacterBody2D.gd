extends CharacterBody2D

# ===== 基础移动参数 =====
const SPEED = 300.0            # 水平速度
const JUMP_VELOCITY = -400.0   # 起跳速度（负值 = 向上）
const COYOTE_TIME = 0.12       # 土狼时间：刚走出平台 0.12 秒内仍可起跳
const JUMP_BUFFER = 0.1        # 预输入：落地前 0.1 秒按的跳会在落地瞬间生效

# ===== 钩锁参数（手感旋钮都在这里）=====
const HOOK_SPEED = 900.0       # 钩爪飞行速度
const HOOK_MAX_DIST = 260.0    # 最大射程，超过程度自动收回
const PULL_SPEED = 700.0       # 被拉向锚点的速度
const ARRIVE_DIST = 14.0       # 距锚点多近算「到达墙面」
const PIN_GAP = 9.0            # 钉墙时身体离墙面的距离

# ===== 输入动作名（项目设置 → 输入映射）=====
const ACTION_LEFT := "move_left"
const ACTION_RIGHT := "move_right"
const ACTION_JUMP := "jump"
const ACTION_HOOK := "hook"

# 钩锁状态机
enum State { NORMAL, FIRING, PULLING, PINNED }

var state: int = State.NORMAL
var gravity: float = 980.0
var coyote := 0.0
var jump_buffer := 0.0
var facing := 1.0
var spawn := Vector2.ZERO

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

	# 绳索
	rope = Line2D.new()
	rope.width = 2.0
	rope.default_color = Color(0.94, 0.71, 0.16)
	get_parent().call_deferred("add_child", rope)

	# 钩爪头
	hook_sprite = Sprite2D.new()
	hook_sprite.texture = preload("res://sprites/hook.png")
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

	# 鼠标左键同样可以出钩
	var mouse_ev := InputEventMouseButton.new()
	mouse_ev.button_index = MOUSE_BUTTON_LEFT
	if not InputMap.action_has_event(ACTION_HOOK, mouse_ev):
		InputMap.action_add_event(ACTION_HOOK, mouse_ev)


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


func _physics_process(delta: float) -> void:
	jump_buffer = max(jump_buffer - delta, 0.0)

	# 【出钩】任何时候按 J / 左键 = 解除当前钩锁状态并重新朝鼠标出钩
	# 所以钩中、被拉、钉在墙上时都能二次出钩
	if Input.is_action_just_pressed(ACTION_HOOK):
		_fire()

	match state:
		State.PINNED:
			# 钉在墙上：重力关闭、位置锁定、绳索保留
			# A/D 只改变朝向，不改变位置；真正解锁靠下一次出钩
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
	var aim := get_global_mouse_position() - _hook_origin()
	if aim.length() < 4.0:              # 光标正好压在身上时，退化为面朝方向
		aim = Vector2(facing, 0.0)
	hook_dir = aim.normalized()
	hook_start = _hook_origin()
	hook_tip = hook_start
	hook_sprite.visible = true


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
	_face(1.0 if wall_n.x < 0.0 else -1.0)   # 面朝墙面，绳从胸口自然出发


# ===== 绳索 / 钩爪视觉 =====
func _update_rope() -> void:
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


func _face(dir: float) -> void:
	facing = 1.0 if dir > 0.0 else -1.0
	if sprite == null:
		return
	if "flip_h" in sprite:
		sprite.flip_h = facing < 0.0

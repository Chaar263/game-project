extends CanvasLayer
## 游戏内 UI（两个模式共用）
##
## 无尽模式：左上宝石、右上计时、开始面板、结算面板（旧接口保持不变）
## 剧情模式：左上三格血、顶部高度进度 / 恶龙血条、右上计时、底部对话框、胜利/失败结算
## 全部用代码搭建，改配色 / 字号只要动下面的常量

const FONT_PATH := "res://fonts/pixel-zh.ttf"

const COL_BG := Color(0.08, 0.06, 0.11, 0.96)
const COL_LINE := Color("f0b429")
const COL_TEXT := Color("f4eef8")
const COL_DIM := Color("a091b0")
const COL_GEM := Color("63e08a")
const COL_RED := Color("e84658")
const COL_BAR_BG := Color(0.20, 0.15, 0.28)

const PANEL_W := 214.0
const PANEL_H_READY := 100.0
const PANEL_H_RESULT := 128.0

var root: Control
var gem_panel: Panel
var gem_label: Label
var time_label: Label

var heart_root: Control
var hearts: Array = []
var hp_label: Label

var height_panel: Panel
var height_label: Label
var height_fill: ColorRect
var boss_panel: Panel
var boss_label: Label
var boss_fill: ColorRect

var hint_label: Label
var _hint_time := 0.0

var dialog_panel: Panel
var dlg_speaker: Label
var dlg_body: Label
var dlg_next: Label
var dialog_active := false
var _dialog_lines: Array = []
var _dialog_idx := 0

var ready_panel: Panel
var title_label: Label
var ready_best: Label

var result_panel: Panel
var res_rank: Label
var res_new: Label
var res_time: Label
var res_stat: Label

var _vw := 320.0
var _vh := 180.0
var _theme: Theme


func _ready() -> void:
	layer = 10
	var vs := get_viewport().get_visible_rect().size
	if vs.x > 0.0:
		_vw = vs.x
		_vh = vs.y

	_theme = Theme.new()
	var font := _load_font()
	if font != null:
		_theme.default_font = font
	_theme.default_font_size = 12

	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme
	add_child(root)

	_build_chips()
	_build_story_widgets()
	_build_ready()
	_build_result()
	_build_dialog()
	_build_hint()


func _process(delta: float) -> void:
	if _hint_time > 0.0:
		_hint_time -= delta
		if _hint_time <= 0.0:
			hint_label.visible = false


# ===============================================================
# 对外接口 · 无尽模式（level.gd 使用，签名保持兼容）
# ===============================================================
func setup(title: String, total: int, best: float) -> void:
	title_label.text = title
	ready_best.text = "最佳记录 " + fmt_time(best) if best > 0.0 else "还没有记录"
	update_gems(0, total)
	update_timer(0.0)
	gem_panel.visible = true


func update_gems(got: int, total: int) -> void:
	gem_label.text = "宝石 %d/%d" % [got, total]


func update_timer(t: float) -> void:
	time_label.text = fmt_time(t)


func hide_ready() -> void:
	ready_panel.visible = false


func show_result(t: float, got: int, total: int, deaths: int, rank: String, is_new: bool, best: float) -> void:
	ready_panel.visible = false
	result_panel.visible = true
	res_rank.text = rank
	res_new.text = "新纪录！" if is_new else "最佳 " + fmt_time(best)
	res_time.text = "用时 " + fmt_time(t)
	res_stat.text = "宝石 %d/%d    失误 %d" % [got, total, deaths]


# ===============================================================
# 对外接口 · 剧情模式（story.gd 使用）
# ===============================================================
func setup_story(title: String) -> void:
	title_label.text = title
	ready_panel.visible = false
	gem_panel.visible = false
	heart_root.visible = true
	height_panel.visible = true
	set_hp(3, 3)
	set_height(0.0, 100.0)
	update_timer(0.0)


func set_hp(hp: int, max_hp: int) -> void:
	for i in range(hearts.size()):
		var h: TextureRect = hearts[i]
		if i < max_hp:
			h.visible = true
			h.modulate = Color(1, 1, 1, 1) if i < hp else Color(0.30, 0.26, 0.36, 1)
		else:
			h.visible = false


func set_height(m: float, target: float) -> void:
	height_label.text = "高度 %03d/%03dm" % [int(m), int(target)]
	var w: float = 120.0 * max(0.0, min(1.0, m / max(1.0, target)))
	height_fill.size.x = w


func show_boss(max_hp: int) -> void:
	height_panel.visible = false
	boss_panel.visible = true
	set_boss(max_hp, max_hp, 1)


func set_boss(hp: int, max_hp: int, phase: int) -> void:
	var names := {1: "一", 2: "二", 3: "三"}
	boss_label.text = "恶龙 · 第%s阶段  %d/%d" % [names.get(phase, "一"), hp, max_hp]
	boss_fill.size.x = 152.0 * max(0.0, float(hp) / max(1.0, float(max_hp)))


func hide_boss() -> void:
	boss_panel.visible = false


## 阶段切换的无文字反馈：BOSS 血条闪一下金色再回到红色
## （替代原来弹在屏幕下方的提示词）
func flash_boss() -> void:
	if boss_fill == null:
		return
	var tw := create_tween()
	tw.tween_property(boss_fill, "color", Color("ffd45a"), 0.10)
	tw.tween_property(boss_fill, "color", COL_RED, 0.30)


func show_hint(text: String, seconds: float = 2.6) -> void:
	hint_label.text = text
	hint_label.visible = true
	_hint_time = seconds


func show_dialog(speaker: String, lines: Array) -> void:
	hint_label.visible = false
	_hint_time = 0.0
	_dialog_lines = lines
	_dialog_idx = 0
	dialog_active = true
	dialog_panel.visible = true
	dlg_speaker.text = speaker
	_refresh_dialog()


## 返回 true = 还有下一句；false = 这段对话讲完了
func advance_dialog() -> bool:
	if not dialog_active:
		return false
	_dialog_idx += 1
	if _dialog_idx >= _dialog_lines.size():
		dialog_active = false
		dialog_panel.visible = false
		return false
	_refresh_dialog()
	return true


func _refresh_dialog() -> void:
	dlg_body.text = str(_dialog_lines[_dialog_idx])
	dlg_next.text = "空格 继续   %d/%d" % [_dialog_idx + 1, _dialog_lines.size()]


func show_story_result(t: float, hp: int, max_hp: int, deaths: int) -> void:
	ready_panel.visible = false
	result_panel.visible = true
	dialog_panel.visible = false
	hint_label.visible = false
	_hint_time = 0.0
	res_rank.text = "勇者"
	res_new.text = "救出公主 · 通关！"
	res_time.text = "用时 " + fmt_time(t)
	res_stat.text = "剩余生命 %d/%d    受伤 %d 次" % [hp, max_hp, deaths]


func show_fail() -> void:
	ready_panel.visible = false
	result_panel.visible = true
	dialog_panel.visible = false
	hint_label.visible = false
	_hint_time = 0.0
	res_rank.text = "败"
	res_new.text = "被恶龙击退了…"
	res_time.text = "再来一次吧"
	res_stat.text = "按 R 重来　按 T 返回标题"


static func fmt_time(t: float) -> String:
	var m := int(t) / 60
	var s := t - float(m) * 60.0
	return "%02d:%05.2f" % [m, s]


# ===============================================================
# 搭建
# ===============================================================
func _build_chips() -> void:
	gem_panel = _panel(Vector2(4, 4), Vector2(72, 18), 1)
	gem_label = _label(gem_panel, "宝石 0/0", Vector2.ZERO, Vector2(72, 18), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)

	var tp := Vector2(74, 18)
	var time_p := _panel(Vector2(_vw - tp.x - 4.0, 4), tp, 1)
	time_label = _label(time_p, "00:00.00", Vector2.ZERO, tp, 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)


func _build_story_widgets() -> void:
	heart_root = Control.new()
	heart_root.position = Vector2(4, 4)
	heart_root.size = Vector2(100, 18)
	heart_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(heart_root)

	var life_lbl := _label(heart_root, "生命", Vector2(0, 0), Vector2(26, 14), 11, COL_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	life_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var tex := load("res://sprites/heart.png")
	for i in range(3):
		var h := TextureRect.new()
		h.texture = tex
		h.position = Vector2(26 + i * 12, 2)
		h.size = Vector2(9, 9)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heart_root.add_child(h)
		hearts.append(h)
	heart_root.visible = false

	# 高度进度（攀爬阶段）：面板加高 + 文字顶对齐，避免像素字被上边框裁掉
	height_panel = _panel(Vector2(96, 4), Vector2(128, 28), 1)
	height_label = _label(height_panel, "高度 000/100m", Vector2(0, 1), Vector2(128, 15), 11, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	height_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_rect(height_panel, Vector2(4, 19), Vector2(120, 5), COL_BAR_BG)
	height_fill = _rect(height_panel, Vector2(4, 19), Vector2(0, 5), COL_GEM)
	height_panel.visible = false

	# 恶龙血条（BOSS 阶段）：夹在左侧心格与右侧计时之间，互不遮挡
	boss_panel = _panel(Vector2(72, 4), Vector2(164, 28), 1)
	boss_label = _label(boss_panel, "恶龙 · 第一阶段", Vector2(0, 1), Vector2(164, 15), 11, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	boss_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_rect(boss_panel, Vector2(6, 19), Vector2(152, 5), COL_BAR_BG)
	boss_fill = _rect(boss_panel, Vector2(6, 19), Vector2(152, 5), COL_RED)
	boss_panel.visible = false


func _build_dialog() -> void:
	var size := Vector2(300, 52)
	dialog_panel = _panel(Vector2((_vw - size.x) * 0.5, _vh - size.y - 6), size, 2)
	dialog_panel.visible = false
	dlg_speaker = _label(dialog_panel, "", Vector2(8, 3), Vector2(120, 14), 12, COL_LINE, HORIZONTAL_ALIGNMENT_LEFT)
	dlg_body = _label(dialog_panel, "", Vector2(8, 18), Vector2(284, 20), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	dlg_next = _label(dialog_panel, "", Vector2(0, 38), Vector2(300, 12), 11, COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func _build_hint() -> void:
	hint_label = _label(root, "", Vector2(10, 140), Vector2(_vw - 20, 16), 12, COL_LINE, HORIZONTAL_ALIGNMENT_CENTER)
	hint_label.visible = false


func _build_ready() -> void:
	var size := Vector2(PANEL_W, PANEL_H_READY)
	ready_panel = _panel(_center(size), size, 2)
	title_label = _label(ready_panel, "钩锁试炼", Vector2(0, 6), Vector2(PANEL_W, 20), 16, COL_LINE, HORIZONTAL_ALIGNMENT_CENTER)
	ready_best = _label(ready_panel, "", Vector2(0, 28), Vector2(PANEL_W, 14), 12, COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_label(ready_panel, "AD 移动　空格 跳跃", Vector2(0, 46), Vector2(PANEL_W, 14), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_label(ready_panel, "左键/J 出钩　右键 普攻", Vector2(0, 62), Vector2(PANEL_W, 14), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_label(ready_panel, "S/Q 取消钩锁　按 空格 开始", Vector2(0, 78), Vector2(PANEL_W, 14), 11, COL_GEM, HORIZONTAL_ALIGNMENT_CENTER)


func _build_result() -> void:
	var size := Vector2(PANEL_W, PANEL_H_RESULT)
	result_panel = _panel(_center(size), size, 2)
	result_panel.visible = false
	_label(result_panel, "结算", Vector2(0, 5), Vector2(PANEL_W, 14), 12, COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	res_rank = _label(result_panel, "A", Vector2(0, 20), Vector2(PANEL_W, 32), 24, COL_LINE, HORIZONTAL_ALIGNMENT_CENTER)
	res_new = _label(result_panel, "", Vector2(0, 56), Vector2(PANEL_W, 14), 12, COL_GEM, HORIZONTAL_ALIGNMENT_CENTER)
	res_time = _label(result_panel, "", Vector2(0, 72), Vector2(PANEL_W, 14), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	res_stat = _label(result_panel, "", Vector2(0, 88), Vector2(PANEL_W, 14), 11, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_label(result_panel, "按 R 重来　按 T 返回标题", Vector2(0, 106), Vector2(PANEL_W, 14), 11, COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func _center(size: Vector2) -> Vector2:
	return ((Vector2(_vw, _vh) - size) * 0.5).floor()


func _panel(pos: Vector2, size: Vector2, border: int) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _panel_style(border))
	root.add_child(p)
	return p


func _panel_style(border: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_BG
	sb.border_color = COL_LINE
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(0)
	return sb


func _rect(parent: Control, pos: Vector2, size: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _label(parent: Control, text: String, pos: Vector2, size: Vector2, fs: int, col: Color, align: int) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	# 行高要留够，否则 11/12px 像素字会被 Label 上下裁掉一截
	l.size = Vector2(size.x, max(size.y, float(fs) + 4.0))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 像素字体：关掉抗锯齿与次像素定位，12px 下才是硬边像素而不是灰边
func _load_font() -> Font:
	if not ResourceLoader.exists(FONT_PATH):
		return null
	var f = load(FONT_PATH)
	if f is FontFile:
		var ff := f as FontFile
		ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		ff.hinting = TextServer.HINTING_NONE
	return f

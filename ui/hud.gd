extends CanvasLayer
## 游戏内 UI：左上宝石计数、右上计时、开始提示、结算面板
## 全部用代码搭建，改配色 / 字号只要动下面的常量

const FONT_PATH := "res://fonts/pixel-zh.ttf"

const COL_BG := Color(0.08, 0.06, 0.11, 0.96)
const COL_LINE := Color("f0b429")
const COL_TEXT := Color("f4eef8")
const COL_DIM := Color("a091b0")
const COL_GEM := Color("63e08a")

const PANEL_W := 214.0
const PANEL_H_READY := 100.0
const PANEL_H_RESULT := 128.0

var root: Control
var title_label: Label
var gem_label: Label
var time_label: Label

var ready_panel: Panel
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
	_build_ready()
	_build_result()


# ---------------------------------------------------------------
# 对外接口（由 level.gd 调用）
# ---------------------------------------------------------------
func setup(title: String, total: int, best: float) -> void:
	title_label.text = title
	if best > 0.0:
		ready_best.text = "最佳记录 " + fmt_time(best)
	else:
		ready_best.text = "还没有记录"
	update_gems(0, total)
	update_timer(0.0)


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


static func fmt_time(t: float) -> String:
	var m := int(t) / 60
	var s := t - float(m) * 60.0
	return "%02d:%05.2f" % [m, s]


# ---------------------------------------------------------------
# 搭建
# ---------------------------------------------------------------
func _build_chips() -> void:
	var gp := _panel(Vector2(4, 4), Vector2(72, 18), 1)
	gem_label = _label(gp, "宝石 0/0", Vector2.ZERO, Vector2(72, 18), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)

	var tp := Vector2(74, 18)
	var time_p := _panel(Vector2(_vw - tp.x - 4.0, 4), tp, 1)
	time_label = _label(time_p, "00:00.00", Vector2.ZERO, tp, 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)


func _build_ready() -> void:
	var size := Vector2(PANEL_W, PANEL_H_READY)
	ready_panel = _panel(_center(size), size, 2)

	title_label = _label(ready_panel, "钩锁试炼", Vector2(0, 6), Vector2(PANEL_W, 20), 16, COL_LINE, HORIZONTAL_ALIGNMENT_CENTER)
	ready_best = _label(ready_panel, "", Vector2(0, 28), Vector2(PANEL_W, 14), 12, COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_label(ready_panel, "AD 移动　空格 跳跃", Vector2(0, 48), Vector2(PANEL_W, 14), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_label(ready_panel, "J 或 左键 出钩　右键 取消", Vector2(0, 64), Vector2(PANEL_W, 14), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_label(ready_panel, "按 空格 开始", Vector2(0, 82), Vector2(PANEL_W, 14), 12, COL_GEM, HORIZONTAL_ALIGNMENT_CENTER)


func _build_result() -> void:
	var size := Vector2(PANEL_W, PANEL_H_RESULT)
	result_panel = _panel(_center(size), size, 2)
	result_panel.visible = false

	_label(result_panel, "结算", Vector2(0, 6), Vector2(PANEL_W, 16), 14, COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	res_rank = _label(result_panel, "A", Vector2(0, 24), Vector2(PANEL_W, 34), 24, COL_LINE, HORIZONTAL_ALIGNMENT_CENTER)
	res_new = _label(result_panel, "", Vector2(0, 60), Vector2(PANEL_W, 14), 12, COL_GEM, HORIZONTAL_ALIGNMENT_CENTER)
	res_time = _label(result_panel, "", Vector2(0, 76), Vector2(PANEL_W, 14), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	res_stat = _label(result_panel, "", Vector2(0, 92), Vector2(PANEL_W, 14), 12, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_label(result_panel, "按 R 或 空格 重来", Vector2(0, 106), Vector2(PANEL_W, 14), 12, COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)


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


func _label(parent: Control, text: String, pos: Vector2, size: Vector2, fs: int, col: Color, align: int) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = size
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 像素字体：关掉抗锯齿与次像素定位，12px 下才会是硬边像素而不是灰边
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

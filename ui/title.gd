extends CanvasLayer
## DEVILTOWER 标题菜单 · 8-bit 恶魔塔风格大标题 + 双模式入口
## 剧情模式：登上 100m 塔顶，勇者斗恶龙
## 无尽模式：收集全部宝石，挑战最快用时

const STORY := "res://levels/level_story.tscn"
const ENDLESS := "res://levels/level_endless.tscn"
const FONT_PATH := "res://fonts/pixel-zh.ttf"

const GOLD := Color("f0b429")
const CREAM := Color("f4eef8")
const DIM := Color("a091b0")

var index := 0
var root: Control
var opts: Array = []
var opt_labels: Array = []
var desc: Label

const NAMES := ["剧情模式  STORY", "无尽模式  ENDLESS"]
const DESCS := [
	"登上 100m 塔顶 · 勇者斗恶龙 · 救出公主",
	"收集全部宝石 · 挑战最快用时",
]


func _ready() -> void:
	layer = 10
	_build()
	_refresh()
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play_bgm"):
		a.play_bgm("bgm_climb", -13.0)


func _build() -> void:
	# 暗黑尖塔背景（取长图中段，按 1:1 原生像素显示）
	var bg := Sprite2D.new()
	bg.texture = preload("res://sprites/tower_bg.png")
	bg.region_enabled = true
	bg.region_rect = Rect2(0, 86, 320, 180)
	bg.centered = false
	bg.z_index = -10
	add_child(bg)

	var shade := ColorRect.new()
	shade.position = Vector2.ZERO
	shade.size = Vector2(320, 180)
	shade.color = Color(0.05, 0.03, 0.09, 0.42)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var theme := Theme.new()
	var f := _load_font()
	if f != null:
		theme.default_font = f
	theme.default_font_size = 12
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	add_child(root)

	# 大标题：8 向描边 + 金色本体 + 左上高光，做出 8bit 立体字
	var title_pos := Vector2(0, 22)
	var title_size := Vector2(320, 42)
	for o in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2),
			Vector2(-2, -2), Vector2(-2, 2), Vector2(2, -2), Vector2(2, 2)]:
		_label("DEVILTOWER", title_pos + o, title_size, 30, Color(0.10, 0.05, 0.16), HORIZONTAL_ALIGNMENT_CENTER)
	_label("DEVILTOWER", title_pos + Vector2(0, 2), title_size, 30, Color(0.45, 0.20, 0.12), HORIZONTAL_ALIGNMENT_CENTER)
	_label("DEVILTOWER", title_pos, title_size, 30, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_label("DEVILTOWER", title_pos + Vector2(-1, -1), title_size, 30, Color("ffe08a"), HORIZONTAL_ALIGNMENT_CENTER)

	_label("暗黑尖塔 · 勇者斗恶龙", Vector2(0, 62), Vector2(320, 14), 12, CREAM, HORIZONTAL_ALIGNMENT_CENTER)

	for i in range(2):
		var p := Panel.new()
		p.position = Vector2(53, 84 + i * 30)
		p.size = Vector2(214, 26)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(p)
		opts.append(p)
		var l := Label.new()
		l.text = ""
		l.position = Vector2.ZERO
		l.size = Vector2(214, 26)
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", CREAM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(l)
		opt_labels.append(l)

	desc = _label("", Vector2(10, 138), Vector2(300, 14), 11, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_label("AD / 方向键 选择　空格 确认　或 鼠标点击", Vector2(10, 156), Vector2(300, 14), 11, CREAM, HORIZONTAL_ALIGNMENT_CENTER)


func _refresh() -> void:
	for i in range(2):
		var sel := i == index
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.07, 0.16, 0.94) if sel else Color(0.07, 0.05, 0.11, 0.88)
		sb.border_color = GOLD if sel else Color(0.32, 0.26, 0.42)
		sb.set_border_width_all(2 if sel else 1)
		sb.set_corner_radius_all(0)
		opts[i].add_theme_stylebox_override("panel", sb)
		opt_labels[i].text = (">  " if sel else "   ") + NAMES[i]
		opt_labels[i].add_theme_color_override("font_color", GOLD if sel else CREAM)
	desc.text = DESCS[index]


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")
				or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
			index = 1 - index
			_refresh()
			_sfx("sfx_menu", -3.0)
	if event.is_action_pressed("ui_accept"):
		_confirm()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp: Vector2 = get_viewport().get_mouse_position()
		for i in range(2):
			var p: Panel = opts[i]
			if Rect2(p.position, p.size).has_point(mp):
				index = i
				_confirm()
				return


func _confirm() -> void:
	_sfx("sfx_jump", 0.0)
	get_tree().change_scene_to_file(STORY if index == 0 else ENDLESS)


func _label(text: String, pos: Vector2, size: Vector2, fs: int, col: Color, align: int) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(size.x, max(size.y, float(fs) + 4.0))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l


func _sfx(n: String, db: float = 0.0) -> void:
	var a := get_node_or_null("/root/Sfx")
	if a != null and a.has_method("play"):
		a.play(n, db)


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

extends Node
## 全局音频（Autoload 名 Sfx）
## 所有 WAV 由 tools/gen_assets.py 合成，代码里设置循环，不依赖 .import 的 loop 配置。
## 音效用一个 8 路播放器池，连续出钩/连击不会被打断。

const DIR := "res://audio/"

var _cache := {}
var _pool: Array = []
var _pool_i := 0
var _bgm: AudioStreamPlayer
var _bgm_name := ""


func _ready() -> void:
	for i in range(8):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_bgm = AudioStreamPlayer.new()
	_bgm.volume_db = -9.0
	add_child(_bgm)


func _stream(name: String) -> AudioStream:
	if not _cache.has(name):
		var path := DIR + name + ".wav"
		if not ResourceLoader.exists(path):
			return null
		_cache[name] = load(path)
	return _cache[name]


func play(name: String, volume_db: float = 0.0) -> void:
	var s := _stream(name)
	if s == null:
		return
	var p: AudioStreamPlayer = _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = s
	p.volume_db = volume_db
	p.play()


func play_bgm(name: String, volume_db: float = -9.0) -> void:
	if _bgm_name == name and _bgm.playing:
		return
	var src := _stream(name) as AudioStreamWAV
	if src == null:
		return
	var st := src.duplicate() as AudioStreamWAV
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = max(1, int(st.data.size() / 2) - 1)   # 16bit 单声道 → 2 字节/帧
	_bgm.stream = st
	_bgm.volume_db = volume_db
	_bgm.play()
	_bgm_name = name


func stop_bgm() -> void:
	_bgm.stop()
	_bgm_name = ""

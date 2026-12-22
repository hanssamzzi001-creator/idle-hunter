extends Node
## Player settings (설정 screen), kept apart from the game save so a data
## reset or a rebirth never touches them: music / effect volume, vibration,
## screen shake, picture quality and a 30 fps battery saver.

signal changed

const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["낮음", "보통", "높음"]
## 3D render scale per quality (low = 70%: phones that run hot).
const QUALITY_SCALE := [0.7, 0.85, 1.0]

var music := 0.6
var sfx := 0.8
var vibration := true
var shake := true
var quality := 1
var saver := false
## Crossroads auto pick (방치 중 갈림길): true = 감염 구역.
var cross_risky := false
## 층 상성 (balance 2026-12-22): in idle mode, take the gun that counters
## the floor's main zombie kind when that hits harder.
var counter_swap := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		music = clampf(float(cfg.get_value("s", "music", music)), 0.0, 1.0)
		sfx = clampf(float(cfg.get_value("s", "sfx", sfx)), 0.0, 1.0)
		vibration = bool(cfg.get_value("s", "vibration", vibration))
		shake = bool(cfg.get_value("s", "shake", shake))
		quality = clampi(int(cfg.get_value("s", "quality", quality)), 0, 2)
		saver = bool(cfg.get_value("s", "saver", saver))
		cross_risky = bool(cfg.get_value("s", "cross_risky", cross_risky))
		counter_swap = bool(cfg.get_value("s", "counter_swap", counter_swap))
	apply()


func set_value(key: String, value: Variant) -> void:
	set(key, value)
	apply()
	save()
	changed.emit()


func save() -> void:
	var cfg := ConfigFile.new()
	for k in ["music", "sfx", "vibration", "shake", "quality", "saver", "cross_risky", "counter_swap"]:
		cfg.set_value("s", k, get(k))
	cfg.save(PATH)


func apply() -> void:
	Engine.max_fps = 30 if saver else 60
	if has_node("/root/Sfx"):
		get_node("/root/Sfx").apply_volumes()


## Picture quality for the 3D view: render scale, and the flashlight's
## shadow only on 높음.
func apply_view(view: Object) -> void:
	if view == null:
		return
	view.set_render_scale(QUALITY_SCALE[quality])
	view.set_shadows(quality >= 1)


## A short buzz on phones (hurt, boss, rewards), if allowed.
func buzz(ms: int) -> void:
	if vibration:
		Input.vibrate_handheld(ms)


## Screen-shake strength (0 = off).
func shake_mult() -> float:
	return 1.0 if shake else 0.0


## The crossroads road picked when nobody answers the card.
func cross_danger() -> bool:
	return cross_risky

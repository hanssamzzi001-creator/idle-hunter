class_name PerfPanel
extends VBoxContainer
## Performance test overlay: live FPS, draw calls and triangles, plus
## quality switches (shadows, 3D resolution, frame cap, dark mode) so
## the game can be measured on real phones. Remove or hide before release.

var view: BattleView3D
var _info: Label
var _buttons: VBoxContainer
var _shadows := true
var _scales: Array[float] = [1.0, 0.75, 0.5]
var _scale_i := 0
var _fps_cap := 60
var _dark := true
var _shadow_btn: Button
var _scale_btn: Button
var _fps_btn: Button
var _dark_btn: Button
var _avg := 60.0


func _init(v: BattleView3D) -> void:
	view = v


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var toggle := Button.new()
	toggle.text = "화질"
	toggle.custom_minimum_size = Vector2(150, 56)
	toggle.pressed.connect(func() -> void: _buttons.visible = not _buttons.visible)
	add_child(toggle)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 20)
	_info.add_theme_color_override("font_color", Color.WHITE)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 6)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_info)
	_buttons = VBoxContainer.new()
	_buttons.visible = false
	add_child(_buttons)
	_shadow_btn = _add("", _toggle_shadows)
	_scale_btn = _add("", _cycle_scale)
	_fps_btn = _add("", _toggle_fps)
	_dark_btn = _add("", _toggle_dark)
	Engine.max_fps = _fps_cap
	_update_labels()
	# Command-line switches for screenshots: -- bright open noshadow
	var args := OS.get_cmdline_user_args()
	if "bright" in args:
		_toggle_dark()
	if "noshadow" in args:
		_toggle_shadows()
	if "half" in args:
		_scale_i = 1
		_cycle_scale()
	if "open" in args:
		_buttons.visible = true


func _add(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 56)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	_buttons.add_child(b)
	return b


func _toggle_shadows() -> void:
	_shadows = not _shadows
	view.set_shadows(_shadows)
	_update_labels()


func _cycle_scale() -> void:
	_scale_i = (_scale_i + 1) % _scales.size()
	view.set_render_scale(_scales[_scale_i])
	_update_labels()


func _toggle_fps() -> void:
	_fps_cap = 30 if _fps_cap == 60 else 60
	Engine.max_fps = _fps_cap
	_update_labels()


func _toggle_dark() -> void:
	_dark = not _dark
	view.set_dark(_dark)
	_update_labels()


func _update_labels() -> void:
	_shadow_btn.text = "그림자 " + ("켬" if _shadows else "끔")
	_scale_btn.text = "해상도 %d%%" % int(_scales[_scale_i] * 100)
	_fps_btn.text = "최대 %dfps" % _fps_cap
	_dark_btn.text = "어두운 모드 " + ("켬" if _dark else "끔")


func _process(delta: float) -> void:
	if delta > 0.0:
		_avg = lerpf(_avg, 1.0 / delta, 0.05) if Engine.time_scale >= 0.99 else _avg
	var calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_info.text = "%d fps\n그리기 %d회\n삼각형 %.1f만" % [roundi(_avg), int(calls), tris / 10000.0]

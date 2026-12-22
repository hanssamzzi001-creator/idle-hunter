class_name SettingsScreen
extends MenuScreen
## 설정: music / effect volume, vibration, screen shake, picture quality,
## 30 fps battery saver; replay the feature cards; sound and model credits.
## Everything applies at once (Settings autoload).

signal replay_cards

const ROW_H := 92.0
const CREDITS := "소리 (모두 CC0, 저작권 표시 필요 없음)\n· The Free Firearm Sound Library (OpenGameArt)\n· Zombies Sound Pack (OpenGameArt)\n· 100 CC0 SFX, 80 CC0 RPG SFX (rubberduck, OpenGameArt)\n· 배경음: Horror Loop, Insistent, Ambient Horror Track 01 (OpenGameArt)\n\n캐릭터·좀비: Mixamo\n장비 모델: Poly Haven, OpenGameArt, grab3d 등 CC0\n글꼴: Noto Sans KR (SIL OFL)"

var _rows: Control
var _credits := false
var _view: Object


func _init() -> void:
	super()
	_rows = Control.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(_rows, Vector2.ZERO, size)
	add_child(_rows)
	action.text = "닫기"
	action.pressed.connect(func() -> void:
		if _credits:
			_credits = false
			refresh()
		else:
			close_requested.emit())


func set_view(v: Object) -> void:
	_view = v


func refresh() -> void:
	for c in _rows.get_children():
		c.queue_free()
	var title := UiKit.label("만든 사람 · 출처" if _credits else "설정", 36)
	title.position = at(30, 132)
	_rows.add_child(title)
	action.text = "뒤로" if _credits else "닫기"
	# The round X already closes; the big button only shows as "뒤로" in credits.
	action.visible = _credits
	if _credits:
		var l := UiKit.label(CREDITS, 21, Color("cfcfd4"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiKit.place(l, at(30, 210), Vector2(660, 700))
		_rows.add_child(l)
		return
	var y := 200.0
	y = _slider("배경음악", "music", y)
	y = _slider("효과음", "sfx", y)
	y = _toggle("진동", "vibration", y)
	y = _toggle("화면 흔들림", "shake", y)
	y = _segment("화질", y)
	y = _toggle("절전 모드 (30fps)", "saver", y)
	y = _toggle("갈림길 자동: 감염 구역", "cross_risky", y)
	y = _toggle("방치 중 상성 총 자동 교체", "counter_swap", y)
	y = _link("기능 설명 다시 보기", y, func() -> void: replay_cards.emit())
	y = _link("만든 사람 · 사운드/모델 출처", y, func() -> void:
		_credits = true
		refresh())
	var v := UiKit.label("버전 %s (웹 테스트)" % (str(ProjectSettings.get_setting("application/config/version", "")) if str(ProjectSettings.get_setting("application/config/version", "")) != "" else "0.1"), 18, UiKit.DIM)
	v.position = at(30, y + 20)
	_rows.add_child(v)


func _row(text: String, y: float) -> Control:
	var r := Control.new()
	UiKit.place(r, at(24, y), Vector2(672, ROW_H))
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	_rows.add_child(r)
	var l := UiKit.label(text, 26)
	UiKit.place(l, Vector2(6, 0), Vector2(340, ROW_H))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(l)
	var line := ColorRect.new()
	line.color = Color("222228")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(line, Vector2(0, ROW_H - 2), Vector2(672, 2))
	r.add_child(line)
	return r


func _slider(text: String, key: String, y: float) -> float:
	var r := _row(text, y)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 5
	s.value = roundf(float(Settings.get(key)) * 100.0)
	for k in ["slider", "grabber_area", "grabber_area_highlight"]:
		var sb := UiKit.box(Color("2e2e34") if k == "slider" else UiKit.ACCENT, 5, 0)
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		s.add_theme_stylebox_override(k, sb)
	s.add_theme_icon_override("grabber", _knob())
	s.add_theme_icon_override("grabber_highlight", _knob())
	UiKit.place(s, Vector2(330, 26), Vector2(260, 40))
	r.add_child(s)
	var val := UiKit.label(str(int(s.value)), 22)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.place(val, Vector2(596, 0), Vector2(70, ROW_H))
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(val)
	s.value_changed.connect(func(v: float) -> void:
		val.text = str(int(v))
		Settings.set_value(key, v / 100.0)
		if key == "sfx":
			Sfx.play("click"))
	return y + ROW_H


static var _knob_tex: Texture2D


static func _knob() -> Texture2D:
	if _knob_tex == null:
		var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
		for py in 36:
			for px in 36:
				var d := Vector2(px - 17.5, py - 17.5).length()
				img.set_pixel(px, py, Color(0.95, 0.95, 0.96, clampf(17.0 - d, 0.0, 1.0)))
		_knob_tex = ImageTexture.create_from_image(img)
	return _knob_tex


func _toggle(text: String, key: String, y: float) -> float:
	var r := _row(text, y)
	var on := bool(Settings.get(key))
	var b := Button.new()
	UiKit.style_button(b, UiKit.ACCENT if on else Color("3a3a40"), 24)
	UiKit.place(b, Vector2(578, 22), Vector2(88, 48))
	var knob := Panel.new()
	knob.add_theme_stylebox_override("panel", UiKit.box(Color.WHITE, 19, 0))
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(knob, Vector2(46 if on else 4, 5), Vector2(38, 38))
	b.add_child(knob)
	b.pressed.connect(func() -> void:
		Settings.set_value(key, not bool(Settings.get(key)))
		if key == "vibration" and Settings.vibration:
			Settings.buzz(60)
		refresh())
	r.add_child(b)
	return y + ROW_H


func _segment(text: String, y: float) -> float:
	var r := _row(text, y)
	for i in 3:
		var b := Button.new()
		b.text = Settings.QUALITY_NAMES[i]
		b.add_theme_font_size_override("font_size", 20)
		var on := Settings.quality == i
		UiKit.style_button(b, UiKit.ACCENT if on else Color(0.1, 0.1, 0.12), 20, 2, UiKit.ACCENT if on else Color("3a3a40"))
		UiKit.place(b, Vector2(400 + i * 90, 22), Vector2(86, 48))
		var q := i
		b.pressed.connect(func() -> void:
			Settings.set_value("quality", q)
			Settings.apply_view(_view)
			refresh())
		r.add_child(b)
	return y + ROW_H


func _link(text: String, y: float, cb: Callable) -> float:
	var r := _row(text, y)
	var b := Button.new()
	b.flat = true
	b.text = "›"
	b.add_theme_font_size_override("font_size", 40)
	b.add_theme_color_override("font_color", UiKit.DIM)
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.place(b, Vector2(0, 0), Vector2(672, ROW_H))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	r.add_child(b)
	return y + ROW_H

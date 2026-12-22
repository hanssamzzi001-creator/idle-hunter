class_name RetentionHud
extends Control
## The first-user layer over the battle (이드: guide quest line A + features
## opening one by one C):
## - the guide quest line under the kill count (tap to take the reward);
## - 출석 / 미션 / 설정 as small round buttons in a left column (출석 and
##   미션 appear once the guide opens them);
## - locks over the menu buttons that are not open yet;
## - a finger pointing at what the guide step wants pressed;
## - the "새 기능 열림" card when a feature or skill opens.

signal open_feature(feature: String)
signal open_settings

## One slim line beside the kill count (이드: the first, two-line box
## covered the field), in the strip the kill count already uses.
const BAR_POS := Vector2(196, 124)
const BAR_SIZE := Vector2(346, 46)
## Round buttons at least 48 dp on a phone (QA: 62 px was ~34 dp).
const COL_X := 56.0
const COL_Y := 232.0
const COL_STEP := 100.0
const COL_D := 88.0

var main: Node
var _bar: Button
var _bar_title: Label
var _bar_text: Label
var _bar_reward: Label
var _bar_prog: ProgressBar
var _col := {}
var _badges := {}
var _locks := {}
var _finger: TextureRect
var _finger_t := 0.0
var _point := ""
var _cards: Array = []
var _card_open: Control
var hud_on := true
var _in_boss := false
var _toast: Label


func _init(m: Node) -> void:
	main = m
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_build_bar()
	_build_column()
	_build_locks()
	_finger = UiKit.art_rect(_finger_tex(84), 84)
	_finger.pivot_offset = Vector2(42, 10)
	_finger.visible = false
	add_child(_finger)
	_toast = UiKit.label("", 22)
	_toast.add_theme_stylebox_override("normal", UiKit.box(Color(0.05, 0.05, 0.06, 0.92), 18, 12, 2, UiKit.LINE))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.visible = false
	add_child(_toast)
	Guide.changed.connect(refresh)
	Guide.unlocked.connect(func(_f: String) -> void: main._refresh())
	Guide.unlocked.connect(func(f: String) -> void: _queue_card(f))
	Daily.changed.connect(refresh)
	GameState.changed.connect(_check_skills)
	_check_skills(true)
	refresh()


## A white pointing hand with a dark outline (reads on light and dark floors).
static func _finger_tex(px: int) -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M9 11.5V3.8a1.6 1.6 0 0 1 3.2 0v6.4l5 .9c1.2.2 2 1.3 1.8 2.5l-.9 5.4c-.2 1.2-1.3 2.1-2.5 2.1h-4.9c-.8 0-1.6-.4-2.1-1l-3.8-4.4a1.5 1.5 0 0 1 2.2-2.1L9 15.5z" fill="#f2f2f4" stroke="#0b0b0d" stroke-width="1.3" stroke-linejoin="round"/></svg>'
	var img := Image.new()
	img.load_svg_from_string(svg, px / 24.0)
	return ImageTexture.create_from_image(img)


# --- Guide quest line ------------------------------------------------------------

func _build_bar() -> void:
	_bar = Button.new()
	UiKit.place(_bar, BAR_POS, BAR_SIZE)
	_bar.focus_mode = Control.FOCUS_NONE
	_bar.set_meta("no_click", true)
	_bar.pressed.connect(_on_bar)
	add_child(_bar)
	_bar_title = UiKit.label("", 15, UiKit.ACCENT)
	_bar_title.visible = false
	_bar.add_child(_bar_title)
	_bar_text = UiKit.label("", 19)
	_bar_text.clip_text = true
	_bar_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiKit.place(_bar_text, Vector2(14, 0), Vector2(236, 42))
	_bar.add_child(_bar_text)
	_bar_prog = ProgressBar.new()
	_bar_prog.show_percentage = false
	_bar_prog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_prog.add_theme_stylebox_override("background", UiKit.box(Color(1, 1, 1, 0.12), 2, 0))
	_bar_prog.add_theme_stylebox_override("fill", UiKit.box(UiKit.ACCENT, 2, 0))
	UiKit.place(_bar_prog, Vector2(14, 38), Vector2(318, 3))
	_bar.add_child(_bar_prog)
	_bar_reward = UiKit.label("", 16, UiKit.GOLD)
	_bar_reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar_reward.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bar_reward.clip_text = true
	UiKit.place(_bar_reward, Vector2(240, 0), Vector2(94, 42))
	_bar.add_child(_bar_reward)


func _on_bar() -> void:
	if Guide.is_ready():
		var got := Guide.claim()
		if got != "":
			show_toast("가이드 보상 · " + got)
	else:
		var p := _point_target()
		if p != "" and p != "stick":
			open_feature.emit(p)


func _style_bar(ready: bool) -> void:
	for st in ["normal", "hover", "pressed"]:
		var sb := UiKit.box(Color(0.02, 0.02, 0.03, 0.8) if not ready else Color(UiKit.ACCENT, 0.75 if st != "pressed" else 0.95), 23, 0, 2 if ready else 0, UiKit.GOLD)
		_bar.add_theme_stylebox_override(st, sb)
	_bar.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


# --- Left column: 출석 / 미션 / 설정 ------------------------------------------------

func _build_column() -> void:
	for spec in [["attend", "calendar", "출석"], ["daily", "list", "미션"], ["settings", "gear", "설정"]]:
		# Icon + a tiny caption drawn as its own label, so the circle keeps
		# its size (the button's own text made it grow into an oval).
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UiKit.box(Color(0.04, 0.04, 0.05, 0.6) if st != "pressed" else Color(UiKit.ACCENT, 0.5), int(COL_D / 2.0), 0, 3, UiKit.WHITE))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		UiKit.place(b, Vector2.ZERO, Vector2(COL_D, COL_D))
		# Icon only; the name shows on a long press.
		var ic := UiKit.art_rect(UiKit.icon(spec[1], 38, UiKit.WHITE, 2.2), 38)
		ic.position = Vector2((COL_D - 38) / 2.0, (COL_D - 38) / 2.0)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		UiKit.add_tip(b, {"attend": "출석 보상", "daily": "일일 미션", "settings": "설정"}[spec[0]])
		add_child(b)
		_col[spec[0]] = b
		if spec[0] != "settings":
			var badge := UiKit.badge(b)
			badge.add_theme_font_size_override("font_size", 16)
			badge.custom_minimum_size = Vector2(30, 30)
			badge.position = Vector2(COL_D - 26, -6)
			_badges[spec[0]] = badge
		var key: String = spec[0]
		b.pressed.connect(func() -> void:
			if key == "settings":
				open_settings.emit()
			else:
				open_feature.emit(key))


# --- Locks over the bottom menu buttons ----------------------------------------------

func _menu_button(f: String) -> Button:
	match f:
		"char":
			return main._char_button
		"bag":
			return main._bag_button
		"camp":
			return main._defense_button
	return _col.get(f)


func _build_locks() -> void:
	for f in ["char", "bag", "camp"]:
		var b := _menu_button(f)
		if b == null:
			continue
		var lock := Button.new()
		lock.set_meta("no_click", true)
		lock.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := UiKit.box(Color(0.05, 0.05, 0.06, 1.0), int(b.size.x / 2.0), 0, 3, Color(1, 1, 1, 0.3))
			sb.content_margin_top = b.size.y * 0.16
			lock.add_theme_stylebox_override(st, sb)
		lock.icon = UiKit.icon("lock", 26, Color(1, 1, 1, 0.6), 2.2)
		lock.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		UiKit.place(lock, b.position, b.size)
		# Its name under the lock, so the player knows what is coming.
		var cap := UiKit.label(str({"char": "캐릭터", "bag": "가방", "camp": "진지"}[f]), 16, Color(1, 1, 1, 0.55))
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(cap, Vector2(0, b.size.y * 0.52), Vector2(b.size.x, 24))
		lock.add_child(cap)
		var key: String = f
		lock.pressed.connect(func() -> void: show_toast(_unlock_hint(key)))
		add_child(lock)
		_locks[f] = lock


## "가방: '첫 보스 처치' 하면 열려요" from the guide step that opens it.
func _unlock_hint(f: String) -> String:
	var name := str({"char": "캐릭터", "bag": "가방", "camp": "진지"}.get(f, ""))
	for st in Guide.STEPS:
		if str(st.get("open", "")) == f:
			var t := str(st["text"])
			if t.contains("%s"):
				t = t % Balance.stage_label(int(st["goal"]))
			elif t.contains("%d"):
				t = t % int(st["goal"])
			return "%s: 가이드 '%s' 하면 열려요" % [name, t]
	return "가이드를 따라가면 열려요"


# --- Refresh ---------------------------------------------------------------------

func set_hud(on: bool, in_boss: bool) -> void:
	hud_on = on
	_in_boss = in_boss
	refresh()


func refresh() -> void:
	if _bar == null:
		return
	var ready := Guide.is_ready()
	_style_bar(ready)
	_bar_title.text = Guide.title()
	var s := Guide.current()
	var t := Guide.text()
	if Guide.show_count() and not ready:
		t += "  %d/%d" % [Guide.progress(), int(s["goal"])]
	_bar_text.text = t
	UiKit.fit_font(_bar_text, 19)
	_bar_prog.max_value = float(s["goal"])
	_bar_prog.value = float(Guide.progress())
	_bar_reward.text = "받기 ›" if ready else _short_reward(s["reward"])
	_bar_reward.add_theme_color_override("font_color", UiKit.WHITE if ready else UiKit.GOLD)
	_bar_reward.add_theme_font_size_override("font_size", 20 if ready else 16)
	_bar.visible = hud_on and not _in_boss
	# Left column: shown once open.
	# In a boss fight the boss health bars run across the top: start lower.
	var y := COL_Y + (104.0 if _in_boss else 0.0)
	for f in ["attend", "daily", "settings"]:
		var b: Button = _col[f]
		var show: bool = hud_on and (f == "settings" or Guide.is_open(f))
		b.visible = show
		if show:
			b.position = Vector2(COL_X - COL_D / 2.0, y - COL_D / 2.0)
			y += COL_STEP
	_badges["attend"].text = "!"
	_badges["attend"].visible = Daily.attend_ready()
	var n := Daily.missions_ready()
	_badges["daily"].text = str(n)
	_badges["daily"].visible = n > 0
	for f in _locks:
		var b := _menu_button(f)
		_locks[f].visible = hud_on and b.visible and not Guide.is_open(f)
		_locks[f].position = b.position
	_point = _point_target()


func _short_reward(r: Dictionary) -> String:
	if r.has("box"):
		return "장비 상자"
	var v := Daily.reward_values(r)
	if v.has("gold"):
		return Balance.format_num(v["gold"]) + " G"
	if v.has("scrap"):
		return "고철 +%d" % int(v["scrap"])
	return ""


## What the finger points at: the step's button while it is to be done,
## the guide line once it is done (first few steps only).
func _point_target() -> String:
	if Guide.step >= 6 and Guide.done():
		return ""
	if Guide.is_ready():
		return "bar" if Guide.step < 4 else ""
	var s := Guide.current()
	return str(s.get("point", ""))


func _point_pos(p: String) -> Vector2:
	match p:
		"stick":
			return UiKit.STICK_CENTER + Vector2(10, 10)
		"bar":
			return BAR_POS + Vector2(BAR_SIZE.x - 40, BAR_SIZE.y - 6)
	var b := _menu_button(p)
	if b and b.visible:
		return b.position + b.size / 2.0 + Vector2(6, 8)
	return Vector2.INF


func _process(delta: float) -> void:
	_finger_t += delta
	var pos := _point_pos(_point) if _point != "" and hud_on and _card_open == null else Vector2.INF
	if _point == "bar" and _in_boss:
		pos = Vector2.INF
	_finger.visible = pos != Vector2.INF
	if _finger.visible:
		var bob := (sin(_finger_t * 6.0) * 0.5 + 0.5) * 16.0
		_finger.position = pos - Vector2(37, 4) + Vector2(bob * 0.4, bob)


# --- Toast -------------------------------------------------------------------------

func show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.reset_size()
	_toast.position = Vector2((720 - _toast.size.x) / 2.0, 300)
	_toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.8)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void: _toast.visible = false)


# --- 새 기능 열림 card ------------------------------------------------------------------

## New skills open by stage (Balance.AGENT_SKILLS unlock): a card for each.
func _check_skills(quiet := false) -> void:
	for k in Balance.AGENT_SKILL_ORDER:
		var tag := "skill:" + k
		if GameState.max_stage >= int(Balance.AGENT_SKILLS[k]["unlock"]) and not tag in Guide.opened:
			Guide.opened.append(tag)
			Guide.save()
			# A card only for the stage just reached (not for jumps: old
			# saves, rebirth shop starts).
			if not quiet and int(Balance.AGENT_SKILLS[k]["unlock"]) == GameState.max_stage:
				_queue_card(tag)


func _queue_card(f: String) -> void:
	_cards.append(f)
	if _card_open == null:
		_next_card()


func _next_card() -> void:
	if _cards.is_empty():
		return
	var f: String = _cards.pop_front()
	var title := ""
	var icon_name := ""
	var body := ""
	var head := "새 기능 열림"
	if f.begins_with("skill:"):
		var k := f.substr(6)
		var info: Dictionary = Balance.AGENT_SKILLS[k]
		head = "새 스킬 열림"
		title = str(info["name"])
		icon_name = k
		body = str(info["desc"]) + "\n쿨타임 %d초 · 자동 모드에선 알아서 써요" % int(info["cd"])
		if info.get("manual", false):
			body = str(info["desc"]) + "\n직접 눌러야 써요"
	elif Guide.CARDS.has(f):
		title = Guide.CARDS[f][0]
		icon_name = Guide.CARDS[f][1]
		body = Guide.CARDS[f][2]
	else:
		_next_card()
		return
	Sfx.play("level_up")
	var dim := ColorRect.new()
	dim.add_to_group("ui_dim")
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_card_open = dim
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 26, 0, 3, UiKit.ACCENT))
	UiKit.place(card, Vector2(70, 360), Vector2(580, 500))
	dim.add_child(card)
	var y := 34.0
	for spec in [[head, 22, UiKit.ACCENT, 30.0], [title, 44, UiKit.WHITE, 70.0]]:
		var l := UiKit.label(spec[0], spec[1], spec[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(l, Vector2(0, y), Vector2(580, spec[3]))
		card.add_child(l)
		y += spec[3]
	var ring := Panel.new()
	ring.add_theme_stylebox_override("panel", UiKit.box(Color(0.04, 0.04, 0.05), 56, 0, 4, UiKit.WHITE))
	UiKit.place(ring, Vector2(234, y + 6), Vector2(112, 112))
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(ring)
	var ic := UiKit.art_rect(UiKit.icon(icon_name, 64, UiKit.WHITE, 2.0), 64)
	ic.position = Vector2(24, 24)
	ring.add_child(ic)
	y += 136.0
	var l2 := UiKit.label(body, 22, Color("cfcfd4"))
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.place(l2, Vector2(30, y), Vector2(520, 120))
	card.add_child(l2)
	var ok := Button.new()
	ok.text = "확인" if f.begins_with("skill:") else title + " 열어보기"
	ok.add_theme_font_size_override("font_size", 26)
	UiKit.style_button(ok, UiKit.ACCENT, 34)
	UiKit.place(ok, Vector2(140, 414), Vector2(300, 66))
	card.add_child(ok)
	ok.pressed.connect(func() -> void:
		dim.queue_free()
		_card_open = null
		if not f.begins_with("skill:"):
			open_feature.emit(f)
		_next_card())
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and not card.get_global_rect().has_point(e.global_position):
			dim.queue_free()
			_card_open = null
			_next_card())
	card.pivot_offset = card.size / 2.0
	card.scale = Vector2(0.8, 0.8)
	create_tween().tween_property(card, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 설정 > 기능 설명 다시 보기: every card that is open so far.
func replay_cards() -> void:
	for f in Guide.FEATURES:
		if Guide.is_open(f):
			_cards.append(f)
	if _card_open == null:
		_next_card()

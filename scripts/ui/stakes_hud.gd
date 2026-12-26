class_name StakesHud
extends Control
## What is at stake on the floor (이드 chose 배낭 + 갈림길 + 포위전):
## - the backpack line under the guide line: loot not yet secured and the
##   floors to the next safe house;
## - the 포위전 line (wave, seconds, 진지 durability) in its place;
## - the crossroads card between floors (two roads, auto pick countdown);
## - a red edge on 감염 구역 floors.
## Everything is plain 2D controls (phone first); the line is refreshed a
## few times a second, not every frame.

const LINE_POS := Vector2(196, 176)
const LINE_SIZE := Vector2(346, 40)

var main: Node
var battle: Battle
var _line: Panel
var _line_text: Label
var _bag_icon: TextureRect
var _line_bar: ProgressBar
var _edge: TextureRect
var _card: Control
var _card_count: Label
var _tick := 0.0


func _init(m: Node, b: Battle) -> void:
	main = m
	battle = b
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_edge = TextureRect.new()
	_edge.texture = _edge_tex()
	_edge.stretch_mode = TextureRect.STRETCH_SCALE
	# Below the top status bar, so the stage and gold stay clean.
	_edge.position = Vector2(0, Battle.AREA_TOP)
	_edge.size = Vector2(720, 1280 + UiKit.EXTRA_H - Battle.AREA_TOP)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.visible = false
	add_child(_edge)

	_line = Panel.new()
	_line.add_theme_stylebox_override("panel", UiKit.box(Color(0.02, 0.02, 0.03, 0.8), 20, 0, 2, Color("8a6a2a")))
	UiKit.place(_line, LINE_POS, LINE_SIZE)
	add_child(_line)
	# Short line; the rule behind it on a long press.
	UiKit.add_tip(_line, func() -> String:
		if battle.siege_on:
			return "포위전: 웨이브를 다 버티면 보상. 실드가 무너지면 엄폐 없음"
		return "배낭: 모은 골드·고철. 안전가옥(%d층마다)에 닿으면 확보, 쓰러지면 절반 잃음" % Balance.PACK_SECURE_EVERY)
	_line_bar = ProgressBar.new()
	_line_bar.show_percentage = false
	_line_bar.max_value = 1.0
	var bg := UiKit.box(Color(1, 1, 1, 0.08), 4, 0)
	var fg := UiKit.box(Color("f2c94c"), 4, 0)
	_line_bar.add_theme_stylebox_override("background", bg)
	_line_bar.add_theme_stylebox_override("fill", fg)
	UiKit.place(_line_bar, Vector2(14, 32), Vector2(LINE_SIZE.x - 28, 4))
	_line_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_child(_line_bar)
	_line_text = UiKit.label("", 19)
	_line_text.clip_text = true
	var bag_ic := UiKit.art_rect(UiKit.icon("bag", 22, Color("f2e2b0"), 2.0), 22)
	bag_ic.position = Vector2(12, 6)
	bag_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_child(bag_ic)
	_bag_icon = bag_ic
	UiKit.place(_line_text, Vector2(42, 2), Vector2(LINE_SIZE.x - 56, 30))
	_line_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_child(_line_text)

	battle.cross_opened.connect(_show_card)
	battle.cross_closed.connect(func(_risky: bool) -> void: _hide_card())
	GameState.pack_secured.connect(_on_secured)
	_refresh_line()


func _process(delta: float) -> void:
	if _card and battle.cross_open:
		_card_count.text = "%d초 뒤 자동 선택: %s" % [ceili(battle.cross_left), "감염 구역" if Settings.cross_risky else "안전 통로"]
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.25
	_refresh_line()


func _menus_open() -> bool:
	return main._screens().any(func(x: Control) -> bool: return x.visible)


func _refresh_line() -> void:
	var gs := GameState
	_edge.visible = battle.danger and not _menus_open()
	var show := gs.pack_on() and not battle.in_boss and not _menus_open() and not battle.is_down()
	_line.visible = show
	if not show:
		return
	var box := _line.get_theme_stylebox("panel") as StyleBoxFlat
	if battle.siege_on:
		var hp := 0.0
		var mx := 0.0
		for w in battle.walls:
			if w.deployed:
				hp += maxf(w.hp, 0.0)
				mx += w.max_hp
		var ratio := hp / mx if mx > 0.0 else 0.0
		_bag_icon.visible = false
		_line_text.position.x = 14
		_line_text.text = "포위전 %d/%d · %d초 · 실드 %d%%" % [battle.siege_wave, Balance.SIEGE_WAVES.size(), ceili(battle.siege_time_left()), roundi(ratio * 100.0)]
		_line_text.add_theme_color_override("font_color", Color("ffb4b4"))
		UiKit.fit_font(_line_text, 19)
		_line_bar.value = ratio
		(_line_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UiKit.ACCENT
		box.border_color = UiKit.ACCENT
		return
	var left := Balance.to_safe_house(gs.stage)
	_bag_icon.visible = true
	_line_text.position.x = 42
	var where := "이번 보스를 잡으면 가방으로" if left == 0 else "%d층 뒤 가방으로" % left
	_line_text.text = ("배낭 비어 있음" if gs.pack_empty() else "배낭 " + Battle.pack_text(gs.pack)) + "  ·  " + where
	_line_text.add_theme_color_override("font_color", Color("f2e2b0"))
	UiKit.fit_font(_line_text, 19)
	# Fills up toward the safe house.
	_line_bar.value = 1.0 - float(left) / float(Balance.PACK_SECURE_EVERY) if left > 0 else 1.0
	(_line_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color("f2c94c")
	box.border_color = Color("ff5a60") if battle.danger else Color("8a6a2a")


func _on_secured(got: Dictionary) -> void:
	Sfx.play("reward")
	if main._retention:
		main._retention.show_toast("안전가옥 도착 · 배낭 확보!  " + Battle.pack_text(got))


# --- Crossroads card ------------------------------------------------------------

func _show_card() -> void:
	_hide_card()
	Sfx.play("drop")
	var dim := ColorRect.new()
	dim.add_to_group("ui_dim")
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_card = dim
	var t := UiKit.label("갈림길", 54)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(t, Vector2(0, 330), Vector2(720, 70))
	dim.add_child(t)
	var sub := UiKit.label("스테이지 %s 로 가는 길을 고르세요" % Balance.stage_label(GameState.stage), 24, Color("cfcfd4"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(sub, Vector2(0, 402), Vector2(720, 40))
	dim.add_child(sub)
	var d := Balance.DANGER
	_road(dim, Vector2(40, 460), "안전 통로", Color("7fd48a"), ["좀비 보통", "보상 x1", "장비 드랍 보통"], false)
	_road(dim, Vector2(370, 460), "감염 구역", Color("ff5a60"), [
		"좀비 더 많고 단단함",
		"변이 엘리트 자주",
		"보상 x%d" % int(d["reward"]),
		"장비 드랍 늘어남",
	], true)
	var bag := UiKit.label("배낭: " + Battle.pack_text(GameState.pack) + "  (쓰러지면 절반 잃음)", 21, Color("f2e2b0"))
	bag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(bag, Vector2(0, 930), Vector2(720, 36))
	dim.add_child(bag)
	_card_count = UiKit.label("", 21, UiKit.DIM)
	_card_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(_card_count, Vector2(0, 970), Vector2(720, 34))
	dim.add_child(_card_count)


func _road(parent: Control, at: Vector2, title: String, col: Color, lines: Array, risky: bool) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color(0.06, 0.06, 0.07, 0.96), 22, 0, 3, col))
	UiKit.place(p, at, Vector2(310, 440))
	parent.add_child(p)
	var t := UiKit.label(title, 34, col)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(t, Vector2(0, 26), Vector2(310, 50))
	p.add_child(t)
	var y := 104.0
	for s in lines:
		var l := UiKit.label(str(s), 23, Color("e2e2e6"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(l, Vector2(0, y), Vector2(310, 36))
		p.add_child(l)
		y += 46.0
	var b := Button.new()
	b.text = "이 길로"
	b.add_theme_font_size_override("font_size", 28)
	UiKit.style_button(b, UiKit.ACCENT if risky else Color("3d7a46"), 18)
	UiKit.place(b, Vector2(30, 350), Vector2(250, 68))
	b.pressed.connect(func() -> void: battle.choose_road(risky))
	p.add_child(b)


func _hide_card() -> void:
	if _card:
		_card.queue_free()
		_card = null
		_card_count = null


## A soft red edge for 감염 구역 floors (one small texture, scaled).
static func _edge_tex() -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := absf((x + 0.5) / n - 0.5) * 2.0
			var dy := absf((y + 0.5) / n - 0.5) * 2.0
			var r := maxf(dx, dy * 1.0)
			var a := clampf((r - 0.8) / 0.2, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.75, 0.02, 0.05, a * a * 0.38))
	return ImageTexture.create_from_image(img)

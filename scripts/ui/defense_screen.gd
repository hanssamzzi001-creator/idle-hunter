class_name DefenseScreen
extends MenuScreen
## 진지 편성: a 5x5 board around the survivor. Pick a kind below, tap an
## empty cell to put it there, tap a filled cell to take it off. The
## layout is set up the same way on every floor, turned toward where the
## zombies come from. The big button upgrades the picked kind.

const CELL := 104.0
const BOARD_X := 100.0
const BOARD_Y := 262.0  # screen y of the board's top edge
const ICONS := {"wall": "wall", "turret": "turret", "mine": "mine", "wire": "wire"}

var _selected := "wall"
var _cells := {}  # "i,j" -> {"button", "art", "lock", "note"}
var _tray := {}  # kind -> {"button", "art", "count"}
var _cells_note: Label
var _name: Label
var _effect: Label
var _next: Label
var _detail_icon: TextureRect


func _init() -> void:
	super()
	var title := UiKit.label("진지 편성", 32)
	title.position = at(40, 124)
	add_child(title)
	var sub := UiKit.label("한 번 짜두면 층마다 그대로 설치 · 좀비 오는 쪽으로 자동 회전", 20, UiKit.DIM)
	sub.position = at(40, 172)
	add_child(sub)
	var front := UiKit.label("▲ 좀비 오는 쪽", 22, UiKit.ACCENT)
	front.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(front, at(0, 220), Vector2(720, 34))
	add_child(front)
	for j in range(-2, 3):
		for i in range(-2, 3):
			_add_cell(i, j)
	_cells_note = UiKit.label("", 21, UiKit.DIM)
	_cells_note.position = at(40, 790)
	add_child(_cells_note)
	var n := 0
	for key in Balance.DEFENSES:
		var b := Button.new()
		UiKit.place(b, at(40 + n * 162, 826), Vector2(152, 122))
		b.pressed.connect(func() -> void:
			_selected = key
			refresh())
		add_child(b)
		var art := PieceArt.new()
		art.kind = key
		UiKit.place(art, Vector2(46, 8), Vector2(60, 60))
		b.add_child(art)
		var nm := UiKit.label(_short(key), 21)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(nm, Vector2(0, 66), Vector2(152, 28))
		b.add_child(nm)
		var cnt := UiKit.label("", 18, UiKit.DIM)
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(cnt, Vector2(0, 92), Vector2(152, 24))
		b.add_child(cnt)
		_tray[key] = {"button": b, "art": art, "count": cnt}
		n += 1
	var detail := Panel.new()
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_theme_stylebox_override("panel", UiKit.box(Color("202026"), 20, 0, 3, UiKit.ACCENT))
	UiKit.place(detail, at(40, 962), Vector2(640, 172))
	add_child(detail)
	_detail_icon = TextureRect.new()
	_detail_icon.position = Vector2(20, 22)
	_detail_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_child(_detail_icon)
	_name = UiKit.label("", 27)
	_name.position = Vector2(110, 14)
	detail.add_child(_name)
	_effect = UiKit.label("", 19, UiKit.DIM)
	_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.place(_effect, Vector2(110, 54), Vector2(510, 56))
	detail.add_child(_effect)
	_next = UiKit.label("", 19, UiKit.GOLD)
	UiKit.place(_next, Vector2(110, 118), Vector2(510, 40))
	detail.add_child(_next)
	action.pressed.connect(func() -> void: GameState.upgrade_defense(_selected))


static func _short(key: String) -> String:
	return "포탑" if key == "turret" else str(Balance.DEFENSE_NAMES[key])


func _add_cell(i: int, j: int) -> void:
	var key := "%d,%d" % [i, j]
	var b := Button.new()
	UiKit.place(b, at(BOARD_X + (i + 2) * CELL + 4, BOARD_Y + (j + 2) * CELL + 4), Vector2(CELL - 8, CELL - 8))
	add_child(b)
	var art := PieceArt.new()
	UiKit.place(art, Vector2(8, 8), Vector2(CELL - 24, CELL - 24))
	b.add_child(art)
	var lock := TextureRect.new()
	lock.texture = UiKit.icon("lock", 40, UiKit.DIM)
	lock.position = Vector2((CELL - 8 - 40) / 2.0, 18)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lock)
	var note := UiKit.label("", 16, UiKit.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(note, Vector2(0, CELL - 40), Vector2(CELL - 8, 22))
	b.add_child(note)
	if Vector2i(i, j) == Balance.CAMP_HERO:
		art.kind = "hero"
		note.text = "요원"
		note.add_theme_color_override("font_color", UiKit.WHITE)
		lock.visible = false
	else:
		b.pressed.connect(_on_cell.bind(key))
	_cells[key] = {"button": b, "art": art, "lock": lock, "note": note}


func _on_cell(key: String) -> void:
	var gs := GameState
	if not gs.camp_cell_open(key):
		return
	var here: String = gs.camp_layout.get(key, "")
	if here != "":
		gs.camp_remove(key)
		_selected = here
		refresh()
		return
	if not gs.camp_place(key, _selected):
		_cells_note.text = _why_not(_selected)
		_cells_note.add_theme_color_override("font_color", Color("ff8a8a"))
		return
	refresh()


func _why_not(key: String) -> String:
	var gs := GameState
	var lv: int = gs.defenses[key]
	if lv <= 0:
		return "%s을(를) 먼저 건설하세요" % _short(key) if gs.defense_unlocked(key) else "%s 해금 전이에요" % _short(key)
	return "%s은(는) 최대 %d개까지 놓을 수 있어요" % [_short(key), Balance.camp_max(key, lv)]


func refresh() -> void:
	var gs := GameState
	var open := Balance.camp_cells_open(gs.max_stage)
	for key in _cells:
		var c: Dictionary = _cells[key]
		var b: Button = c["button"]
		var hero := Balance.camp_cell(key) == Balance.CAMP_HERO
		var is_open := hero or gs.camp_cell_open(key)
		var kind: String = "hero" if hero else gs.camp_layout.get(key, "")
		var built := hero or kind == "" or int(gs.defenses.get(kind, 0)) > 0
		c["lock"].visible = not is_open
		c["art"].kind = kind if is_open else ""
		c["art"].level = int(gs.defenses.get(kind, 0))
		c["art"].modulate = Color.WHITE if built else Color(1, 1, 1, 0.35)
		c["art"].queue_redraw()
		if not hero:
			c["note"].text = "" if built or not is_open else "미건설"
			if not is_open:
				var n := Balance.CAMP_CELL_ORDER.find(key)
				c["note"].text = Balance.stage_label(Balance.camp_cell_stage(n))
		var fill := Color("2a261f") if is_open else Color("141417")
		var line := Color("4a4234") if is_open else UiKit.LINE
		for state in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(state, UiKit.box(fill if state != "pressed" else fill.lightened(0.1), 12, 0, 2, line))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var next_n := open
	_cells_note.add_theme_color_override("font_color", UiKit.DIM)
	if next_n < Balance.CAMP_CELL_ORDER.size():
		_cells_note.text = "칸 %d/%d · %s에서 1칸 더 열림 · 빈 칸 탭 = 놓기, 놓인 칸 탭 = 빼기" % [open, Balance.CAMP_CELL_ORDER.size(), Balance.stage_label(Balance.camp_cell_stage(next_n))]
	else:
		_cells_note.text = "칸 %d/%d · 빈 칸 탭 = 놓기, 놓인 칸 탭 = 빼기" % [open, Balance.CAMP_CELL_ORDER.size()]
	for key in _tray:
		var t: Dictionary = _tray[key]
		var lv: int = gs.defenses[key]
		var unlocked: bool = gs.defense_unlocked(key)
		var sel: bool = key == _selected
		t["art"].level = lv
		t["art"].modulate = Color.WHITE if lv > 0 else Color(1, 1, 1, 0.35)
		t["art"].queue_redraw()
		if not unlocked:
			t["count"].text = Balance.stage_label(int(Balance.DEFENSE_UNLOCK[key])) + " 해금"
		elif lv <= 0:
			t["count"].text = "미건설"
		else:
			t["count"].text = "Lv.%d · %d/%d" % [lv, gs.camp_count(key), Balance.camp_max(key, lv)]
		for state in ["normal", "hover", "pressed"]:
			t["button"].add_theme_stylebox_override(state, UiKit.box(UiKit.TILE, 18, 0, 3 if sel else 2, UiKit.ACCENT if sel else UiKit.LINE))
		t["button"].add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var lv_s: int = gs.defenses[_selected]
	var name: String = Balance.DEFENSE_NAMES[_selected]
	_detail_icon.texture = UiKit.icon(ICONS[_selected], 72)
	_name.text = name + ("  Lv.%d" % lv_s if lv_s > 0 else "  미건설")
	_effect.text = UiKit.defense_effect(_selected, lv_s)
	var hints: Array[String] = []
	var look := Balance.defense_next_look(_selected, lv_s)
	if look > 0:
		hints.append("Lv.%d에 모양이 바뀌어요" % look)
	var more := Balance.camp_max_next(_selected, lv_s)
	if more > 0:
		hints.append("Lv.%d에 1개 더 놓기" % more)
	_next.text = " · ".join(hints)
	if not gs.defense_unlocked(_selected):
		action.text = "%s · %s 해금" % [_short(_selected), Balance.stage_label(int(Balance.DEFENSE_UNLOCK[_selected]))]
		action.disabled = true
		return
	var cost := gs.defense_cost(_selected)
	action.text = "%s %s · %s G" % [_short(_selected), "강화" if lv_s > 0 else "건설", Balance.format_num(cost)]
	action.disabled = gs.gold < cost


## Top-down drawing of one 진지 piece for the board and the tray.
class PieceArt extends Control:
	var kind := ""
	var level := 1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2.0
		var u := size.x / 80.0
		match kind:
			"wall":
				var tier := 0 if level < 10 else 1 if level < 20 else 2
				if tier == 2:
					for k in 2:
						var r := Rect2(c + Vector2(-34 + k * 35, -14) * u, Vector2(33, 30) * u)
						draw_rect(r, Color("a3a29c"))
						draw_rect(r, Color("6a6a66"), false, 2.0 * u)
				else:
					var col := Color("cdb07a") if tier == 0 else Color("9c8564")
					var edge := Color("8a7148") if tier == 0 else Color("5e4f38")
					for k in 2:
						_bag(c + Vector2(-17 + k * 34, 8) * u, u, col, edge)
					_bag(c + Vector2(0, -8) * u, u, col, edge)
					if tier == 1:
						for k in 3:
							draw_rect(Rect2(c + Vector2(-28 + k * 26, -30) * u, Vector2(6, 16) * u), Color("6b5236"))
			"wire":
				var pts := PackedVector2Array()
				var pts2 := PackedVector2Array()
				for k in 9:
					var x := -36.0 + k * 9.0
					pts.append(c + Vector2(x, -6.0 if k % 2 == 0 else 6.0) * u)
					pts2.append(c + Vector2(x, 6.0 if k % 2 == 0 else -6.0) * u)
				draw_polyline(pts, Color("b4b6ba"), 2.5 * u)
				draw_polyline(pts2, Color("8c8e92"), 2.0 * u)
				for x in [-36.0, 0.0, 36.0]:
					draw_rect(Rect2(c + Vector2(x - 3, -12) * u, Vector2(6, 24) * u), Color("6b4a2a"))
				if level >= 10:
					draw_line(c + Vector2(-36, 0) * u, c + Vector2(36, 0) * u, Color("7fd3ff"), 2.0 * u)
			"turret":
				draw_circle(c, 26 * u, Color("3c3f44"))
				draw_circle(c, 26 * u, Color("22252a"), false, 3.0 * u)
				draw_circle(c, 16 * u, Color("5c6168"))
				var barrels: Array = [-6.0, 6.0] if level >= 10 else [0.0]
				for bx in barrels:
					draw_rect(Rect2(c + Vector2(bx - 3.5, -40) * u, Vector2(7, 32) * u), Color("2a2d31"))
				var head := Rect2(c + Vector2(-12, -14) * u, Vector2(24, 24) * u)
				draw_rect(head, Color("71777e"))
				draw_rect(head, Color("2a2d31"), false, 2.0 * u)
			"mine":
				draw_circle(c, 16 * u, Color("2c2f2a"))
				draw_circle(c, 16 * u, Color("111111"), false, 2.5 * u)
				draw_circle(c, 5 * u, UiKit.ACCENT)
			"hero":
				draw_circle(c + Vector2(0, -6) * u, 16 * u, UiKit.ACCENT)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -36) * u, c + Vector2(10, -20) * u, c + Vector2(-10, -20) * u]), UiKit.ACCENT)

	func _bag(p: Vector2, u: float, col: Color, edge: Color) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(int(11 * u))
		sb.border_color = edge
		sb.set_border_width_all(maxi(int(2 * u), 1))
		draw_style_box(sb, Rect2(p - Vector2(18, 11) * u, Vector2(36, 22) * u))

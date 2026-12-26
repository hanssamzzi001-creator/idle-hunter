class_name DefenseScreen
extends MenuScreen
## 진지 진형: pick one of a few ready-made formations with one tap; it is
## set up the same way on every floor, turned toward where the zombies
## come from. Below, each kind of 진지 is built and upgraded with gold.

const ICONS := {"wall": "shield", "turret": "drone", "mine": "missile", "wire": "zap"}
const CARD := Vector2(310, 250)
const PREVIEW := Vector2(282, 150)
const PIECE := 40.0

var _cards := {}  # formation -> {"button", "pieces", "name", "tip", "tag", "lock"}
var _rows := {}  # kind -> {"name", "effect", "buy"}
var _summary: Label


func _init() -> void:
	super()
	action.visible = false
	var title := UiKit.label("드론 진형", 32)
	title.position = at(40, 124)
	add_child(title)
	# The how-to sits on a long press of the title (이드: less text).
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.add_tip(title, "진형 하나만 고르면 드론과 실드가 그 모양으로 요원을 지켜요. 강화하면 진형 속 같은 종류가 모두 강해져요")
	var n := 0
	for key in Balance.FORMATION_ORDER:
		_add_card(key, at(40 + (n % 2) * 330, 214 + (n / 2) * 262))
		n += 1
	var up := UiKit.label("드론 강화", 26)
	up.position = at(40, 734)
	add_child(up)
	n = 0
	for key in Balance.DEFENSES:
		_add_row(key, at(40, 776 + n * 92))
		n += 1
	_summary = UiKit.label("", 20, UiKit.DIM)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.place(_summary, at(40, 1150), Vector2(500, 84))
	add_child(_summary)


func _add_card(key: String, pos: Vector2) -> void:
	var b := Button.new()
	UiKit.place(b, pos, CARD)
	b.pressed.connect(func() -> void:
		if GameState.set_formation(key):
			refresh())
	add_child(b)
	var pv := Panel.new()
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_theme_stylebox_override("panel", UiKit.box(Color("4a4237"), 14, 0))
	UiKit.place(pv, Vector2(14, 14), PREVIEW)
	b.add_child(pv)
	var pieces := _fill_preview(key, pv)
	var lock := TextureRect.new()
	lock.texture = UiKit.icon("lock", 54)
	lock.position = Vector2(14 + PREVIEW.x / 2.0 - 27, 14 + PREVIEW.y / 2.0 - 27)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lock)
	var name := UiKit.label(str(Balance.FORMATIONS[key]["name"]), 26)
	name.position = Vector2(22, 168)
	b.add_child(name)
	var tip := UiKit.label("", 18, UiKit.DIM)
	tip.position = Vector2(22, 206)
	b.add_child(tip)
	var tag := UiKit.label("사용 중", 17)
	tag.add_theme_stylebox_override("normal", UiKit.box(UiKit.ACCENT, 15, 0))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiKit.place(tag, Vector2(CARD.x - 100, 172), Vector2(84, 30))
	b.add_child(tag)
	UiKit.add_tip(b, str(Balance.FORMATIONS[key]["tip"]))
	_cards[key] = {"button": b, "preview": pv, "drones": _drones_now(), "pieces": pieces, "name": name, "tip": tip, "tag": tag, "lock": lock}


static func _drones_now() -> int:
	return Balance.drone_count(maxi(int(GameState.defenses.get("turret", 0)), 1))


## The formation's little map: shields where they stand, the drones the
## current drone grade flies, and the survivor. Redrawn when that count grows.
func _fill_preview(key: String, pv: Panel) -> Array:
	for old in pv.get_children():
		old.queue_free()
	var pieces: Array = []
	var cells: Dictionary = Balance.formation_cells(key)
	# Lay the pieces out where they really stand in battle (arcs around the
	# survivor, front at the top), scaled to fit the preview.
	var spots := {"hero": {"pos": Vector2.ZERO, "face": 0.0}}
	var lo := Vector2.ZERO
	var hi := Vector2.ZERO
	var kinds := {}
	for c in cells:
		# Drones and their abilities fly with the survivor: only shields stand.
		if str(cells[c]) != "wall":
			continue
		spots[c] = Balance.camp_spot(key, c)
		kinds[c] = str(cells[c])
	# Drones: as many as the current drone grade flies, in this formation's slots.
	for i in _drones_now():
		var d := "drone%d" % i
		spots[d] = {"pos": Balance.drone_spot(key, i), "face": 0.0}
		kinds[d] = "turret"
	for c in kinds:
		lo = lo.min(spots[c]["pos"])
		hi = hi.max(spots[c]["pos"])
	var span := (hi - lo).max(Vector2.ONE)
	var sc := minf((PREVIEW.x - 34.0) / span.x, (PREVIEW.y - 34.0) / span.y)
	var size := clampf(Balance.CAMP_CELL * sc * 1.3, 20.0, PIECE)
	var mid := (lo + hi) / 2.0
	for c in kinds.keys() + ["hero"]:
		var art := PieceArt.new()
		art.kind = "hero" if c == "hero" else str(kinds[c])
		var centre := PREVIEW / 2.0 + (Vector2(spots[c]["pos"]) - mid) * sc
		UiKit.place(art, centre - Vector2(size, size) / 2.0, Vector2(size, size))
		art.pivot_offset = Vector2(size, size) / 2.0
		if art.kind == "wall" or art.kind == "wire":
			art.rotation = float(spots[c]["face"])
		pv.add_child(art)
		pieces.append(art)
	return pieces


func _add_row(key: String, pos: Vector2) -> void:
	var row := Panel.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_stylebox_override("panel", UiKit.box(UiKit.TILE, 16, 0, 2, UiKit.LINE))
	UiKit.place(row, pos, Vector2(640, 86))
	add_child(row)
	var ic := TextureRect.new()
	ic.texture = UiKit.icon(ICONS[key], 46)
	ic.position = Vector2(14, 20)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var name := UiKit.label("", 23)
	name.position = Vector2(74, 6)
	row.add_child(name)
	# One key number; the full effect on a long press of the row.
	var effect := UiKit.label("", 20, Color("cfcfd4"))
	UiKit.place(effect, Vector2(74, 42), Vector2(384, 30))
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.add_tip(row, func() -> String:
		var lv: int = GameState.defenses[key]
		var look := Balance.defense_next_look(key, lv)
		return UiKit.defense_effect(key, lv) + ("\nLv.%d에 모양 변화" % look if look > 0 and lv > 0 else ""))
	row.add_child(effect)
	var buy := Button.new()
	UiKit.place(buy, pos + Vector2(466, 17), Vector2(162, 52))
	UiKit.style_button(buy, UiKit.ACCENT, 14)
	buy.add_theme_font_size_override("font_size", 20)
	buy.pressed.connect(func() -> void: GameState.upgrade_defense(key))
	add_child(buy)
	_rows[key] = {"name": name, "effect": effect, "buy": buy}


static func _short(key: String) -> String:
	return "드론" if key == "turret" else "실드" if key == "wall" else str(Balance.DEFENSE_NAMES[key])


func refresh() -> void:
	var gs := GameState
	for key in _cards:
		var c: Dictionary = _cards[key]
		if int(c["drones"]) != _drones_now():
			c["drones"] = _drones_now()
			c["pieces"] = _fill_preview(key, c["preview"])
		var open: bool = gs.formation_unlocked(key)
		var sel: bool = gs.formation == key
		var b: Button = c["button"]
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, UiKit.box(Color("26262c") if sel else UiKit.TILE, 22, 0, 4 if sel else 2, UiKit.ACCENT if sel else UiKit.LINE))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		c["tag"].visible = sel
		c["lock"].visible = not open
		c["name"].add_theme_color_override("font_color", UiKit.WHITE if open else UiKit.DIM)
		c["tip"].text = "" if open else "%s 해금" % Balance.stage_label(int(Balance.FORMATIONS[key]["from"]))
		for art in c["pieces"]:
			var built: bool = art.kind == "hero" or int(gs.defenses.get(art.kind, 0)) > 0
			art.level = int(gs.defenses.get(art.kind, 1))
			art.modulate = Color(1, 1, 1, (1.0 if built else 0.3) * (1.0 if open else 0.35))
			art.queue_redraw()
	for key in _rows:
		var r: Dictionary = _rows[key]
		var lv: int = gs.defenses[key]
		var unlocked: bool = gs.defense_unlocked(key)
		r["name"].text = str(Balance.DEFENSE_NAMES[key]) + ("  Lv.%d" % lv if lv > 0 else "  미보유")
		r["name"].add_theme_color_override("font_color", UiKit.WHITE if unlocked else UiKit.DIM)
		var look := Balance.defense_next_look(key, lv)
		r["effect"].text = UiKit.defense_stat(key, lv)
		var buy: Button = r["buy"]
		if not unlocked:
			buy.text = "%s 해금" % Balance.stage_label(int(Balance.DEFENSE_UNLOCK[key]))
			buy.disabled = true
		else:
			var cost := gs.defense_cost(key)
			buy.text = "%s %s G" % ["강화" if lv > 0 else "구입", Balance.format_num(cost)]
			buy.disabled = gs.gold < cost
	var parts: Array[String] = []
	for kind in Balance.DEFENSES:
		var n := Balance.drone_count(maxi(int(gs.defenses.get("turret", 0)), 1)) if kind == "turret" else Balance.formation_count(gs.formation, kind)
		if kind == "wire" or kind == "mine":
			# Drone abilities: no pieces on the ground, just on or off.
			if int(gs.defenses.get(kind, 0)) > 0:
				parts.append(_short(kind))
		elif n > 0:
			parts.append("%s %d" % [_short(kind), n])
	_summary.text = "%s: %s" % [Balance.FORMATIONS[gs.formation]["name"], " · ".join(parts)]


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
				# 에너지 실드 panel seen from above: a glowing bar with grid ticks.
				var col := Color("ffa02e") if level < 20 else Color("4fd8ff")
				var r := Rect2(c + Vector2(-38, -7) * u, Vector2(76, 14) * u)
				draw_rect(r, Color(col, 0.28))
				draw_rect(r, col, false, 2.5 * u)
				for k in 5:
					var x := -26.0 + k * 13.0
					draw_line(c + Vector2(x, -7) * u, c + Vector2(x, 7) * u, Color(col, 0.7), 1.5 * u)
			"wire":
				# 전기장: crackling arc between two emitters.
				var col := Color("ffa02e") if level < 20 else Color("4fd8ff")
				var pts := PackedVector2Array()
				for k in 9:
					var x := -32.0 + k * 8.0
					pts.append(c + Vector2(x, [0.0, -8.0, 5.0, -4.0, 8.0, -6.0, 4.0, -7.0, 0.0][k]) * u)
				draw_polyline(pts, col, 2.5 * u)
				for x in [-36.0, 36.0]:
					draw_circle(c + Vector2(x, 0) * u, 6 * u, Color("2a2d31"))
					draw_circle(c + Vector2(x, 0) * u, 3 * u, col)
			"turret":
				# 전투 드론: the 쐐기 dart from above, nose up.
				var body := Color("3a3f45") if level >= 10 else Color("5d6447")
				var trim := Color("d0611c") if level >= 10 else Color("b59a6a")
				var nose := c + Vector2(0, -34) * u
				var lw := c + Vector2(-30, 22) * u
				var rw := c + Vector2(30, 22) * u
				var tail := c + Vector2(0, 12) * u
				draw_colored_polygon(PackedVector2Array([nose, rw, tail, lw]), body)
				draw_polyline(PackedVector2Array([lw, nose, rw]), trim, 3.0 * u)
				draw_rect(Rect2(c + Vector2(-2, -44) * u, Vector2(4, 12) * u), Color("1d1f1e"))
				draw_circle(c + Vector2(0, -4) * u, 6 * u, Color("e2e4e0"))
			"mine":
				draw_circle(c, 16 * u, Color("2c2f2a"))
				draw_circle(c, 16 * u, Color("111111"), false, 2.5 * u)
				draw_circle(c, 5 * u, UiKit.ACCENT)
			"hero":
				draw_circle(c + Vector2(0, -6) * u, 16 * u, UiKit.ACCENT)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -36) * u, c + Vector2(10, -20) * u, c + Vector2(-10, -20) * u]), UiKit.ACCENT)

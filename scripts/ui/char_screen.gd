class_name CharScreen
extends MenuScreen
## 캐릭터 (성장): portrait, stat points as three rings with their own
## raise buttons, and the next gear unlocks on a track.

const PORTRAIT := preload("res://assets/ui/portrait.png")

var _level: Label
var _dps: Label
var _points: Label
var _rings := {}
var _track: Control
var _ways: Control

## Asks main to open a menu: "bag", "camp" or "rebirth".
signal open_requested(what: String)


func _init() -> void:
	super()
	var tr := TextureRect.new()
	tr.texture = PORTRAIT
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	UiKit.place(tr, at(220, 116), Vector2(280, 350))
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)

	var left := VBoxContainer.new()
	left.position = at(40, 150)
	left.add_child(UiKit.label("생존자", 22, UiKit.DIM))
	_level = UiKit.label("", 44)
	left.add_child(_level)
	left.add_child(UiKit.label("초당 피해", 22, UiKit.DIM))
	_dps = UiKit.label("", 38, UiKit.ACCENT)
	left.add_child(_dps)
	add_child(left)
	var pts_title := UiKit.label("남은 포인트", 22, UiKit.DIM)
	pts_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.place(pts_title, at(500, 170), Vector2(180, 30))
	add_child(pts_title)
	_points = UiKit.label("", 64, UiKit.ACCENT)
	_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.place(_points, at(500, 196), Vector2(180, 80))
	add_child(_points)

	var names := {"atk": "화력", "hp": "체력", "crit": "명중"}
	var n := 0
	for key in ["atk", "hp", "crit"]:
		var x := 20.0 + n * 240.0
		var ring := StatRing.new()
		UiKit.place(ring, at(x + 20, 480), Vector2(160, 160))
		add_child(ring)
		var val := UiKit.label("", 30)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(val, at(x, 528), Vector2(200, 40))
		add_child(val)
		var sub := UiKit.label("", 19, UiKit.DIM)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(sub, at(x, 566), Vector2(200, 28))
		add_child(sub)
		var title := UiKit.label(names[key] + ("  (헤드샷)" if key == "crit" else ""), 28)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(title, at(x, 648), Vector2(200, 40))
		add_child(title)
		var b := Button.new()
		b.text = "올리기"
		b.icon = UiKit.icon("plus", 28, Color.WHITE, 2.6)
		b.add_theme_font_size_override("font_size", 24)
		UiKit.style_button(b, UiKit.ACCENT, 38)
		UiKit.place(b, at(x + 25, 696), Vector2(150, 76))
		b.pressed.connect(func() -> void: GameState.spend_stat(key))
		add_child(b)
		_rings[key] = {"ring": ring, "val": val, "sub": sub, "button": b}
		n += 1

	var next := UiKit.label("다음 해금", 26)
	next.position = at(40, 800)
	add_child(next)
	_track = Control.new()
	UiKit.place(_track, at(0, 850), Vector2(720, 130))
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_track)
	# The lower half: where else the survivor gets stronger, one tap each
	# (release polish 9: the space under the track was empty).
	_ways = Control.new()
	UiKit.place(_ways, at(24, 985), Vector2(672, 1030 + UiKit.EXTRA_H - at(0, 985).y - 12))
	add_child(_ways)
	action.pressed.connect(_spend_evenly)


## Spends every point, alternating firepower and health.
func _spend_evenly() -> void:
	var turn := 0
	while GameState.stat_points > 0:
		if not GameState.spend_stat("atk" if turn % 2 == 0 else "hp"):
			break
		turn += 1


## Gear and defenses that come with stages, nearest first.
static func _unlocks() -> Array:
	var out := []
	for k in Balance.WEAPON_ORDER:
		out.append([int(Balance.WEAPONS[k]["unlock"]), str(Balance.WEAPONS[k]["name"])])
	for k in Balance.SET_ORDER:
		out.append([int(Balance.SETS[k]["unlock"]), "%s 세트" % Balance.SETS[k]["name"]])
	for k in Balance.DEFENSES:
		out.append([int(Balance.DEFENSE_UNLOCK[k]), str(Balance.DEFENSE_NAMES[k])])
	out = out.filter(func(u: Array) -> bool: return u[0] > 1)
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func refresh() -> void:
	var gs := GameState
	_level.text = "Lv.%d" % gs.level
	_dps.text = Balance.format_num(gs.hero_dps())
	_points.text = str(gs.stat_points)
	var spent := maxi(1, int(gs.stats["atk"]) + int(gs.stats["hp"]) + int(gs.stats["crit"]))
	var crit := gs.crit_chance()
	var r := {
		"atk": [Balance.format_num(gs.attack_power()), "보너스 +%d%%" % roundi(gs.stats["atk"] * Balance.STAT_BONUS_PER_POINT * 100.0), float(gs.stats["atk"]) / spent],
		"hp": [Balance.format_num(gs.max_hp()), "보너스 +%d%%" % roundi(gs.stats["hp"] * Balance.STAT_BONUS_PER_POINT * 100.0), float(gs.stats["hp"]) / spent],
		"crit": ["%d%%" % roundi(crit * 100.0), "최대 %d%%" % roundi(Balance.CRIT_CAP * 100.0), crit / Balance.CRIT_CAP],
	}
	for key in _rings:
		var d: Dictionary = _rings[key]
		d["val"].text = r[key][0]
		d["sub"].text = r[key][1]
		d["ring"].ratio = r[key][2]
		d["button"].disabled = gs.stat_points <= 0 or (key == "crit" and crit >= Balance.CRIT_CAP)
	action.text = "%d포인트 고르게 올리기" % gs.stat_points if gs.stat_points > 0 else "남은 포인트 없음"
	action.disabled = gs.stat_points <= 0
	_draw_track()
	_draw_ways()


## Rows for gun, armour, drones and rebirth, as many as fit.
func _draw_ways() -> void:
	for c in _ways.get_children():
		c.queue_free()
	var gs := GameState
	var rows := []
	if Guide.is_open("bag"):
		var gun := gs.worn_item("gun")
		if not gun.is_empty():
			rows.append(["총", "%s %s  Lv.%d / %d" % [Balance.GRADE_LETTERS[int(gun["grade"])], gs.item_name(gun), int(gun["level"]), gs.item_cap(gun)], "bag"])
		var worn := 0
		for k in Balance.ITEM_NAMES:
			if not gs.worn_item(k).is_empty():
				worn += 1
		rows.append(["방어구", "%d / %d 부위 착용" % [worn, Balance.ITEM_NAMES.size()], "bag"])
	if Guide.is_open("camp"):
		rows.append(["드론", "실드 Lv.%d · 드론 Lv.%d" % [int(gs.defenses["wall"]), int(gs.defenses["turret"])], "camp"])
	var rb: Dictionary = gs.rebirth
	if int(rb["count"]) > 0 or gs.max_stage >= Balance.REBIRTH_FROM:
		rows.append(["환생", "포인트 %d점 · %d회" % [int(rb["points"]), int(rb["count"])], "rebirth"])
	var row_h := 84.0
	var fit := clampi(int((_ways.size.y + 10.0) / (row_h + 10.0)), 0, rows.size())
	if fit == 0:
		return
	var head := UiKit.label("더 강해지려면", 22, UiKit.DIM)
	if fit * (row_h + 10.0) + 34.0 <= _ways.size.y:
		_ways.add_child(head)
	var y := 34.0 if head.get_parent() == _ways else 0.0
	for i in fit:
		var r: Array = rows[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		UiKit.style_button(b, UiKit.PANEL, 18, 2, UiKit.LINE)
		UiKit.place(b, Vector2(0, y), Vector2(672, row_h))
		var k := UiKit.label(str(r[0]), 20, UiKit.DIM)
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(k, Vector2(24, 26), Vector2(110, 32))
		b.add_child(k)
		var v := UiKit.label(str(r[1]), 24, UiKit.WHITE)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(v, Vector2(130, 24), Vector2(470, 36))
		UiKit.fit_font(v, 24, 17)
		b.add_child(v)
		var go := UiKit.label("›", 40, UiKit.ACCENT)
		go.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(go, Vector2(620, 14), Vector2(40, 50))
		b.add_child(go)
		var what: String = r[2]
		b.pressed.connect(func() -> void: open_requested.emit(what))
		_ways.add_child(b)
		y += row_h + 10.0


## Five nodes: the last unlock reached, then the next four.
func _draw_track() -> void:
	for c in _track.get_children():
		c.queue_free()
	var all := _unlocks()
	var first := 0
	for i in all.size():
		if all[i][0] <= GameState.stage:
			first = i
	var shown := all.slice(first, first + 5)
	var x0 := 100.0
	var step := 130.0
	var line := ColorRect.new()
	line.color = UiKit.LINE
	UiKit.place(line, Vector2(x0, 16), Vector2(step * (shown.size() - 1), 4))
	_track.add_child(line)
	var reached_any := false
	for i in shown.size():
		var stage: int = shown[i][0]
		var done: bool = stage <= GameState.stage
		var is_next: bool = not done and not reached_any
		if not done:
			reached_any = true
		if done and i > 0:
			var seg := ColorRect.new()
			seg.color = UiKit.ACCENT
			UiKit.place(seg, Vector2(x0 + (i - 1) * step, 16), Vector2(step, 4))
			_track.add_child(seg)
		var dot := Panel.new()
		var fill := UiKit.ACCENT if done else UiKit.BG if is_next else Color("26262c")
		dot.add_theme_stylebox_override("panel", UiKit.box(fill, 18, 0, 3, UiKit.ACCENT if (done or is_next) else Color("3a3a42")))
		UiKit.place(dot, Vector2(x0 + i * step - 18, 0), Vector2(36, 36))
		_track.add_child(dot)
		var l := UiKit.label("%s\n%s" % [Balance.stage_label(stage), shown[i][1]], 20, UiKit.WHITE if is_next else UiKit.DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(l, Vector2(x0 + i * step - 62, 44), Vector2(124, 60))
		_track.add_child(l)

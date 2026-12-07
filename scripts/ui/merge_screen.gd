class_name MergeScreen
extends Control
## 합성: the chosen base plus two more of the same grade (guns with guns,
## armor with armor) become one item a grade higher. The base keeps its
## options and level; a new option line is added where the grade has room,
## otherwise one line grows a grade.

signal merged(base_id: int)

const TOP := MenuScreen.TOP

var base_id := -1
var _mats: Array = []
var _slots: HBoxContainer
var _result: Label
var _lines: VBoxContainer
var _grid: GridContainer
var _hint: Label
var _go: Button


func _init() -> void:
	position = Vector2.ZERO
	size = Vector2(720, 1280 - TOP)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UiKit.BG
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var title := UiKit.label("합성", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(title, Vector2(0, 18), Vector2(720, 44))
	add_child(title)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 22, 20, 2, UiKit.LINE))
	UiKit.place(panel, Vector2(24, 80), Vector2(672, 450))
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	_slots = HBoxContainer.new()
	_slots.add_theme_constant_override("separation", 14)
	_slots.alignment = BoxContainer.ALIGNMENT_CENTER
	_slots.custom_minimum_size = Vector2(0, 150)
	col.add_child(_slots)
	_result = UiKit.label("", 23)
	col.add_child(_result)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 4)
	col.add_child(_lines)

	_hint = UiKit.label("", 21, UiKit.DIM)
	UiKit.place(_hint, Vector2(28, 546), Vector2(664, 30))
	add_child(_hint)
	var scroll := ScrollContainer.new()
	UiKit.place(scroll, Vector2(24, 584), Vector2(672, 430))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 9)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)

	_go = Button.new()
	UiKit.place(_go, Vector2(40, 1040), Vector2(500, 100))
	_go.add_theme_font_size_override("font_size", 30)
	_go.pressed.connect(_do_merge)
	add_child(_go)
	var close := Button.new()
	close.icon = UiKit.icon("x", 54)
	close.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(close, Vector2(570, 1030), Vector2(120, 120))
	UiKit.style_button(close, Color("26262c"), 60)
	close.pressed.connect(func() -> void: visible = false)
	add_child(close)


func open(id: int) -> void:
	base_id = id
	_mats = []
	visible = true
	refresh()


func _candidates() -> Array:
	var gs := GameState
	var base := gs.item_by_id(base_id)
	var out := []
	for it in gs.items:
		if int(it["id"]) != base_id and not gs.is_worn(int(it["id"])) and gs.item_group(it) == gs.item_group(base) and int(it["grade"]) == int(base["grade"]):
			out.append(it)
	out.sort_custom(func(a, b): return int(a["level"]) < int(b["level"]))
	return out


func _toggle(id: int) -> void:
	if id in _mats:
		_mats.erase(id)
	elif _mats.size() < Balance.MERGE_COUNT - 1:
		_mats.append(id)
	refresh()


func _do_merge() -> void:
	if GameState.merge(base_id, _mats).is_empty():
		return
	visible = false
	merged.emit(base_id)


func refresh() -> void:
	var gs := GameState
	var base := gs.item_by_id(base_id)
	if base.is_empty():
		visible = false
		return
	var g := int(base["grade"])
	var top := g >= Balance.GRADE_LETTERS.size() - 1
	for c in _slots.get_children():
		c.queue_free()
	for c in _lines.get_children():
		c.queue_free()
	for c in _grid.get_children():
		c.queue_free()
	_slots.add_child(_slot(base, "기준"))
	for n in Balance.MERGE_COUNT - 1:
		_slots.add_child(_slot(gs.item_by_id(int(_mats[n])) if n < _mats.size() else {}, "재료"))
	var arrow := UiKit.label("→", 40, UiKit.DIM)
	_slots.add_child(arrow)
	var res := base.duplicate(true)
	res["grade"] = mini(g + 1, Balance.GRADE_LETTERS.size() - 1)
	_slots.add_child(_slot(res, "결과", 120.0))

	var name := gs.item_name(base)
	if top:
		_result.text = "SSS등급은 더 합성할 수 없어요"
	else:
		_result.text = "결과: %s등급 %s · 레벨 상한 %d → %d" % [Balance.GRADE_LETTERS[g + 1], name, Balance.item_level_cap(g), Balance.item_level_cap(g + 1)]
		_result.add_theme_color_override("font_color", Balance.grade_color(g + 1))
		var adds: bool = Balance.OPT_LINES[g + 1] > base["opts"].size()
		for o in base["opts"]:
			_lines.add_child(_opt_row(base["kind"], o, "유지"))
		var last := UiKit.label(("＋ 새 옵션 1줄 (랜덤)" if adds else "＋ 옵션 하나가 한 등급 강해짐 (랜덤)"), 22, UiKit.GOLD)
		_lines.add_child(last)
		if base["kind"] == "gun":
			# Parts: the best level of each among base and chosen materials.
			var best := GameState.gun_parts(base).duplicate()
			for m in _mats:
				var mp := GameState.gun_parts(gs.item_by_id(int(m)))
				for p in Balance.GUN_PARTS:
					best[p] = maxi(int(best[p]), int(mp[p]))
			var short := {"weapon": "총열", "gloves": "탄창", "ring": "조준경", "silencer": "소음기"}
			var bits := []
			for p in Balance.GUN_PARTS:
				bits.append("%s %d" % [short[p], int(best[p])])
			_lines.add_child(UiKit.label("부속품은 셋 중 높은 레벨로: " + " · ".join(bits), 19, Color("c8c8d0")))
		_lines.add_child(UiKit.label("기준의 옵션과 레벨은 그대로 · 재료는 같은 등급이면 아무거나", 18, UiKit.DIM))

	var cands := _candidates()
	_hint.text = "같은 %s등급 %s (장착 중 제외) · 눌러서 재료로 넣기" % [Balance.GRADE_LETTERS[g], "총" if base["kind"] == "gun" else "방어구"]
	for it in cands:
		var cell := ItemCell.new(it, int(it["id"]) in _mats, false, false)
		cell.pressed.connect(_toggle.bind(int(it["id"])))
		_grid.add_child(cell)
	if cands.is_empty():
		var none := UiKit.label("같은 등급이 없어요. 좀비·상자·보스가 장비를 떨어뜨려요.", 20, UiKit.DIM)
		_grid.add_child(none)

	var ready := gs.can_merge(base_id, _mats)
	var need := Balance.MERGE_COUNT - 1 - _mats.size()
	_go.text = "합성하기" if ready else ("최고 등급" if top else "%s %d개 더 넣으면 합성" % [Balance.GRADE_LETTERS[g], need])
	_go.disabled = not ready
	UiKit.style_button(_go, UiKit.ACCENT if ready else Color("2a2a30"), 50)


func _slot(it: Dictionary, label: String, sz := 108.0) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	if it.is_empty():
		var empty := Panel.new()
		empty.custom_minimum_size = Vector2(sz, sz)
		empty.add_theme_stylebox_override("panel", UiKit.box(UiKit.TILE, 16, 0, 2, Color("4a4a52")))
		var plus := UiKit.label("+", 40, UiKit.DIM)
		plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plus.size = Vector2(sz, sz)
		empty.add_child(plus)
		box.add_child(empty)
	else:
		var cell := ItemCell.new(it, false, false, false, sz)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(cell)
	var l := UiKit.label(label, 18, UiKit.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	return box


static func _opt_row(kind: String, o: Array, tail: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0, 29)
	var gc := Balance.grade_color(int(o[1]))
	var letter := UiKit.label(Balance.GRADE_LETTERS[int(o[1])], 18, Color("111114"))
	letter.add_theme_stylebox_override("normal", UiKit.box(gc, 7, 0))
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.custom_minimum_size = Vector2(38, 28)
	row.add_child(letter)
	var t := UiKit.label(Balance.opt_text(kind, o[0], float(o[2])), 22, gc)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	if tail != "":
		row.add_child(UiKit.label(tail, 18, UiKit.DIM))
	return row

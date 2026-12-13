class_name DefenseScreen
extends MenuScreen
## 진지: the four room defenses as tiles; the selected one is built or
## upgraded with the big action button.

var _rows := {}
var _selected := "wall"


func _init() -> void:
	super()
	var title := UiKit.label("진지", 32)
	title.position = at(40, 130)
	add_child(title)
	var sub := UiKit.label("층마다 거점에 설치 · 골드로 건설과 강화", 22, UiKit.DIM)
	sub.position = at(40, 178)
	add_child(sub)
	var n := 0
	for key in Balance.DEFENSES:
		var b := Button.new()
		b.toggle_mode = false
		UiKit.place(b, at(40, 230 + n * 190), Vector2(640, 170))
		b.pressed.connect(func() -> void:
			_selected = key
			refresh())
		add_child(b)
		var tile := Panel.new()
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_theme_stylebox_override("panel", UiKit.box(Color("0f0f12"), 18, 0))
		UiKit.place(tile, Vector2(20, 20), Vector2(130, 130))
		b.add_child(tile)
		var ic := TextureRect.new()
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.texture = UiKit.icon({"wall": "wall", "turret": "turret", "mine": "mine", "wire": "wire"}[key], 84)
		ic.position = Vector2(23, 23)
		tile.add_child(ic)
		var name := UiKit.label("", 30)
		name.position = Vector2(176, 24)
		b.add_child(name)
		var detail := UiKit.label("", 22, UiKit.DIM)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiKit.place(detail, Vector2(176, 70), Vector2(440, 80))
		b.add_child(detail)
		_rows[key] = {"button": b, "name": name, "detail": detail, "icon": ic}
		n += 1
	action.pressed.connect(func() -> void: GameState.upgrade_defense(_selected))


func refresh() -> void:
	var gs := GameState
	for key in _rows:
		var row: Dictionary = _rows[key]
		var lv: int = gs.defenses[key]
		var unlocked: bool = gs.defense_unlocked(key)
		var sel: bool = key == _selected
		var name: String = Balance.DEFENSE_NAMES[key]
		row["name"].text = name + ("  Lv.%d" % lv if lv > 0 else "  미건설" if unlocked else "  %s 해금" % Balance.stage_label(int(Balance.DEFENSE_UNLOCK[key])))
		row["name"].add_theme_color_override("font_color", UiKit.WHITE if unlocked else UiKit.DIM)
		row["detail"].text = UiKit.defense_effect(key, lv)
		row["icon"].modulate = Color.WHITE if unlocked else Color(1, 1, 1, 0.35)
		for state in ["normal", "hover", "pressed"]:
			row["button"].add_theme_stylebox_override(state, UiKit.box(Color("1d1d22") if unlocked else Color("16161a"), 22, 0, 3 if sel else 2, UiKit.ACCENT if sel else UiKit.LINE))
		row["button"].add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var name: String = Balance.DEFENSE_NAMES[_selected]
	if not gs.defense_unlocked(_selected):
		action.text = "%s · %s 해금" % [name, Balance.stage_label(int(Balance.DEFENSE_UNLOCK[_selected]))]
		action.disabled = true
		return
	var cost := gs.defense_cost(_selected)
	action.text = "%s %s · %s G" % [name, "강화" if gs.defenses[_selected] > 0 else "건설", Balance.format_num(cost)]
	action.disabled = gs.gold < cost

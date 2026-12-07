class_name BagScreen
extends MenuScreen
## 가방: swipe through gun (or suit) cards, equip from the card, and
## upgrade the parts below with the big action button.

const CARD_X := 110.0
const CARD_W := 500.0
const CARD_Y := 190.0
const CARD_H := 540.0

var _tab := 0
var _index := {0: 0, 1: 0}
var _part := {0: "ring", 1: "armor"}
var _tabs: Array[Button]
var _card: PanelContainer
var _card_status: Label
var _card_name: Label
var _card_art: CenterContainer
var _bars: Array = []
var _card_desc: Label
var _card_button: Button
var _peek_l: PanelContainer
var _peek_r: PanelContainer
var _dots: HBoxContainer
var _parts_title: Label
var _tiles := {}
var _part_info: Label
var _drag_from := -1.0
## Grade of the gun on the card; S and above make its frame shine.
var _glow_grade := -1
var _glow_t := 0.0
var detail := WeaponDetail.new()


func _init() -> void:
	super()
	_tabs = make_tabs(["총", "방어구"], 128, _pick_tab)

	_peek_l = _make_peek(Vector2(-126, CARD_Y + 30))
	_peek_r = _make_peek(Vector2(626, CARD_Y + 30))
	_peek_l.gui_input.connect(_peek_input.bind(-1))
	_peek_r.gui_input.connect(_peek_input.bind(1))

	_card = PanelContainer.new()
	UiKit.place(_card, at(CARD_X, CARD_Y), Vector2(CARD_W, CARD_H))
	_card.gui_input.connect(_card_input)
	add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(col)
	_card_status = UiKit.label("", 22, UiKit.ACCENT)
	col.add_child(_card_status)
	_card_name = UiKit.label("", 40)
	col.add_child(_card_name)
	_card_art = CenterContainer.new()
	_card_art.custom_minimum_size = Vector2(0, 140)
	_card_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_card_art)
	for i in 3:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := UiKit.label("", 22, UiKit.DIM)
		l.custom_minimum_size = Vector2(90, 0)
		row.add_child(l)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.step = 0.0
		bar.custom_minimum_size = Vector2(0, 14)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background", UiKit.box(Color("2a2a30"), 7, 0))
		bar.add_theme_stylebox_override("fill", UiKit.box(Color("e0e0e4"), 7, 0))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
		col.add_child(row)
		_bars.append([l, bar])
	_card_desc = UiKit.label("", 20, UiKit.DIM)
	_card_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_desc.custom_minimum_size = Vector2(0, 54)
	col.add_child(_card_desc)
	_card_button = Button.new()
	_card_button.custom_minimum_size = Vector2(0, 56)
	_card_button.add_theme_font_size_override("font_size", 24)
	_card_button.pressed.connect(_card_pressed)
	col.add_child(_card_button)

	_dots = HBoxContainer.new()
	_dots.add_theme_constant_override("separation", 10)
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.place(_dots, at(0, CARD_Y + CARD_H + 18), Vector2(720, 12))
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dots)

	_parts_title = UiKit.label("", 24, UiKit.DIM)
	_parts_title.position = at(40, 776)
	add_child(_parts_title)
	for slot in Balance.GUN_PARTS + Balance.ARMOR_PARTS:
		var icon_name: String = {"weapon": "barrel", "gloves": "mag", "ring": "scope", "silencer": "sil", "helmet": "helmet", "armor": "vest", "boots": "boot"}[slot]
		var t := make_tile(icon_name, Vector2(150, 170))
		t["button"].pressed.connect(_pick_part.bind(slot))
		add_child(t["button"])
		_tiles[slot] = t["button"]
	_part_info = UiKit.label("", 22, Color("b8b8c0"))
	_part_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.place(_part_info, at(40, 1012), Vector2(640, 60))
	add_child(_part_info)
	action.pressed.connect(func() -> void: GameState.upgrade_equip(_part[_tab]))
	# The big gun window sits over this screen (same frame as the screen).
	detail.position = Vector2.ZERO
	add_child(detail)


func _make_peek(p: Vector2) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.box(Color("15151a"), 22, 8, 2, UiKit.LINE))
	UiKit.place(pc, at(p.x, p.y), Vector2(220, CARD_H - 60))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(col)
	col.add_child(UiKit.label("", 20, UiKit.DIM))
	col.add_child(UiKit.label("", 22, Color(1, 1, 1, 0.5)))
	add_child(pc)
	return pc


func _keys() -> Array:
	return Balance.WEAPON_ORDER if _tab == 0 else Balance.SUIT_ORDER


func _pick_tab(i: int) -> void:
	_tab = i
	refresh()


func _pick_part(slot: String) -> void:
	_part[_tab] = slot
	refresh()


func _step(d: int) -> void:
	_index[_tab] = clampi(_index[_tab] + d, 0, _keys().size() - 1)
	refresh()


func _peek_input(e: InputEvent, d: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_step(d)


## Swipe the card left or right to see the next one.
func _card_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_drag_from = e.position.x
		elif _drag_from >= 0.0:
			var dx: float = e.position.x - _drag_from
			_drag_from = -1.0
			if absf(dx) > 60.0:
				_step(-1 if dx > 0 else 1)
			elif absf(dx) < 16.0 and _tab == 0 and _card_art.get_rect().has_point(e.position - _card_art.get_parent().position):
				detail.open(_keys()[_index[0]])


## Equip the card's gun or suit; on the worn gun, upgrade or promote it.
func _card_pressed() -> void:
	var key: String = _keys()[_index[_tab]]
	if _tab == 0:
		if GameState.weapon == key:
			GameState.upgrade_gun(key)
		else:
			GameState.equip_weapon(key)
	else:
		GameState.equip_suit(key)


func open() -> void:
	# Start on what is worn now.
	_index[0] = Balance.WEAPON_ORDER.find(GameState.weapon)
	_index[1] = Balance.SUIT_ORDER.find(GameState.suit)
	refresh()


func refresh() -> void:
	var gs := GameState
	_glow_grade = -1
	_card.self_modulate = Color.WHITE
	style_tabs(_tabs, _tab)
	var keys := _keys()
	var i: int = _index[_tab]
	var key: String = keys[i]
	var info: Dictionary = Balance.WEAPONS[key] if _tab == 0 else Balance.SUITS[key]
	var owned: bool = gs.weapon_owned(key) if _tab == 0 else gs.suit_owned(key)
	var worn: bool = (gs.weapon == key) if _tab == 0 else (gs.suit == key)
	var unlock := Balance.stage_label(int(info["unlock"]))

	_card.add_theme_stylebox_override("panel", UiKit.box(Color("1f1f24") if owned else Color("16161a"), 26, 26, 3 if worn else 2, UiKit.ACCENT if worn else UiKit.LINE))
	_card_status.text = "장착 중" if worn else "보유" if owned else "%s 도달 시 획득" % unlock
	_card_status.add_theme_color_override("font_color", UiKit.ACCENT if worn else UiKit.DIM)
	if _tab == 0 and owned:
		var g := gs.gun_grade(key)
		_card_status.text += "  ·  %s등급 %d/%d단계" % [Balance.GRADE_LETTERS[g], gs.gun_level(key), Balance.GUN_LEVELS_PER_GRADE]
		var gc := Balance.grade_color(g)
		_card.add_theme_stylebox_override("panel", UiKit.box(Color("1f1f24"), 26, 26, 4 if g >= Balance.GRADE_GLOW_FROM else 3, gc))
		_glow_grade = g
		_card_status.add_theme_color_override("font_color", Color(Balance.GUN_GRADE_COLORS[g]))
	_card_name.text = str(info["name"])
	for c in _card_art.get_children():
		c.queue_free()
	if _tab == 0:
		var gv := GunView.new()
		gv.custom_minimum_size = Vector2(440, 140)
		gv.add_hint()
		gv.show_gun(key, gs.equip)
		gv.modulate = Color.WHITE if owned else Color(0.45, 0.45, 0.5, 0.7)
		_card_art.add_child(gv)
		var mults: Array = [Balance.weapon_dps_mult(key) / 1.5, (1.0 / float(info["interval"])) / 3.2, float(info["range"]) / 400.0]
		var names := ["초당 피해", "연사", "사거리"]
		for b in 3:
			_bars[b][0].text = names[b]
			_bars[b][1].value = clampf(mults[b], 0.05, 1.0)
		_card_desc.text = "%s · %s\n사거리 %d · 탄창 %d발 · 재장전 %.1f초 · 초당 피해 x%.2f" % [info["desc"], info["trait"], int(info["range"]), Balance.mag_size(key, int(gs.equip["gloves"])), Balance.reload_time(key), gs.weapon_rating(key)]
	else:
		var tr := TextureRect.new()
		tr.texture = UiKit.icon("suit_" + key, 160, UiKit.WHITE if owned else Color(1, 1, 1, 0.35), 1.2)
		_card_art.add_child(tr)
		var vals: Array = [float(info["hp"]) / 1.3, 0.65 / float(info["noise"]), float(info["speed"]) / 1.12]
		var names := ["체력", "조용함", "이동"]
		for b in 3:
			_bars[b][0].text = names[b]
			_bars[b][1].value = clampf(vals[b], 0.05, 1.0)
		_card_desc.text = str(info["desc"])
	_card_button.text = "장착 중" if worn else "장착하기" if owned else "%s 도달 시 획득" % unlock
	_card_button.disabled = worn or not owned
	if _tab == 0 and worn:
		if gs.gun_maxed(key):
			_card_button.text = "최고 등급"
		elif gs.gun_promoting(key):
			var g := gs.gun_grade(key)
			_card_button.text = "%s등급 승급 · %s G · 코어 %d" % [Balance.GRADE_LETTERS[g + 1], Balance.format_num(gs.gun_cost(key)), gs.gun_core_cost(key)]
		else:
			_card_button.text = "총 강화 · %s G" % Balance.format_num(gs.gun_cost(key))
		_card_button.disabled = gs.gun_maxed(key) or gs.gold < gs.gun_cost(key) or gs.cores < gs.gun_core_cost(key)
	UiKit.style_button(_card_button, UiKit.ACCENT, 32)

	for p in [[_peek_l, i - 1], [_peek_r, i + 1]]:
		var pc: PanelContainer = p[0]
		var j: int = p[1]
		pc.visible = j >= 0 and j < keys.size()
		if pc.visible:
			var pk: String = keys[j]
			var pinfo: Dictionary = Balance.WEAPONS[pk] if _tab == 0 else Balance.SUITS[pk]
			var have: bool = gs.weapon_owned(pk) if _tab == 0 else gs.suit_owned(pk)
			var col := pc.get_child(0)
			col.get_child(0).text = "보유" if have else Balance.stage_label(int(pinfo["unlock"]))
			col.get_child(1).text = str(pinfo["name"])
			# Show the name on the visible edge of the peek card.
			col.get_child(0).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if j < i else HORIZONTAL_ALIGNMENT_LEFT
			col.get_child(1).horizontal_alignment = col.get_child(0).horizontal_alignment

	for c in _dots.get_children():
		c.queue_free()
	for d in keys.size():
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(28 if d == i else 12, 12)
		dot.add_theme_stylebox_override("panel", UiKit.box(UiKit.ACCENT if d == i else Color("44444c"), 6, 0))
		_dots.add_child(dot)

	var parts: Array = Balance.GUN_PARTS if _tab == 0 else Balance.ARMOR_PARTS
	_parts_title.text = ("부품 · 모든 총에 함께 적용" if _tab == 0 else "방어구 · 세트 보너스 체력 +%d%%" % roundi(Balance.ARMOR_SET_HP_PER_TIER * gs.armor_set_tier() * 100.0)) + "  ·  코어 %d" % gs.cores
	var w := 150.0 if parts.size() == 4 else 206.0
	var gap := (640.0 - w * parts.size()) / (parts.size() - 1)
	for slot in _tiles:
		_tiles[slot].visible = slot in parts
	for n in parts.size():
		var slot: String = parts[n]
		var b: Button = _tiles[slot]
		b.position = at(40 + n * (w + gap), 822)
		b.size = Vector2(w, 170)
		var lv: int = gs.equip[slot]
		var eg := Balance.equip_grade(lv)
		b.text = "%s\n%s" % [_short_name(slot), ("%s · %d단계" % [Balance.GRADE_LETTERS[eg], Balance.equip_step(lv)]) if eg >= 0 else "미장착"]
		style_tile(b, slot == _part[_tab])
		if eg >= 0:
			b.add_theme_color_override("font_color", Balance.grade_color(eg))
			b.add_theme_color_override("font_hover_color", Balance.grade_color(eg))
			b.add_theme_color_override("font_pressed_color", Balance.grade_color(eg))

	var slot: String = _part[_tab]
	var lv: int = gs.equip[slot]
	var cost := gs.upgrade_cost(slot)
	var need := gs.upgrade_core_cost(slot)
	var maxed := lv >= Balance.EQUIP_MAX_LEVEL
	var promote := need > 0
	_part_info.text = "%s %s → %s · %s" % [Balance.EQUIP_NAMES[slot], Balance.equip_grade_label(lv), "최고" if maxed else Balance.equip_grade_label(lv + 1), UiKit.part_effect(slot, mini(lv + 1, Balance.EQUIP_MAX_LEVEL))]
	if maxed:
		action.text = "%s 최고 등급" % _short_name(slot)
	elif promote:
		action.text = "%s등급 승급 · %s G · 코어 %d" % [Balance.GRADE_LETTERS[Balance.equip_grade(lv + 1)], Balance.format_num(cost), need]
	else:
		action.text = "%s 강화 · %s G" % [_short_name(slot), Balance.format_num(cost)]
	action.disabled = maxed or gs.gold < cost or gs.cores < need


static func _short_name(slot: String) -> String:
	return {"weapon": "총열", "gloves": "탄창", "ring": "조준경", "silencer": "소음기", "helmet": "헬멧", "armor": "방탄조끼", "boots": "전투화"}[slot]


func _process(delta: float) -> void:
	if _glow_grade < Balance.GRADE_GLOW_FROM or not visible:
		return
	_glow_t += delta
	var k := 1.0 + 0.35 * (0.5 + 0.5 * sin(_glow_t * 4.0)) * (1.0 + 0.3 * (_glow_grade - Balance.GRADE_GLOW_FROM))
	_card.self_modulate = Color(k, k, k)

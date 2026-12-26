class_name BagScreen
extends MenuScreen
## 가방: the worn gun (or armor piece) on a card with its random options,
## the bag of dropped items below. Tap a bag item to look at it and wear
## it. Gun parts (총열·탄창·조준경·소음기) sit under the card; then the
## merge banner: 한 번에 합성 merges every three identical items of a grade
## (best one kept) and the 자동 합성 switch does it while hunting.

const CARD_Y := 196.0
## Armor tab: six slot tiles, the set strip, then the card.
const SLOT_Y := 196.0
const SLOT_S := 104.0
const SET_Y := SLOT_Y + SLOT_S + 8.0
const SET_H := 84.0
const ARMOR_CARD_Y := SET_Y + SET_H + 8.0
const GUN_ART_H := 112.0
const GUN_ART_W := 290.0
## Four part stat bars under the gun's header (총열·탄창·조준경·소음기).
const STAT_ROW_H := 31.0
const STATS_Y := 92.0
const OPT_ROW_H := 31.0
## Armor picture on the card's right, above the option rows.
const ARMOR_ART := 124.0
const ARMOR_OPTS_Y := 56.0 + ARMOR_ART + 6.0
## The bag fills down to just above the big button.
const GRID_BOTTOM := 1136.0
const BANNER_H := 96.0

var _tab := 0
## Item on the card (-1 = the worn one) and the armor slot shown.
var _view := -1
var _armor_slot := "armor"
## A selected gun part ("" = the card's item).
var _part := ""
var _tabs: Array[Button]
var _info: Label
var _card: PanelContainer
var _body: Control
var _row: Control
var _grid_title: Label
## Bag filter (per tab: "all" or a gun type / armor kind) and sort order;
## kept while the game runs so the bag reopens the way it was left.
static var _filter := ["all", "all"]
static var _sort := 0
const SORTS := ["등급순", "레벨순", "최신순"]
const CHIP_H := 42.0
var _chips: Control
var _chip_scroll: TouchScroll
var _chip_row: HBoxContainer
var _empty: Label
var _grid: GridContainer
var _scroll: TouchScroll
var _note := ""
var _note_t := 0.0
var detail := WeaponDetail.new()
var result := MergeResult.new()
var _banner: PanelContainer


func _init() -> void:
	super()
	_tabs = make_tabs(["총", "방어구"], 128, _pick_tab)

	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 22, 0, 2, UiKit.LINE))
	add_child(_card)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_body)
	_row = Control.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(_row, Vector2.ZERO, Vector2(720, 10))
	add_child(_row)

	_grid_title = UiKit.label("", 22)
	add_child(_grid_title)
	_info = UiKit.label("", 20, UiKit.DIM)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_info)
	_banner = PanelContainer.new()
	add_child(_banner)
	_chips = Control.new()
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chips)
	# Filter chips scroll sideways when they do not fit (9 guns, 6 armor pieces).
	_chip_scroll = TouchScroll.new()
	_chip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_chip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_chips.add_child(_chip_scroll)
	_chip_row = HBoxContainer.new()
	_chip_row.add_theme_constant_override("separation", 7)
	_chip_scroll.add_child(_chip_row)
	_scroll = TouchScroll.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 9)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)

	action.pressed.connect(_act)
	detail.position = Vector2.ZERO
	add_child(detail)
	add_child(result)


func open() -> void:
	_view = -1
	_part = ""
	result.visible = false
	refresh()


func _pick_tab(i: int) -> void:
	_tab = i
	_view = -1
	_part = ""
	refresh()


func _slot() -> String:
	return "gun" if _tab == 0 else _armor_slot


## The item on the card: the one tapped in the bag, else the worn one.
## The gun whose parts the row shows: the one on the card.
func _gun_for_parts() -> Dictionary:
	var it := _shown()
	return it if not it.is_empty() and it["kind"] == "gun" else GameState.worn_item("gun")


func _shown() -> Dictionary:
	var gs := GameState
	var it := gs.item_by_id(_view)
	if it.is_empty() or str(it["kind"]) != _slot():
		_view = -1
		it = gs.worn_item(_slot())
	return it


func _pick_item(id: int) -> void:
	var it := GameState.item_by_id(id)
	if it.is_empty():
		return
	if _tab == 1:
		_armor_slot = str(it["kind"])
	_view = -1 if GameState.is_worn(id) else id
	_part = ""
	refresh()


func _pick_part(slot: String) -> void:
	_part = "" if _part == slot else slot
	refresh()


## A part tile on top also filters the bag list below to that part, so
## the worn piece and everything owned for it show together.
func _pick_armor(slot: String) -> void:
	_armor_slot = slot
	_filter[1] = slot
	_view = -1
	refresh()


## The big button: level the worn item or the picked part, or wear the
## bag item on the card.
func _act() -> void:
	var gs := GameState
	if _part != "":
		gs.upgrade_part(int(_gun_for_parts()["id"]), _part)
	else:
		var it := _shown()
		if it.is_empty():
			return
		if gs.is_worn(int(it["id"])):
			gs.level_item(int(it["id"]))
		else:
			gs.equip_item(int(it["id"]))
			_view = -1
	refresh()


func _process(delta: float) -> void:
	if _note_t > 0.0:
		_note_t -= delta
		if _note_t <= 0.0 and visible:
			refresh()


func refresh() -> void:
	var gs := GameState
	style_tabs(_tabs, _tab)
	_info.text = _note if _note_t > 0.0 else "고철 %d  ·  가방 %d / %d" % [gs.scrap, gs.items.size(), Balance.BAG_MAX]
	_info.add_theme_color_override("font_color", UiKit.GOLD if _note_t > 0.0 else UiKit.DIM)
	var it := _shown()
	var cy := CARD_Y if _tab == 0 else ARMOR_CARD_Y
	var ch := _card_height(it)
	UiKit.place(_card, at(24, cy), Vector2(672, ch))
	_build_card(it)
	# Gun parts under the gun card; then the bag down to the button.
	var y := cy + ch + 12.0
	_build_row(y)
	if _tab == 0:
		y += 102.0
	_build_banner(y)
	y += BANNER_H + 10.0
	UiKit.place(_grid_title, at(28, y + 2), Vector2(420, 30))
	UiKit.place(_info, at(376, y + 4), Vector2(320, 30))
	_build_chips(y + 40)
	var gy := y + 40 + CHIP_H + 10
	UiKit.place(_scroll, at(24, gy), Vector2(676, GRID_BOTTOM + UiKit.EXTRA_H - gy))
	_build_grid()
	_build_action(it)


## Tall enough for the art, the stat line and every option row.
func _card_height(it: Dictionary) -> float:
	if it.is_empty():
		return 100.0
	var rows: int = it["opts"].size() + (1 if it["opts"].size() < Balance.OPT_LINES[-1] and int(it["grade"]) < Balance.GRADE_LETTERS.size() - 1 else 0)
	var top := (STATS_Y + 4 * STAT_ROW_H + 10.0 if it["kind"] == "gun" else 88.0 + 30.0 + 76.0) + 26.0
	if it["kind"] != "gun":
		top = maxf(top, ARMOR_OPTS_Y)
	return maxf(top + rows * OPT_ROW_H + 16.0, 0.0 if it["kind"] == "gun" else 200.0)


func _build_card(it: Dictionary) -> void:
	var gs := GameState
	for c in _body.get_children():
		c.queue_free()
	if it.is_empty():
		var nm: String = Balance.ITEM_NAMES.get(_slot(), "장비")
		var n_bag := 0
		for o in gs.items:
			if str(o["kind"]) == _slot():
				n_bag += 1
		var none := UiKit.label(("%s 없음 · 아래 가방에서 눌러서 입어요 (%d개)" % [nm, n_bag]) if n_bag > 0
			else "%s 없음 · 보스·방 안 장비 상자에서 얻어요" % nm, 24, Color("7ee08a") if n_bag > 0 else UiKit.DIM)
		none.position = Vector2(24, 30)
		_body.add_child(none)
		_card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 22, 0, 2, UiKit.LINE))
		return
	var g := int(it["grade"])
	var gc := Balance.grade_color(g)
	var worn := gs.is_worn(int(it["id"]))
	_card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 22, 0, 3 if worn else 2, gc if worn else UiKit.LINE))
	var badge := UiKit.label(Balance.GRADE_LETTERS[g], 30 if g < 7 else 22, Color("111114"))
	badge.add_theme_stylebox_override("normal", UiKit.box(gc, 12, 0))
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiKit.place(badge, Vector2(20, 18), Vector2(58, 58))
	_body.add_child(badge)
	var title := UiKit.label(gs.item_name(it), 32)
	title.position = Vector2(92, 12)
	_body.add_child(title)
	if it["kind"] != "gun":
		title.add_theme_color_override("font_color", UiKit.set_color(str(it["type"])).lerp(Color.WHITE, 0.35))
	# A bag gun's own level, then (green) the level it gets if worn (강화 계승).
	var carry_txt := ""
	if it["kind"] == "gun" and not worn:
		var carry := int(gs.carried(it)["level"])
		if carry > int(it["level"]):
			carry_txt = " · 들면 Lv.%d" % carry
	var where := " · 장착 중" if worn else ("" if carry_txt != "" else " · 가방")
	var sub := UiKit.label("%s등급 · Lv.%d / %d%s" % [Balance.GRADE_LETTERS[g], int(it["level"]), gs.item_cap(it), where], 20, UiKit.ACCENT if worn else UiKit.DIM)
	if carry_txt != "":
		var ct := UiKit.label(carry_txt, 20, Color("7ee08a"))
		ct.position = Vector2(92 + sub.get_theme_font("font").get_string_size(sub.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x, 54)
		_body.add_child(ct)
	sub.position = Vector2(92, 54)
	_body.add_child(sub)
	# Merge (and scrap for bag items) on the card's top right.
	var sal: Button = null
	if not worn:
		sal = _small_button("분해", Color("2a2a30"))
		sal.position = Vector2(672.0 - 24.0 - 96.0, 20)
		sal.pressed.connect(_salvage.bind(int(it["id"])))
		_body.add_child(sal)

	var y := 88.0
	if it["kind"] == "gun":
		# The picture sits top right; the 분해 button moves down beside the options.
		var gv := GunView.new()
		gv.custom_minimum_size = Vector2(GUN_ART_W, GUN_ART_H)
		gv.size = Vector2(GUN_ART_W, GUN_ART_H)
		gv.position = Vector2(672 - 16 - GUN_ART_W, 2)
		gv.show_gun(str(it["type"]), GameState.gun_parts(it), int(it["grade"]))
		gv.mouse_filter = Control.MOUSE_FILTER_STOP
		gv.gui_input.connect(_gun_input.bind(int(it["id"])))
		_body.add_child(gv)
		_body.move_child(gv, 0)
		y = STATS_Y
		for slot in Balance.GUN_PARTS:
			_body.add_child(_stat_bar(it, slot, y))
			y += STAT_ROW_H
		y += 10.0
		if sal != null:
			sal.position = Vector2(672.0 - 24.0 - 96.0, y - 4.0)
	else:
		var lv := int(it["level"])
		var tr := UiKit.art_rect(UiKit.armor_art(str(it["kind"]), int(it["grade"])), ARMOR_ART)
		tr.position = Vector2(672 - 20 - ARMOR_ART, 56)
		_body.add_child(tr)
		var base_txt := ""
		match str(it["kind"]):
			"armor":
				base_txt = "받는 피해 -%d%%" % roundi(Balance.vest_reduction(lv) * 100.0)
			"helmet":
				base_txt = "기습 피해 -%d%%" % roundi(Balance.helmet_ambush(lv) * 100.0)
			"boots":
				base_txt = "발소리 -%d%%" % roundi((1.0 - 1.0 / (1.0 + 0.03 * lv)) * 100.0)
		var hp_txt := "기본: 체력 +%d%%" % roundi(lv * Balance.EQUIP_BONUS_PER_LEVEL * Balance.ARMOR_LEVEL_SHARE * 100.0)
		var stat := UiKit.label(hp_txt + (" · " + base_txt if base_txt != "" else ""), 19, Color("c8c8d0"))
		stat.position = Vector2(24, y - 2)
		_body.add_child(stat)
		y += 30.0
		# This piece's set: its three steps, lit when worn pieces reach them.
		var key := str(it["type"])
		var have := int(gs.set_pieces.get(key, 0))
		var sc := UiKit.set_color(key)
		var tiers: Array = Balance.SETS[key]["tiers"] if Balance.SETS.has(key) else []
		for i in tiers.size():
			var on := have >= Balance.SET_STEPS[i]
			var tl := UiKit.label("%d개  %s" % [Balance.SET_STEPS[i], tiers[i]], 17, sc if on else Color(1, 1, 1, 0.4))
			tl.position = Vector2(24, y + i * 24.0)
			_body.add_child(tl)
		y += tiers.size() * 24.0 + 4.0

	var head := UiKit.label("옵션 %d/%d" % [it["opts"].size(), Balance.OPT_LINES[g]], 18, UiKit.DIM)
	head.position = Vector2(24, y)
	_body.add_child(head)
	y += 26.0
	if it["kind"] != "gun":
		y = maxf(y, ARMOR_OPTS_Y)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.position = Vector2(24, y)
	col.size = Vector2(624, 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(col)
	for o in it["opts"]:
		col.add_child(opt_row(str(it["kind"]), o, ""))
	# The next grade that opens one more line.
	for ng in range(g + 1, Balance.OPT_LINES.size()):
		if Balance.OPT_LINES[ng] > it["opts"].size():
			col.add_child(UiKit.label("□  %s등급 +1줄" % Balance.GRADE_LETTERS[ng], 19, Color(1, 1, 1, 0.38)))
			break


## The merge banner: how many sets can merge, 한 번에 합성, and the
## 자동 합성 switch.
func _build_banner(y: float) -> void:
	var gs := GameState
	for c in _banner.get_children():
		c.queue_free()
	var sets := gs.merge_sets()
	var on := sets > 0
	_banner.add_theme_stylebox_override("panel", UiKit.box(Color("221c10") if on else UiKit.TILE, 18, 0, 2, UiKit.GOLD if on else UiKit.LINE))
	UiKit.place(_banner, at(24, y), Vector2(672, BANNER_H))
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(box)
	# Short: the count, the rule on a long press (이드: less text).
	var t := UiKit.label("합성 가능 %d" % sets if on else "합성 없음", 24, UiKit.GOLD if on else Color("c8c8d0"))
	t.position = Vector2(18, 14)
	box.add_child(t)
	_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.add_tip(_banner, "같은 장비·같은 등급 3개 → 한 등급 위. 좋은 것이 남아요")
	var al := UiKit.label("자동 합성", 19, Color("e0e0e6"))
	al.position = Vector2(18, 63)
	box.add_child(al)
	var sw := _switch(gs.auto_merge)
	sw.position = Vector2(112, 62)
	sw.pressed.connect(func() -> void:
		gs.auto_merge = not gs.auto_merge
		if gs.auto_merge:
			_merge_now()
		else:
			refresh())
	box.add_child(sw)
	var b := Button.new()
	b.text = "한 번에 합성"
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 25)
	UiKit.style_button(b, UiKit.GOLD if on else Color("2a2a30"), 32)
	b.add_theme_color_override("font_color", Color("111114"))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	b.disabled = not on
	UiKit.place(b, Vector2(672 - 16 - 214, 16), Vector2(214, 64))
	b.pressed.connect(_merge_now)
	box.add_child(b)


## 자동 합성 while the bag is open: a line on the info text, no popup.
func note_auto(res: Array) -> void:
	var it: Dictionary = res[-1]["item"]
	_note = "자동 합성 · %s등급 %s!" % [Balance.GRADE_LETTERS[int(it["grade"])], GameState.item_name(it)]
	_note_t = 2.5
	refresh()


func _merge_now() -> void:
	var res := GameState.merge_all()
	_view = -1
	refresh()
	if not res.is_empty():
		result.show_results(res)


## A small on/off pill (green when on).
func _switch(on: bool) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size = Vector2(58, 30)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, UiKit.box(Color("34c759") if on else Color("3a3a42"), 15, 0))
	var knob := Panel.new()
	knob.add_theme_stylebox_override("panel", UiKit.box(Color.WHITE, 12, 0))
	knob.size = Vector2(24, 24)
	knob.position = Vector2(31 if on else 3, 3)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(knob)
	var st := UiKit.label("켜짐" if on else "꺼짐", 16, Color("8fe0a6") if on else UiKit.DIM)
	st.position = Vector2(66, 3)
	b.add_child(st)
	return b


static func opt_row(kind: String, o: Array, tail: String) -> Control:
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


## One part's stat on the gun card: name, a bar filled to its level
## (out of the gun's cap) and the value; the picked part shows its next
## level in green and the others dim.
func _stat_bar(it: Dictionary, slot: String, y: float) -> Control:
	var gs := GameState
	var key := str(it["type"])
	var lv := int(gs.gun_parts(it)[slot])
	var cap := maxi(gs.part_cap(it), 1)
	var picked := _part == slot
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(row, Vector2(24, y), Vector2(624, STAT_ROW_H))
	if _part != "" and not picked:
		row.modulate.a = 0.45
	var name: String = {"weapon": "피해", "gloves": "장탄·장전", "ring": "조준", "silencer": "총소리", "reach": "사거리", "blast": "폭발 범위"}[Balance.part_role(key, slot)]
	var col: Color = {"weapon": Color("ff8a65"), "gloves": Color("ffd54f"), "ring": Color("4fc3f7"), "silencer": Color("b39ddb")}[slot]
	var nl := UiKit.label(name, 19, UiKit.WHITE)
	nl.position = Vector2(0, 2)
	row.add_child(nl)
	var bg := Panel.new()
	bg.add_theme_stylebox_override("panel", UiKit.box(Color("26262c"), 6, 0))
	UiKit.place(bg, Vector2(100, 11), Vector2(250, 12))
	row.add_child(bg)
	var nxt := mini(lv + 1, cap)
	if picked and nxt > lv:
		var gb := Panel.new()
		gb.add_theme_stylebox_override("panel", UiKit.box(Color(0.37, 0.82, 0.41, 0.7), 6, 0))
		UiKit.place(gb, Vector2(100, 11), Vector2(250.0 * nxt / cap, 12))
		row.add_child(gb)
	var fg := Panel.new()
	fg.add_theme_stylebox_override("panel", UiKit.box(col, 6, 0))
	UiKit.place(fg, Vector2(100, 11), Vector2(maxf(250.0 * minf(float(lv) / cap, 1.0), 6.0), 12))
	row.add_child(fg)
	var txt := _stat_text(key, slot, lv, it)
	if picked and nxt > lv:
		txt += "  →  " + _stat_text(key, slot, nxt, it)
	elif slot == "weapon" and _part == "" and gs.is_worn(int(it["id"])) and int(it["level"]) < gs.item_cap(it):
		# 레벨 업 raises damage too: show what the next level gives (release polish 2).
		txt += "  →  " + _stat_text(key, slot, lv, it, int(it["level"]) + 1)
	var vl := RichTextLabel.new()
	vl.bbcode_enabled = true
	vl.fit_content = true
	vl.scroll_active = false
	vl.autowrap_mode = TextServer.AUTOWRAP_OFF
	vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vl.add_theme_font_size_override("normal_font_size", 18)
	vl.text = "[right]%s[/right]" % (txt.replace("  →  ", "  →  [color=#5fd068]") + ("[/color]" if "→" in txt else ""))
	UiKit.place(vl, Vector2(362, 3), Vector2(262, 26))
	row.add_child(vl)
	return row


## The value a part gives at a level, as shown on the card.
func _stat_text(key: String, slot: String, lv: int, it: Dictionary, gun_lv := -1) -> String:
	match Balance.part_role(key, slot):
		"reach":
			return "+%d%%" % roundi(minf(lv * Balance.REACH_PER_LEVEL, Balance.REACH_CAP) * 100.0)
		"blast":
			return "+%d%%" % roundi(minf(lv * Balance.BLAST_PER_LEVEL, Balance.BLAST_CAP) * 100.0)
	match slot:
		"weapon":
			# The gun's own level counts too, so 레벨 업 moves this number.
			var glv := int(it["level"]) if gun_lv < 0 else gun_lv
			var m := (1.0 + Balance.GUN_LEVEL_BONUS * glv) * Balance.barrel_mult(lv)
			return "+%d%%" % roundi((m - 1.0) * 100.0)
		"gloves":
			return "%d발 · %.2f초" % [Balance.mag_size(key, lv), Balance.reload_time(key, lv)]
		"ring":
			return "+%d%% · 헤드샷 +%.1f%%" % [roundi(lv * Balance.SCOPE_AIM_PER_LEVEL * 100.0), lv * Balance.SCOPE_CRIT_PER_LEVEL * 100.0]
		_:
			return "-%d%%" % roundi(minf(Balance.SILENCER_PER_LEVEL * lv, Balance.SILENCER_CAP) * 100.0)


func _gun_input(e: InputEvent, id: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var it := GameState.item_by_id(id)
		if not it.is_empty():
			detail.open(str(it["type"]), GameState.gun_parts(it), int(it["grade"]))


func _salvage(id: int) -> void:
	var gs := GameState
	var s0 := gs.scrap
	if gs.salvage(id):
		_note = "분해 · 고철 +%d" % (gs.scrap - s0)
		_note_t = 2.0
		_view = -1
		refresh()


func _small_button(text: String, bg: Color, border := Color("4a4a52")) -> Button:
	var b := Button.new()
	b.text = text
	b.size = Vector2(96, 48)
	b.add_theme_font_size_override("font_size", 21)
	UiKit.style_button(b, bg, 24, 2, border)
	b.focus_mode = Control.FOCUS_NONE
	return b


## Gun tab: the four gun parts; armor tab: the six worn pieces + sets.
func _build_row(y: float) -> void:
	var gs := GameState
	for c in _row.get_children():
		c.queue_free()
	if _tab == 0:
		var names := {"weapon": ["barrel", "총열"], "gloves": ["mag", "탄창"], "ring": ["scope", "조준경"], "silencer": ["sil", "소음기"]}
		for n in Balance.GUN_PARTS.size():
			var slot: String = Balance.GUN_PARTS[n]
			var gp := _gun_for_parts()
			var b := _row_tile(names[slot][0], "%s\nLv.%d / %d" % [Balance.part_name(str(gp.get("type", "rifle")), slot), int(GameState.gun_parts(gp)[slot]), GameState.part_cap(gp)], slot == _part)
			UiKit.place(b, at(24 + n * 172, y), Vector2(156, 90))
			b.pressed.connect(_pick_part.bind(slot))
			_row.add_child(b)
	else:
		_build_slots()
		_build_sets()


## Armor tab: the six worn pieces in one row (tap to show one on the card).
func _build_slots() -> void:
	var gs := GameState
	var gap := (672.0 - 6.0 * SLOT_S) / 5.0
	for n in Balance.ARMOR_PARTS.size():
		var s: String = Balance.ARMOR_PARTS[n]
		var it := gs.worn_item(s)
		var sel := s == _armor_slot
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		var gc := Balance.grade_color(int(it["grade"])) if not it.is_empty() else UiKit.LINE
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UiKit.box(Color("221c22") if sel else UiKit.TILE, 16, 0, 4 if sel else 3, Color.WHITE if sel else gc))
		UiKit.place(b, at(24 + n * (SLOT_S + gap), SLOT_Y), Vector2(SLOT_S, SLOT_S))
		b.pressed.connect(_pick_armor.bind(s))
		_row.add_child(b)
		if not it.is_empty():
			var art := UiKit.art_rect(UiKit.armor_art(s, int(it["grade"])), SLOT_S * 0.7)
			art.position = Vector2((SLOT_S - art.size.x) / 2.0, 6)
			art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(art)
			var letter := UiKit.label(Balance.GRADE_LETTERS[int(it["grade"])], 19, gc)
			letter.position = Vector2(8, 0)
			letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(letter)
			var tag := UiKit.set_tag(str(it["type"]), 12)
			tag.position = Vector2(SLOT_S - 7 - tag.get_minimum_size().x, 6)
			b.add_child(tag)
		var nm := UiKit.label(str(Balance.ITEM_SHORT[s]) + ("" if not it.is_empty() else "\n없음"), 16, Color.WHITE if not it.is_empty() else UiKit.DIM)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		nm.size = Vector2(SLOT_S, 26 if not it.is_empty() else 70)
		nm.position = Vector2(0, SLOT_S - nm.size.y - 4)
		if not it.is_empty():
			nm.add_theme_stylebox_override("normal", UiKit.box(Color(0, 0, 0, 0.55), 0, 0))
			nm.position = Vector2(3, SLOT_S - 29)
			nm.size = Vector2(SLOT_S - 6, 24)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(nm)


## Armor tab: one box per set type with its worn count and the best
## bonus it has on (or what the first two pieces would give).
func _build_sets() -> void:
	var gs := GameState
	var w := (672.0 - 2.0 * 8.0) / 3.0
	for n in Balance.SET_ORDER.size():
		var k: String = Balance.SET_ORDER[n]
		var have := int(gs.set_pieces[k])
		var step := gs.set_step(k)
		var sc := UiKit.set_color(k)
		var p := Panel.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, 0, 2, sc if step > 0 else UiKit.LINE))
		UiKit.place(p, at(24 + n * (w + 8.0), SET_Y), Vector2(w, SET_H))
		_row.add_child(p)
		var locked := gs.max_stage < int(Balance.SETS[k]["unlock"])
		var nm := UiKit.label("%s %d/6" % [Balance.SETS[k]["name"], have], 21, sc if have > 0 else Color(1, 1, 1, 0.6))
		nm.position = Vector2(12, 6)
		p.add_child(nm)
		for i in 6:
			var pip := ColorRect.new()
			pip.color = sc if i < have else Color("2e2e34")
			pip.position = Vector2(w - 12 - (6 - i) * 15.0, 17)
			pip.size = Vector2(11, 11)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.add_child(pip)
		var txt := ""
		if locked:
			txt = "%s부터 나와요" % Balance.stage_label(int(Balance.SETS[k]["unlock"]))
		elif step > 0:
			txt = str(Balance.SETS[k]["tiers"][step - 1])
		else:
			txt = "2개: " + str(Balance.SETS[k]["tiers"][0])
		var t := UiKit.label(txt, 15, Color.WHITE if step > 0 else UiKit.DIM)
		t.position = Vector2(12, 40)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(w - 20, 0)
		t.size = Vector2(w - 20, 38)
		t.add_theme_constant_override("line_spacing", -3)
		p.add_child(t)


func _row_tile(icon_name: String, text: String, selected: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiKit.icon(icon_name, 34)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_constant_override("line_spacing", -4)
	b.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, UiKit.box(UiKit.TILE, 16, 10, 3 if selected else 2, UiKit.ACCENT if selected else UiKit.LINE))
	b.add_theme_color_override("font_color", UiKit.WHITE)
	return b


func _build_grid() -> void:
	var gs := GameState
	for c in _grid.get_children():
		c.queue_free()
	var mine := []
	var count := gs.merge_counts()
	for it in gs.items:
		if (gs.item_group(it) == "gun") == (_tab == 0):
			mine.append(it)
	var total := mine.size()
	var f: String = _filter[_tab]
	if f != "all":
		mine = mine.filter(func(it: Dictionary) -> bool: return _kind_key(it) == f)
	mine.sort_custom(_item_order)
	if _empty != null:
		_empty.queue_free()
		_empty = null
	if mine.is_empty() and total > 0:
		_empty = UiKit.label("이 종류는 가방에 없어요", 20, UiKit.DIM)
		_empty.position = Vector2(_scroll.position.x + 8, _scroll.position.y + 10)
		add_child(_empty)
	for c in _grid_title.get_children():
		c.queue_free()
	_grid_title.text = "가방 · %s %d개" % ["총" if _tab == 0 else "방어구", total]
	var shown := _shown()
	for it in mine:
		var id := int(it["id"])
		var sel := not shown.is_empty() and id == int(shown["id"]) and _part == ""
		var same: int = count[gs.gear_entry(it) + "|" + str(it["grade"])].size() if gs.grade_can_rise(int(it["grade"])) else 0
		var cell := ItemCell.new(it, sel, gs.is_worn(id), same)
		cell.pressed.connect(_pick_item.bind(id))
		_grid.add_child(cell)


## Worn first; then by the chosen order (grade, level or newest), with
## the others as tie-breaks.
func _item_order(a: Dictionary, b: Dictionary) -> bool:
	var wa := GameState.is_worn(int(a["id"]))
	var wb := GameState.is_worn(int(b["id"]))
	if wa != wb:
		return wa
	var keys: Array = [["grade", "level", "id"], ["level", "grade", "id"], ["id", "grade", "level"]][_sort]
	for k in keys:
		if int(a[k]) != int(b[k]):
			return int(a[k]) > int(b[k])
	return false


## Filter key of an item: the gun type, or the armor slot.
static func _kind_key(it: Dictionary) -> String:
	return str(it["type"]) if it["kind"] == "gun" else str(it["kind"])


## Chips under the bag title: 전체 + each gun type (or armor slot) with
## how many are in the bag; the sort button on the right cycles orders.
func _build_chips(y: float) -> void:
	for c in _chips.get_children():
		if c != _chip_scroll:
			c.queue_free()
	for c in _chip_row.get_children():
		c.queue_free()
	UiKit.place(_chip_scroll, at(24, y), Vector2(696 - 108 - 8 - 24, CHIP_H))
	var keys: Array = ["all"]
	var names := {"all": "전체"}
	names.merge(Balance.ITEM_SHORT)
	if _tab == 0:
		for w in Balance.WEAPON_ORDER:
			keys.append(w)
			names[w] = Balance.WEAPONS[w]["name"]
	else:
		keys.append_array(Balance.ARMOR_PARTS)
	var n := {}
	for it in GameState.items:
		if (GameState.item_group(it) == "gun") == (_tab == 0):
			var k := _kind_key(it)
			n[k] = int(n.get(k, 0)) + 1
			n["all"] = int(n.get("all", 0)) + 1
	var font := get_theme_default_font()
	for k in keys:
		var on: bool = _filter[_tab] == k
		var b := Button.new()
		b.text = "%s %d" % [names[k], int(n.get(k, 0))] if k != "all" else names[k]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		UiKit.style_button(b, Color("2a1418") if on else UiKit.TILE, 21, 2, UiKit.ACCENT if on else UiKit.LINE)
		b.add_theme_color_override("font_color", Color.WHITE if on else (UiKit.DIM if int(n.get(k, 0)) == 0 else Color("c8c8d0")))
		var w := maxf(62.0, font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 26.0)
		b.custom_minimum_size = Vector2(w, CHIP_H)
		b.pressed.connect(_pick_filter.bind(k))
		_chip_row.add_child(b)
	var sb := Button.new()
	sb.text = "⇅ " + SORTS[_sort]
	sb.focus_mode = Control.FOCUS_NONE
	sb.add_theme_font_size_override("font_size", 18)
	UiKit.style_button(sb, UiKit.TILE, 21, 2, UiKit.LINE)
	UiKit.place(sb, at(696 - 108, y), Vector2(108, CHIP_H))
	sb.pressed.connect(_next_sort)
	_chips.add_child(sb)


func _pick_filter(k: String) -> void:
	_filter[_tab] = k
	if _tab == 1 and k in Balance.ARMOR_PARTS:
		# A part chip also picks that part's tile (and its worn piece).
		_armor_slot = k
		_view = -1
	refresh()


func _next_sort() -> void:
	_sort = (_sort + 1) % SORTS.size()
	refresh()


func _build_action(it: Dictionary) -> void:
	var gs := GameState
	if _part != "":
		var gid := int(_gun_for_parts()["id"])
		var lv := int(GameState.gun_parts(_gun_for_parts())[_part])
		var cost := gs.upgrade_cost(_part, gid)
		var need := gs.upgrade_scrap_cost(_part, gid)
		var maxed := lv >= gs.part_cap(_gun_for_parts())
		var short: String = Balance.part_name(str(_gun_for_parts().get("type", "rifle")), _part)
		var top := lv >= Balance.EQUIP_MAX_LEVEL or int(_gun_for_parts()["grade"]) >= Balance.GRADE_LETTERS.size() - 1
		action.text = ("%s 최고" % short if top else "%s 상한 · 합성으로 등급 업" % short) if maxed else "%s 강화 · 고철 %d · %s G" % [short, need, Balance.format_num(cost)]
		action.disabled = maxed or gs.gold < cost or gs.scrap < need
	elif it.is_empty():
		action.text = "장비 없음"
		action.disabled = true
	elif gs.is_worn(int(it["id"])):
		if int(it["level"]) >= gs.item_cap(it):
			action.text = "레벨 상한 · 합성으로 등급 업"
			action.disabled = true
		else:
			var cost := gs.item_gold_cost(it)
			var need := gs.item_scrap_cost(it)
			action.text = "레벨 업 · 고철 %d · %s G" % [need, Balance.format_num(cost)]
			action.disabled = gs.gold < cost or gs.scrap < need
	else:
		action.text = "장착하기"
		action.disabled = false
		var cur := gs.worn_item("gun")
		if it["kind"] == "gun" and not cur.is_empty():
			# Compare with the gun in hand, parts included, so a fresh gun
			# with bare parts does not look like an upgrade by mistake.
			# Compared as it would be in hand: with 강화 계승 (bug sweep 12-22).
			var d := gs.gun_item_power(gs.carried(it)) / maxf(gs.gun_item_power(cur), 0.001) - 1.0
			action.text = "장착하기 · 화력 %s%d%%" % ["+" if d >= 0.0 else "-", absi(roundi(d * 100.0))]
	action.add_theme_font_size_override("font_size", 28 if action.text.length() < 20 else 24)

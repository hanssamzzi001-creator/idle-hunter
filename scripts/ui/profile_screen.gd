class_name ProfileScreen
extends MenuScreen
## Opened from the portrait at the top left: the survivor's 능력치 (every
## stat in one place plus lifetime records), the 도감 (zombies met and the
## best grade found per gear type, each adding a small permanent bonus)
## and 업적 (tiers that pay scrap once).

signal growth_requested

const HEAD := preload("res://assets/ui/hero_head.png")
const CODEX_ART := {
	"walker": preload("res://assets/ui/codex/walker.png"),
	"runner": preload("res://assets/ui/codex/runner.png"),
	"brute": preload("res://assets/ui/codex/brute.png"),
	"shadow": preload("res://assets/ui/codex/shadow.png"),
	"bloater": preload("res://assets/ui/codex/bloater.png"),
	"burner": preload("res://assets/ui/codex/burner.png"),
	"crawler": preload("res://assets/ui/codex/crawler.png"),
	"spitter": preload("res://assets/ui/codex/spitter.png"),
	"screamer": preload("res://assets/ui/codex/screamer.png"),
	"riot": preload("res://assets/ui/codex/riot.png"),
	"leaper": preload("res://assets/ui/codex/leaper.png"),
	"brood": preload("res://assets/ui/codex/brood.png"),
	"elite": preload("res://assets/ui/codex/elite.png"),
	"boss_tank": preload("res://assets/ui/codex/boss_tank.png"),
	"boss_charger": preload("res://assets/ui/codex/boss_charger.png"),
	"boss_final": preload("res://assets/ui/codex/boss_final.png"),
}
const CONTENT_Y := 196.0
const CONTENT_BOTTOM := 1130.0

var _tabs: Array[Button]
var _tab := 0
var _page: Control
var _scroll_y := {}
var _note := ""
## The rebirth button asks once more before it resets the run.
var _confirm := false


func _init() -> void:
	super()
	_tabs = make_tabs(["능력치", "도감", "업적", "환생"], 116, _pick_tab)
	_page = Control.new()
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(_page, Vector2.ZERO, size)
	add_child(_page)
	action.pressed.connect(_act)


func open(tab := 0) -> void:
	_tab = tab
	_note = ""


func _pick_tab(i: int) -> void:
	_tab = i
	_note = ""
	_confirm = false
	refresh()


func _act() -> void:
	match _tab:
		0:
			growth_requested.emit()
		2:
			var paid := GameState.claim_all_achievements()
			_note = "고철 +%d 받았어요" % paid if paid > 0 else ""
			refresh()
		3:
			if not _confirm:
				_confirm = true
				refresh()
				return
			_confirm = false
			GameState.do_rebirth()


func refresh() -> void:
	style_tabs(_tabs, _tab)
	# Keep each tab's scroll where it was across refreshes.
	for c in _page.get_children():
		# Several refreshes can land in one frame: skip boxes already on
		# their way out, and read a new box's pending position, not its 0.
		if c is TouchScroll and not c.is_queued_for_deletion():
			_scroll_y[c.get_meta("tab", _tab)] = c.wanted_vertical()
		c.queue_free()
	action.visible = _tab != 1
	match _tab:
		0:
			_build_stats()
			action.text = "캐릭터 성장"
			action.disabled = false
		1:
			_build_codex()
		2:
			_build_achievements()
			var n := GameState.achievements_ready()
			action.text = "모두 받기 (%d)" % n if n > 0 else (_note if _note != "" else "받을 보상 없음")
			action.disabled = n == 0
		3:
			_build_rebirth()
			var gs := GameState
			if not gs.can_rebirth():
				action.text = "%s부터 환생" % Balance.stage_label(Balance.REBIRTH_FROM)
				action.disabled = true
			else:
				action.text = ("한 번 더 누르면 환생" if _confirm else "환생하기  +%d점" % gs.rebirth_gain())
				action.disabled = false


# --- 능력치 --------------------------------------------------------------------

func _build_stats() -> void:
	var gs := GameState
	var ring := Panel.new()
	ring.add_theme_stylebox_override("panel", UiKit.box(UiKit.TILE, 90, 0, 4, UiKit.ACCENT))
	UiKit.place(ring, at(36, CONTENT_Y), Vector2(180, 180))
	_page.add_child(ring)
	var head := UiKit.art_rect(HEAD, 168)
	head.position = at(42, CONTENT_Y + 6)
	_page.add_child(head)

	var x := 244.0
	_add(UiKit.label("요원 · 생존자", 22, UiKit.DIM), x, CONTENT_Y + 4)
	_add(UiKit.label("Lv.%d" % gs.level, 54), x, CONTENT_Y + 30)
	var need := Balance.exp_to_next(gs.level)
	var bar := _bar(gs.xp / maxf(need, 1.0), Color("d0d0d4"))
	UiKit.place(bar, at(x, CONTENT_Y + 108), Vector2(440, 22))
	_page.add_child(bar)
	var xl := UiKit.label("%s / %s" % [Balance.format_num(gs.xp), Balance.format_num(need)], 16, Color(0, 0, 0, 0.85))
	xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(xl, Vector2.ZERO, Vector2(440, 22))
	bar.add_child(xl)
	_add(UiKit.label("최고 스테이지 %s · 남은 포인트 %d" % [Balance.stage_label(gs.max_stage), gs.stat_points], 21, Color("c8c8d0")), x, CONTENT_Y + 140)

	var crit := gs.crit_chance()
	var rows := [
		["화력", Balance.format_num(gs.attack_power())],
		["체력", Balance.format_num(gs.max_hp())],
		["초당 피해", Balance.format_num(gs.hero_dps())],
		["헤드샷 확률", "%d%%" % roundi(crit * 100.0)],
		["헤드샷 피해", "x%.1f" % gs.crit_mult()],
		["받는 피해", _cut_text(1.0 - gs.damage_taken_mult(false))],
		["연사 간격", "%.2f초" % gs.fire_interval()],
		["재장전", "%.1f초" % (Balance.reload_time(gs.weapon, int(gs.equip["gloves"])) * gs.reload_mult())],
		["이동 속도", "x%.2f" % gs.move_speed_mult()],
		["발소리", "x%.2f" % (float(gs.suit_info()["noise"]) * gs.step_noise_mult())],
		["총소리", "x%.2f" % gs.shot_noise_mult()],
		["사거리", "%d" % roundi(gs.weapon_range())],
	]
	var y := CONTENT_Y + 214.0
	_section("전투 능력 · %s 들고 있음" % Balance.WEAPONS[gs.weapon]["name"], y)
	y += 40.0
	y = _grid(rows, y)

	y += 22.0
	_section("기록 (환생해도 남아요)", y)
	y += 40.0
	var found_gear := 0
	for e in Balance.CODEX_GEAR:
		if gs.record["gear"].has(e):
			found_gear += 1
	var recs := [
		["좀비 처치", Balance.format_num(gs.count("kills"))],
		["보스 처치", Balance.format_num(gs.count("bosses"))],
		["쓰러짐", Balance.format_num(gs.count("deaths"))],
		["장비 합성", Balance.format_num(gs.count("merges"))],
		["도감 좀비", "%d / %d" % [gs.found_zombies(), Balance.CODEX_ZOMBIES.size()]],
		["도감 장비", "%d / %d" % [found_gear, Balance.CODEX_GEAR.size()]],
	]
	y = _grid(recs, y)
	y += 14.0
	var bonus := UiKit.label("도감 보너스  화력 +%.1f%% · 체력 +%.1f%%" % [gs.codex_atk_bonus() * 100.0, gs.codex_hp_bonus() * 100.0], 22, UiKit.GOLD)
	_add(bonus, 40, y)


static func _cut_text(cut: float) -> String:
	var pct := roundi(cut * 100.0)
	return "-%d%%" % pct if pct > 0 else "그대로"


## Two columns of label / value rows on a panel; returns the y below it.
func _grid(rows: Array, y: float) -> float:
	var n_rows := ceili(rows.size() / 2.0)
	var h := n_rows * 42.0 + 16.0
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, 0, 2, UiKit.LINE))
	UiKit.place(panel, at(24, y), Vector2(672, h))
	_page.add_child(panel)
	for i in rows.size():
		var cx := 24.0 + 18.0 + (i % 2) * 336.0
		var ry := y + 8.0 + (i / 2) * 42.0
		var k := UiKit.label(rows[i][0], 21, UiKit.DIM)
		UiKit.place(k, at(cx, ry), Vector2(160, 40))
		k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_page.add_child(k)
		var v := UiKit.label(rows[i][1], 23)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UiKit.place(v, at(cx + 140, ry), Vector2(160, 40))
		_page.add_child(v)
	if rows.size() > 2:
		var line := ColorRect.new()
		line.color = UiKit.LINE
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(line, at(360, y + 12), Vector2(2, h - 24))
		_page.add_child(line)
	return y + h


func _section(text: String, y: float) -> void:
	_add(UiKit.label(text, 24), 32, y)


func _add(c: Control, x: float, y: float) -> void:
	c.position = at(x, y)
	_page.add_child(c)


func _bar(ratio: float, fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = clampf(ratio, 0.0, 1.0)
	bar.add_theme_stylebox_override("background", UiKit.box(Color("2a2a30"), 11, 0))
	bar.add_theme_stylebox_override("fill", UiKit.box(fill, 11, 0))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


func _scroll(top: float) -> VBoxContainer:
	var sc := TouchScroll.new()
	sc.set_meta("tab", _tab)  # a tab switch must not hand this spot to the next tab
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.place(sc, at(24, top), Vector2(676, CONTENT_BOTTOM + UiKit.EXTRA_H - top))
	_page.add_child(sc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.custom_minimum_size = Vector2(672, 0)
	sc.add_child(col)
	var keep: int = _scroll_y.get(_tab, 0)
	sc.keep_vertical(keep)
	return col


# --- 도감 ----------------------------------------------------------------------

func _build_codex() -> void:
	var gs := GameState
	var head := UiKit.label("도감 보너스  화력 +%.1f%% (별 %d개) · 체력 +%.1f%% (등급 %d단계)" % [
		gs.codex_atk_bonus() * 100.0, gs.codex_stars_total(), gs.codex_hp_bonus() * 100.0, gs.codex_grade_steps()], 20, UiKit.GOLD)
	_add(head, 32, CONTENT_Y)
	var col := _scroll(CONTENT_Y + 40)
	col.add_child(UiKit.label("좀비 %d / %d  ·  처치할수록 별이 늘어요 (별 하나 화력 +%.1f%%)" % [
		gs.found_zombies(), Balance.CODEX_ZOMBIES.size(), Balance.CODEX_ATK_PER_STAR * 100.0], 20, UiKit.DIM))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	for e in Balance.CODEX_ZOMBIES:
		grid.add_child(_zombie_card(e))
	col.add_child(UiKit.label("장비 · 얻어 본 최고 등급 (한 단계마다 체력 +%.1f%%)" % (Balance.CODEX_HP_PER_GRADE * 100.0), 20, UiKit.DIM))
	var g2 := GridContainer.new()
	g2.columns = 4
	g2.add_theme_constant_override("h_separation", 8)
	g2.add_theme_constant_override("v_separation", 8)
	col.add_child(g2)
	for e in Balance.CODEX_GEAR:
		g2.add_child(_gear_card(e))


func _card(h: float, border: Color) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(162, h)
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.TILE, 16, 0, 2, border))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _zombie_card(e: String) -> Panel:
	var gs := GameState
	var kills := gs.codex_kills(e)
	var stars := Balance.codex_stars(e, kills)
	var known := kills > 0
	var boss := e.begins_with("boss_") or e == "elite"
	var p := _card(238, (Color("6a1a1e") if boss else UiKit.LINE) if known else Color("232328"))
	var art := UiKit.art_rect(CODEX_ART[e], 140)
	art.position = Vector2(11, 6)
	if not known:
		art.modulate = Color(0, 0, 0, 0.9)
	p.add_child(art)
	var name := UiKit.label(Balance.codex_name(e) if known else "???", 20, UiKit.WHITE if known else UiKit.DIM)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(name, Vector2(0, 146), Vector2(162, 28))
	p.add_child(name)
	var sub := UiKit.label("처치 %s" % Balance.format_num(kills) if known else "아직 못 만났어요", 16, UiKit.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(sub, Vector2(0, 174), Vector2(162, 24))
	p.add_child(sub)
	var steps: Array[int] = Balance.CODEX_BOSS_STARS if boss else Balance.CODEX_KILL_STARS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.place(row, Vector2(0, 202), Vector2(162, 24))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	for i in steps.size():
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(16, 16)
		dot.add_theme_stylebox_override("panel", UiKit.box(UiKit.GOLD if i < stars else Color("2e2e34"), 8, 0))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cc := CenterContainer.new()
		cc.custom_minimum_size = Vector2(18, 24)
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cc.add_child(dot)
		row.add_child(cc)
	return p


func _gear_card(e: String) -> Panel:
	var gs := GameState
	var known: bool = gs.record["gear"].has(e)
	var g := int(gs.record["gear"].get(e, 0))
	var gc := Balance.grade_color(g) if known else Color("232328")
	var p := _card(150, gc)
	var art: Control
	if e.begins_with("gun:"):
		art = UiKit.art_rect(UiKit.gun_art(e.substr(4), g), 136)
		art.position = Vector2(13, -10)
		if not known:
			art.modulate = Color(0, 0, 0, 0.9)
	else:
		art = UiKit.art_rect(UiKit.armor_art(e, g), 84)
		art.position = Vector2(39, 10)
		if not known:
			art.modulate = Color(0, 0, 0, 0.9)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(art)
	var letter := UiKit.label(Balance.GRADE_LETTERS[g] if known else "?", 24, gc if known else UiKit.DIM)
	letter.position = Vector2(10, 2)
	p.add_child(letter)
	var name := UiKit.label(Balance.codex_name(e), 19, UiKit.WHITE if known else UiKit.DIM)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(name, Vector2(0, 108), Vector2(162, 30))
	p.add_child(name)
	return p


# --- 업적 ----------------------------------------------------------------------

func _build_achievements() -> void:
	var gs := GameState
	var done := 0
	var total := 0
	for a in Balance.ACHIEVEMENTS:
		done += gs.achievement_claimed(a)
		total += a["tiers"].size()
	_add(UiKit.label("달성 %d / %d  ·  단계마다 고철 보상" % [done, total], 20, UiKit.DIM), 32, CONTENT_Y)
	var col := _scroll(CONTENT_Y + 40)
	# Ready ones first, then the rest in list order; finished ones last.
	var order := []
	for a in Balance.ACHIEVEMENTS:
		var finished: bool = gs.achievement_claimed(a) >= a["tiers"].size()
		order.append([0 if gs.achievement_ready(a) > 0 else (2 if finished else 1), order.size(), a])
	order.sort()
	for o in order:
		col.add_child(_achievement_row(o[2]))


func _achievement_row(a: Dictionary) -> Panel:
	var gs := GameState
	var claimed := gs.achievement_claimed(a)
	var ready := gs.achievement_ready(a)
	var tiers: Array = a["tiers"]
	var finished := claimed >= tiers.size()
	var show_t := mini(claimed, tiers.size() - 1)
	var target := int(tiers[show_t])
	var value := gs.achievement_value(a)
	var p := Panel.new()
	p.custom_minimum_size = Vector2(672, 124)
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, 0, 3 if ready > 0 else 2, UiKit.ACCENT if ready > 0 else UiKit.LINE))
	var title := UiKit.label(str(a["name"]), 24, UiKit.WHITE if not finished else UiKit.DIM)
	title.position = Vector2(20, 10)
	p.add_child(title)
	# Tier pips after the name.
	var tx := 20.0 + title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 14.0
	for i in tiers.size():
		var pip := Panel.new()
		pip.add_theme_stylebox_override("panel", UiKit.box(UiKit.GOLD if i < claimed else (UiKit.ACCENT if i < claimed + ready else Color("2e2e34")), 6, 0))
		UiKit.place(pip, Vector2(tx + i * 18.0, 22), Vector2(12, 12))
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(pip)
	var desc := UiKit.label(str(a["desc"]) % _tier_text(a, target), 20, Color("c8c8d0"))
	desc.position = Vector2(20, 48)
	p.add_child(desc)
	var bar := _bar(1.0 if finished else float(value) / maxf(target, 1.0), UiKit.ACCENT if ready > 0 else Color("8a8a92"))
	UiKit.place(bar, Vector2(20, 86), Vector2(420, 18))
	p.add_child(bar)
	var prog := UiKit.label("완료" if finished else "%s / %s" % [_tier_text(a, value) if value >= 0 else "-", _tier_text(a, target)], 17, UiKit.DIM)
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.place(prog, Vector2(20, 60), Vector2(420, 24))
	p.add_child(prog)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	UiKit.place(b, Vector2(466, 26), Vector2(186, 72))
	if finished:
		b.text = "모두 달성"
		b.disabled = true
		UiKit.style_button(b, Color("26262c"), 36)
	else:
		b.text = "받기\n고철 +%d" % _ready_scrap(a) if ready > 0 else "보상\n고철 +%d" % int(a["scrap"][claimed])
		b.disabled = ready == 0
		UiKit.style_button(b, UiKit.ACCENT if ready > 0 else Color("26262c"), 36)
		b.add_theme_constant_override("line_spacing", -4)
		b.pressed.connect(func() -> void:
			var paid := GameState.claim_achievement(str(a["id"]))
			_note = "고철 +%d 받았어요" % paid
			refresh())
	p.add_child(b)
	return p


func _ready_scrap(a: Dictionary) -> int:
	var c := GameState.achievement_claimed(a)
	var t := 0
	for i in range(c, c + GameState.achievement_ready(a)):
		t += int(a["scrap"][i])
	return t


## Stage tiers read as 3-5, grade tiers as letters, the rest as numbers.
func _tier_text(a: Dictionary, v: int) -> String:
	match str(a["stat"]):
		"stage":
			return Balance.stage_label(maxi(v, 1))
		"grade":
			return Balance.GRADE_LETTERS[clampi(v, 0, Balance.GRADE_LETTERS.size() - 1)] if v >= 0 else "-"
	return Balance.format_num(v)


# --- 환생 ----------------------------------------------------------------------

func _build_rebirth() -> void:
	var gs := GameState
	var rb: Dictionary = gs.rebirth
	_add(UiKit.label("환생 포인트 %d점  ·  환생 %d회  ·  최고 %s" % [
		int(rb["points"]), int(rb["count"]), Balance.stage_label(maxi(int(rb["best"]), gs.max_stage))], 22, UiKit.GOLD), 32, CONTENT_Y)
	var col := _scroll(CONTENT_Y + 40)
	var info := Panel.new()
	info.custom_minimum_size = Vector2(672, 200)
	info.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, 0, 3 if _confirm else 2, UiKit.ACCENT if _confirm else UiKit.LINE))
	var lines := []
	if gs.can_rebirth():
		lines.append("지금 환생하면 +%d점  (이번 최고 %s)" % [gs.rebirth_gain(), Balance.stage_label(gs.max_stage)])
	else:
		lines.append("%s에 닿으면 환생할 수 있어요 (지금 %s)" % [Balance.stage_label(Balance.REBIRTH_FROM), Balance.stage_label(gs.max_stage)])
	lines.append("멀리 갈수록 포인트가 커져요  ·  %s에서 %d점" % [Balance.stage_label(Balance.FINAL_STAGE), Balance.rebirth_points(Balance.FINAL_STAGE)])
	lines.append("유지: 도감 · 업적 · 환생 상점 · 엔딩 기록")
	lines.append("초기화: 스테이지 · 레벨 · 골드 · 고철 · 장비 · 드론")
	var kept := gs.kept_items()
	if kept.is_empty():
		lines.append("보관함이 없으면 장비는 모두 사라져요")
	else:
		var names := []
		for it in kept:
			names.append("%s %s" % [Balance.GRADE_LETTERS[int(it["grade"])], GameState.item_name(it)])
		lines.append("보관함: " + ", ".join(names) + " (레벨·부품은 처음부터)")
	for i in lines.size():
		var l := UiKit.label(lines[i], 20 if i > 0 else 24, UiKit.WHITE if i == 0 else Color("c8c8d0"))
		l.position = Vector2(20, 12 + i * 36 + (0 if i == 0 else 6))
		info.add_child(l)
	col.add_child(info)
	if _confirm:
		col.add_child(UiKit.label("환생하면 1-1부터 다시 시작해요. 아래 버튼을 한 번 더 누르세요.", 20, UiKit.ACCENT))
	for key in Balance.REBIRTH_ORDER:
		col.add_child(_rebirth_row(key))


func _rebirth_row(key: String) -> Panel:
	var gs := GameState
	var e: Dictionary = Balance.REBIRTH_SHOP[key]
	var lv := gs.rebirth_level(key)
	var at_max := gs.rebirth_at_max(key)
	var can := gs.can_buy_rebirth(key)
	var p := Panel.new()
	p.custom_minimum_size = Vector2(672, 104)
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, 0, 2, UiKit.LINE))
	var title := UiKit.label("%s  Lv.%d" % [e["name"], lv], 24)
	title.position = Vector2(20, 10)
	p.add_child(title)
	# "지금 → 다음" reads as nothing to something; show what one more level gives.
	var desc_t := ""
	if at_max:
		desc_t = ("지금: " + Balance.rebirth_effect_text(key, lv)) if lv > 0 else "더 멀리 가면 열려요"
	elif lv == 0:
		desc_t = "사면: " + Balance.rebirth_effect_text(key, 1)
	else:
		desc_t = "지금 %s  →  다음 %s" % [Balance.rebirth_effect_text(key, lv), Balance.rebirth_effect_text(key, lv + 1)]
	var desc := UiKit.label(desc_t, 20, Color("c8c8d0"))
	desc.position = Vector2(20, 56)
	p.add_child(desc)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	UiKit.place(b, Vector2(466, 16), Vector2(186, 72))
	if at_max:
		b.text = "최대" if key != "start" or lv > 0 else "기록 부족"
		b.disabled = true
		UiKit.style_button(b, Color("26262c"), 36)
	else:
		b.text = "%d점" % Balance.rebirth_cost(key, lv)
		b.disabled = not can
		UiKit.style_button(b, UiKit.ACCENT if can else Color("26262c"), 36)
		b.pressed.connect(func() -> void:
			GameState.buy_rebirth(key)
			refresh())
	p.add_child(b)
	return p

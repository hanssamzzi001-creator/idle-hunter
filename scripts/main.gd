extends Control
## Main screen, portrait and built for one thumb:
## status bar on top, the auto battle in the middle, and all growth
## controls in a bottom panel within thumb reach.

const PANEL_HEIGHT := 560.0
const ROW_HEIGHT := 92.0
const BG := Color("0b0b0d")
const PANEL_BG := Color("141417")
const ROW_BG := Color("1f1f24")
const ACCENT := Color("e0202a")
const GOLD := Color("f2c94c")

var battle: Battle

var _level_label: Label
var _stage_label: Label
var _gold_label: Label
var _xp_bar: ProgressBar
var _xp_label: Label
var _kill_label: Label
var _boss_box: VBoxContainer
var _boss_bar: ProgressBar
var _hero_bar: ProgressBar
var _boss_time_label: Label
var _boss_button: Button
var _stat_points_label: Label
var _stat_rows := {}
var _equip_rows := {}
var _weapon_rows := {}
var _suit_rows := {}
var _mode_button: Button
var _mode_text := ""
var _defense_rows := {}


func _ready() -> void:
	theme = _make_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Headless runs (tests, balance sims) keep the light 2D path.
	Battle.use_3d = DisplayServer.get_name() != "headless"
	battle = Battle.new()
	add_child(battle)

	_build_top_bar()
	_build_battle_overlay()
	_build_bottom_panel()
	if battle.view:
		var perf := PerfPanel.new(battle.view)
		perf.position = Vector2(550, Battle.AREA_TOP + 110)  # below the boss bars
		add_child(perf)

	GameState.changed.connect(_refresh)
	GameState.leveled_up.connect(battle.celebrate_level_up)
	GameState.offline_reward_ready.connect(_show_offline_popup)
	battle.boss_started.connect(_refresh)
	battle.boss_ended.connect(func(_cleared: bool) -> void: _refresh())
	battle.boss_updated.connect(_on_boss_updated)
	_refresh()
	GameState.check_offline()


# --- Theme -----------------------------------------------------------------

func _box(color: Color, radius := 18, pad := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 28
	t.set_stylebox("normal", "Button", _box(ACCENT))
	t.set_stylebox("hover", "Button", _box(ACCENT.lightened(0.1)))
	t.set_stylebox("pressed", "Button", _box(ACCENT.darkened(0.2)))
	t.set_stylebox("disabled", "Button", _box(Color("2a2a30")))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.45))
	t.set_stylebox("panel", "PanelContainer", _box(PANEL_BG, 0, 16))
	t.set_stylebox("background", "ProgressBar", _box(Color(0, 0, 0, 0.35), 10, 0))
	t.set_stylebox("fill", "ProgressBar", _box(ACCENT, 10, 0))
	t.set_stylebox("panel", "TabContainer", _box(PANEL_BG, 0, 8))
	t.set_stylebox("tab_selected", "TabContainer", _box(ROW_BG, 14, 14))
	t.set_stylebox("tab_unselected", "TabContainer", _box(PANEL_BG, 14, 14))
	t.set_stylebox("tab_hovered", "TabContainer", _box(ROW_BG, 14, 14))
	t.set_font_size("font_size", "TabContainer", 30)
	return t


# --- Layout ----------------------------------------------------------------

func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_bottom = Battle.AREA_TOP
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)

	var row := HBoxContainer.new()
	col.add_child(row)
	_level_label = Label.new()
	_level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_label.add_theme_font_size_override("font_size", 32)
	row.add_child(_level_label)
	_stage_label = Label.new()
	_stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_stage_label)
	_gold_label = Label.new()
	_gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gold_label.add_theme_color_override("font_color", GOLD)
	row.add_child(_gold_label)

	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 26)
	col.add_child(_xp_bar)
	_xp_label = Label.new()
	_xp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_label.add_theme_font_size_override("font_size", 18)
	_xp_bar.add_child(_xp_label)


func _build_battle_overlay() -> void:
	_kill_label = Label.new()
	_kill_label.position = Vector2(24, Battle.AREA_TOP + 16)
	_kill_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.87))
	add_child(_kill_label)

	_boss_box = VBoxContainer.new()
	_boss_box.position = Vector2(40, Battle.AREA_TOP + 16)
	_boss_box.size = Vector2(640, 0)
	_boss_box.add_theme_constant_override("separation", 6)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_box)
	_boss_time_label = Label.new()
	_boss_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_time_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.87))
	_boss_box.add_child(_boss_time_label)
	_boss_bar = _make_bar(Color("e0202a"))
	_boss_box.add_child(_boss_bar)
	_hero_bar = _make_bar(Color("d0d0d4"))
	_hero_bar.custom_minimum_size = Vector2(0, 16)
	_boss_box.add_child(_hero_bar)

	# Idle / direct control. Touching the field switches on its own; the
	# button locks direct control on (or hands back to idle).
	_mode_button = Button.new()
	_mode_button.position = Vector2(20, Battle.AREA_BOTTOM - 66)
	_mode_button.custom_minimum_size = Vector2(150, 52)
	_mode_button.add_theme_font_size_override("font_size", 20)
	_mode_button.pressed.connect(battle.toggle_manual_lock)
	add_child(_mode_button)

	_boss_button = Button.new()
	_boss_button.text = "보스 도전"
	_boss_button.position = Vector2(230, Battle.AREA_TOP + 20)
	_boss_button.size = Vector2(260, 84)
	_boss_button.add_theme_stylebox_override("normal", _box(Color("e0202a")))
	_boss_button.add_theme_stylebox_override("hover", _box(Color("e0202a").lightened(0.1)))
	_boss_button.add_theme_stylebox_override("pressed", _box(Color("e0202a").darkened(0.2)))
	_boss_button.pressed.connect(GameState.request_boss)
	add_child(_boss_button)


func _make_bar(fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size = Vector2(0, 26)
	bar.add_theme_stylebox_override("fill", _box(fill, 10, 0))
	return bar


func _build_bottom_panel() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -PANEL_HEIGHT
	add_child(panel)
	var tabs := TabContainer.new()
	panel.add_child(tabs)

	var growth := _make_tab_list(tabs, "성장")
	_stat_points_label = Label.new()
	_stat_points_label.add_theme_color_override("font_color", Color("e8e8e8"))
	growth.add_child(_stat_points_label)
	for key in ["atk", "hp", "crit"]:
		var row := _make_row(growth, "+1")
		row["button"].pressed.connect(func() -> void: GameState.spend_stat(key))
		_stat_rows[key] = row

	var gear := _make_tab_list(tabs, "장비")
	_section(gear, "총기 선택")
	for key in Balance.WEAPON_ORDER:
		var wrow := _make_row(gear, "장착")
		wrow["button"].pressed.connect(func() -> void: GameState.equip_weapon(key))
		_weapon_rows[key] = wrow
	_section(gear, "총기 개조 (모든 총에 장착)")
	for slot in Balance.GUN_PARTS:
		_add_equip_row(gear, slot)
	_section(gear, "방어복 선택")
	for key in Balance.SUIT_ORDER:
		var srow := _make_row(gear, "착용")
		srow["button"].pressed.connect(func() -> void: GameState.equip_suit(key))
		_suit_rows[key] = srow
	_section(gear, "방어구 강화")
	for slot in Balance.ARMOR_PARTS:
		_add_equip_row(gear, slot)

	var defense := _make_tab_list(tabs, "방어")
	for key in Balance.DEFENSES:
		var row := _make_row(defense, "강화")
		row["button"].pressed.connect(func() -> void: GameState.upgrade_defense(key))
		_defense_rows[key] = row


func _section(parent: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color("e0202a"))
	parent.add_child(l)


func _add_equip_row(parent: VBoxContainer, slot: String) -> void:
	var row := _make_row(parent, "강화")
	row["button"].pressed.connect(func() -> void: GameState.upgrade_equip(slot))
	_equip_rows[slot] = row


## What a part level does, for its row.
func _part_effect(slot: String, lv: int) -> String:
	var b := roundi(lv * Balance.EQUIP_BONUS_PER_LEVEL * 100.0)
	match slot:
		"weapon":
			return "화력 +%d%%" % b
		"gloves":
			return "화력 +%d%% · 연사 +%d%%" % [b, roundi(minf(lv * Balance.MAG_RATE_PER_LEVEL, Balance.MAG_RATE_CAP) * 100.0)]
		"ring":
			return "화력 +%d%% · 헤드샷 +%.1f%%" % [b, lv * Balance.SCOPE_CRIT_PER_LEVEL * 100.0]
		"silencer":
			return "총소리 거리 -%d%% (적이 덜 깨어남)" % roundi(minf(lv * Balance.SILENCER_PER_LEVEL, Balance.SILENCER_CAP) * 100.0)
		"boots":
			return "체력 +%d%% · 발소리 -%d%%" % [b, roundi((1.0 - 1.0 / (1.0 + 0.03 * lv)) * 100.0)]
	return "체력 +%d%%" % b


func _make_tab_list(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	return list


func _make_row(parent: VBoxContainer, button_text: String) -> Dictionary:
	var row_panel := PanelContainer.new()
	row_panel.add_theme_stylebox_override("panel", _box(ROW_BG, 16, 12))
	parent.add_child(row_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row_panel.add_child(row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 0)
	row.add_child(texts)
	var title := Label.new()
	texts.add_child(title)
	var detail := Label.new()
	detail.add_theme_font_size_override("font_size", 22)
	detail.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	texts.add_child(detail)
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(190, ROW_HEIGHT - 24)
	button.add_theme_font_size_override("font_size", 24)
	row.add_child(button)
	return {"title": title, "detail": detail, "button": button}


# --- Refresh ---------------------------------------------------------------

func _process(_delta: float) -> void:
	var t := "수동 고정" if battle.manual_locked else "직접 조작" if battle.manual else "방치 중"
	if t != _mode_text:
		_mode_text = t
		_mode_button.text = t
		var col := Color("e0202a") if battle.manual else Color("2a2a30")
		_mode_button.add_theme_stylebox_override("normal", _box(col, 14, 8))
		_mode_button.add_theme_stylebox_override("hover", _box(col.lightened(0.1), 14, 8))


func _refresh() -> void:
	var gs := GameState
	_level_label.text = "Lv.%d" % gs.level
	_stage_label.text = "스테이지 " + Balance.stage_label(gs.stage)
	_gold_label.text = Balance.format_num(gs.gold) + " G"
	var need := Balance.exp_to_next(gs.level)
	_xp_bar.max_value = need
	_xp_bar.value = gs.xp
	_xp_label.text = "%s / %s" % [Balance.format_num(gs.xp), Balance.format_num(need)]

	var in_boss := battle.in_boss
	_boss_box.visible = in_boss
	_kill_label.visible = not in_boss
	_kill_label.text = "처치 %d / %d" % [gs.kills_in_stage, Balance.KILLS_PER_STAGE]
	_boss_button.visible = not in_boss and gs.boss_ready() and not gs.auto_boss

	_stat_points_label.text = "남은 스탯 포인트: %d" % gs.stat_points
	var stat_info := {
		"atk": ["화력 " + Balance.format_num(gs.attack_power()), "포인트당 +5%%  (현재 +%d%%)" % (gs.stats["atk"] * 5)],
		"hp": ["체력 " + Balance.format_num(gs.max_hp()), "포인트당 +5%%  (현재 +%d%%)" % (gs.stats["hp"] * 5)],
		"crit": ["명중 (헤드샷 %d%%)" % roundi(gs.crit_chance() * 100.0), "포인트당 +1%%, 최대 %d%%" % roundi(Balance.CRIT_CAP * 100.0)],
	}
	for key in _stat_rows:
		var row: Dictionary = _stat_rows[key]
		row["title"].text = stat_info[key][0]
		row["detail"].text = stat_info[key][1]
		row["button"].disabled = gs.stat_points <= 0 or (key == "crit" and gs.crit_chance() >= Balance.CRIT_CAP)

	for key in _weapon_rows:
		var wrow: Dictionary = _weapon_rows[key]
		var w: Dictionary = Balance.WEAPONS[key]
		var owned: bool = gs.weapon_owned(key)
		var on: bool = gs.weapon == key
		wrow["title"].text = str(w["name"]) + ("  (장착 중)" if on else "" if owned else "  (잠김)")
		wrow["detail"].text = "%s · 초당 피해 x%.2f" % [w["desc"], Balance.weapon_dps_mult(key)]
		wrow["button"].text = "장착 중" if on else "장착" if owned else "%s\n도달 시 획득" % Balance.stage_label(int(w["unlock"]))
		wrow["button"].disabled = on or not owned

	for key in _suit_rows:
		var srow: Dictionary = _suit_rows[key]
		var su: Dictionary = Balance.SUITS[key]
		var have: bool = gs.suit_owned(key)
		var worn: bool = gs.suit == key
		srow["title"].text = str(su["name"]) + ("  (착용 중)" if worn else "" if have else "  (잠김)")
		srow["detail"].text = str(su["desc"])
		srow["button"].text = "착용 중" if worn else "착용" if have else "%s\n도달 시 획득" % Balance.stage_label(int(su["unlock"]))
		srow["button"].disabled = worn or not have

	for slot in _equip_rows:
		var row: Dictionary = _equip_rows[slot]
		var lv: int = gs.equip[slot]
		var cost := gs.upgrade_cost(slot)
		var tier_name := ""
		if slot in ["helmet", "armor"]:
			tier_name = Balance.ARMOR_TIER_NAMES[Balance.armor_tier(lv)]
		row["title"].text = "%s%s  +%d" % [(tier_name + " ") if tier_name != "" else "", Balance.EQUIP_NAMES[slot], lv]
		row["detail"].text = _part_effect(slot, lv)
		row["button"].text = "강화\n%s G" % Balance.format_num(cost)
		row["button"].disabled = gs.gold < cost

	for key in _defense_rows:
		var row: Dictionary = _defense_rows[key]
		var lv: int = gs.defenses[key]
		var name: String = Balance.DEFENSE_NAMES[key]
		if not gs.defense_unlocked(key):
			row["title"].text = name + "  (잠김)"
			row["detail"].text = _defense_effect(key, 1)
			row["button"].text = "%s\n해금" % Balance.stage_label(int(Balance.DEFENSE_UNLOCK[key]))
			row["button"].disabled = true
			continue
		var cost := gs.defense_cost(key)
		row["title"].text = name + ("  Lv.%d" % lv if lv > 0 else "  (미건설)")
		row["detail"].text = _defense_effect(key, lv)
		row["button"].text = "%s\n%s G" % ["강화" if lv > 0 else "건설", Balance.format_num(cost)]
		row["button"].disabled = gs.gold < cost


func _defense_effect(key: String, lv: int) -> String:
	var show := maxi(lv, 1)
	match key:
		"wall":
			return "내구도 체력의 %d%%, 서 있는 동안 공격을 막음" % roundi(Balance.wall_hp_ratio(show) * 100.0)
		"turret":
			return "생존자 화력의 %.1f%%로 자동 사격" % (Balance.turret_ratio(show) * 100.0)
		"mine":
			return "%d초마다 설치, 밟으면 화력 x%.2f 폭발" % [int(Balance.MINE_COOLDOWN), Balance.mine_mult(show)]
		"wire":
			return "좀비 속도 -%d%%, 화력의 %.1f%% 가시 피해" % [roundi(Balance.wire_slow(show) * 100.0), Balance.wire_ratio(show) * 100.0]
	return ""


func _on_boss_updated(boss_ratio: float, hero_ratio: float, time_left: float) -> void:
	_boss_bar.value = boss_ratio
	_hero_bar.value = hero_ratio
	_boss_time_label.text = "보스  %.1f초" % time_left


# --- Offline reward popup --------------------------------------------------

func _show_offline_popup(seconds: int, xp_gain: float, gold_gain: float) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(PANEL_BG, 24, 32))
	card.custom_minimum_size = Vector2(560, 0)
	dim.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	card.add_child(col)

	var title := Label.new()
	title.text = "오프라인 보상"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	col.add_child(title)
	var when := Label.new()
	when.text = "%d시간 %d분 동안 사냥했어요" % [seconds / 3600, (seconds % 3600) / 60]
	when.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(when)
	var gains := Label.new()
	gains.text = "경험치 +%s\n골드 +%s" % [Balance.format_num(xp_gain), Balance.format_num(gold_gain)]
	gains.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gains.add_theme_color_override("font_color", GOLD)
	col.add_child(gains)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	col.add_child(buttons)
	var take := Button.new()
	take.text = "받기"
	take.custom_minimum_size = Vector2(0, 88)
	take.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(take)
	var double := Button.new()
	double.text = "광고 보고 2배"
	double.custom_minimum_size = Vector2(0, 88)
	double.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	double.add_theme_stylebox_override("normal", _box(Color("2ea043")))
	double.disabled = not Ads.is_available()
	buttons.add_child(double)

	take.pressed.connect(func() -> void:
		GameState.claim_offline(1.0)
		dim.queue_free())
	double.pressed.connect(func() -> void:
		take.disabled = true
		double.disabled = true
		Ads.show_rewarded(func(ok: bool) -> void:
			GameState.claim_offline(2.0 if ok else 1.0)
			dim.queue_free()))

	await get_tree().process_frame
	card.position = (dim.size - card.size) / 2.0

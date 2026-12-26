extends Control
## Main screen, portrait and built for one thumb:
## status bar on top, the battle filling the rest of the screen, and a
## light HUD over it (fixed stick bottom right, skills fanned above it,
## small round menu buttons bottom left).

const BG := Color("0b0b0d")
const PANEL_BG := Color("141417")
const ROW_BG := Color("1f1f24")
const ACCENT := Color("e0202a")
const GOLD := Color("f2c94c")

var _menu_dirty := false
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
var _mode_button: Button
var _mode_text := ""
var _char_button: Button
var _bag_button: Button
var _defense_button: Button
var _skill_buttons: Array = []
var _points_badge: Label
var _char_screen: CharScreen
var _bag_screen: BagScreen
var _defense_screen: DefenseScreen
var _profile_screen: ProfileScreen
var _daily_screen: DailyScreen
var _settings_screen: SettingsScreen
var _retention: RetentionHud
var _portrait: Button
var _profile_badge: Panel
var _mini_map: MiniMap
var _stakes: StakesHud
var _equip_screen: EquipScreen
var _bag_from_equip := false
var _fade_t := 0.0
const MINI_MAP_SIZE := Vector2(150, 170)
var _perf: Control


func _ready() -> void:
	theme = _make_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Taller phones: the field and the thumb zone reach the real bottom edge.
	UiKit.fit_screen(get_viewport().get_visible_rect().size.y)
	Battle.AREA_BOTTOM = 1280.0 + UiKit.EXTRA_H
	# Headless runs (tests, balance sims) keep the light 2D path.
	Battle.use_3d = DisplayServer.get_name() != "headless"
	battle = Battle.new()
	add_child(battle)

	_build_top_bar()
	_build_battle_overlay()
	_build_mini_map()
	_build_hud()
	# Quality / FPS panel only for measuring on phones: -- perf
	if battle.view and "perf" in OS.get_cmdline_user_args():
		var perf := PerfPanel.new(battle.view)
		_perf = perf
		perf.position = Vector2(550, Battle.AREA_TOP + 300)
		add_child(perf)

	GameState.changed.connect(_refresh)
	GameState.leveled_up.connect(battle.celebrate_level_up)
	GameState.auto_merged.connect(func(res: Array) -> void:
		if _bag_screen.visible:
			_bag_screen.note_auto(res)
		else:
			MergeToast.spawn(self, res, Battle.AREA_TOP + 150.0))
	GameState.offline_reward_ready.connect(_show_offline_popup)
	GameState.ending_reached.connect(_show_ending_popup)
	GameState.rebirthed.connect(func() -> void:
		_open_screen(null)
		battle.restart_run()
		_refresh()
		_show_rebirth_popup())
	battle.boss_started.connect(_refresh)
	battle.boss_ended.connect(func(_cleared: bool) -> void: _refresh())
	_hook_sound()
	battle.boss_updated.connect(_on_boss_updated)
	_refresh()
	GameState.check_offline()
	_debug_args()


## A bag for screenshots: a worn rifle and armor of this grade, plus
## a spread of drops (seeded, so shots repeat).
func _debug_bag(grade: int, lv: int) -> void:
	seed(7)
	var gs := GameState
	gs.items = []
	gs._next_id = 1
	var rifle := gs.new_item("gun", "rifle", grade, lv)
	for p in Balance.GUN_PARTS:
		rifle["parts"][p] = int(gs.equip[p])
	gs.items.append(rifle)
	gs.worn["gun"] = int(rifle["id"])
	# Worn sets for screenshots: 정찰 4 + 돌격 2 (헬멧·어깨·조끼·무릎 정찰).
	var sets := {"helmet": "scout", "shoulder": "scout", "armor": "scout", "hands": "assault", "knee": "scout", "boots": "assault"}
	for slot in Balance.ARMOR_PARTS:
		var it := gs.new_item(slot, sets[slot], maxi(grade - 1 - (1 if slot in ["knee", "hands"] else 0), 0), lv - 6)
		gs.items.append(it)
		gs.worn[slot] = int(it["id"])
	for k in [["gun", "smg", grade], ["gun", "pistol", 0], ["gun", "rifle", grade], ["helmet", "", 0], ["gun", "pistol", 1],
			["armor", "", grade], ["boots", "", 0], ["gun", "smg", 0], ["armor", "", maxi(grade - 1, 0)], ["helmet", "", maxi(grade - 1, 0)],
			["knee", "heavy", grade], ["shoulder", "assault", 0], ["hands", "scout", grade]]:
		var extra := gs.new_item(k[0], k[1], k[2], 1 + randi() % 8)
		if extra["kind"] == "gun":
			extra["parts"]["weapon"] = randi() % 6
			extra["parts"]["gloves"] = randi() % 4
		gs.items.append(extra)
	gs._sync_equip()
	for it in gs.items:
		gs.note_gear(it, false)
	# A lifetime record to fill the codex and achievements.
	gs.record["kills"] = {"walker": 820 * grade, "runner": 140 * grade, "brute": 12 * (grade - 1), "bloater": 3 * grade,
		"boss_tank": 9 * grade, "boss_charger": 8 * grade}
	gs.record["count"] = {"kills": 975 * grade, "bosses": 17 * grade, "deaths": 4, "merges": 3 * grade}
	gs.record["claimed"] = {"stage": 1, "kills": 1}
	randomize()


## Screenshot switches: -- rich / late (mid-game saves, not stored) and
## ui=char|bag|defense to open a menu; allgrades adds one item of every
## grade per kind.
func _debug_args() -> void:
	var args := OS.get_cmdline_user_args()
	if "rich" in args:
		GameState.level = 20
		GameState.stage = 18
		GameState.gold = 52000.0
		GameState.scrap = 140
		GameState.stat_points = 3
		GameState.stats = {"atk": 14, "hp": 10, "crit": 7}
		GameState.max_stage = 18
		GameState.equip = {"weapon": 14, "gloves": 9, "ring": 8, "silencer": 5, "helmet": 0, "shoulder": 0, "armor": 0, "hands": 0, "knee": 0, "boots": 0}
		_debug_bag(1, 18)
		GameState.defenses = {"wall": 4, "turret": 0, "mine": 0, "wire": 0}
		GameState.changed.emit()
	for a in args:
		if a.begins_with("formation="):
			GameState.max_stage = maxi(GameState.max_stage, int(Balance.FORMATIONS[a.substr(10)]["from"]))
			GameState.set_formation(a.substr(10))
	if "late" in args:
		# Stage 35: runners and brutes on the floor, all defenses built.
		GameState.level = 30
		GameState.stage = 35
		GameState.max_stage = 35
		GameState.gold = 2.0e5
		GameState.scrap = 400
		GameState.stats = {"atk": 40, "hp": 30, "crit": 17}
		GameState.equip = {"weapon": 24, "gloves": 22, "ring": 22, "silencer": 20, "helmet": 0, "shoulder": 0, "armor": 0, "hands": 0, "knee": 0, "boots": 0}
		_debug_bag(2, 24)
		GameState.defenses = {"wall": 6, "turret": 2, "mine": 1, "wire": 3}
		GameState.changed.emit()
	for a in args:
		if a.begins_with("jinji="):
			# 진지 look check: -- jinji=1..5 builds every kind at that tier (ring formation).
			var t := clampi(int(a.substr(6)), 1, 5)
			var lv: int = [1, 5, 10, 20, 40][t - 1]
			GameState.max_stage = maxi(GameState.max_stage, 20)
			if not ",".join(args).contains("formation="):
				GameState.set_formation("ring")
			GameState.defenses = {"wall": lv, "turret": lv, "mine": [1, 10, 20, 40, 40][t - 1], "wire": lv}
			GameState.changed.emit()
	if "codexall" in args:
		for e in Balance.CODEX_ZOMBIES:
			GameState.record_kill(e)
	if "final" in args:
		# A run at the final stage with points to spend: -- final [ending]
		GameState.stage = Balance.FINAL_STAGE
		GameState.max_stage = Balance.FINAL_STAGE
		GameState.rebirth["points"] = 64
		GameState.rebirth["count"] = 1
		GameState.rebirth["best"] = 80
		GameState.rebirth["shop"]["atk"] = 6
		GameState.rebirth["shop"]["keep"] = 1
		GameState.changed.emit()
	if "boss" in args:
		# Boss fight HUD check: -- boss starts the boss after 4 s.
		get_tree().create_timer(4.0).timeout.connect(func() -> void: battle._start_boss())
	if "mergeset" in args:
		# Sets ready to merge: one more D rifle, two more E pistols, F boots x3.
		var g := GameState.worn_item("gun")
		for k in [["gun", str(g["type"]), int(g["grade"]), 6], ["gun", "pistol", 1, 4], ["gun", "pistol", 1, 2],
				["boots", "", 0, 3], ["boots", "", 0, 1]]:
			GameState.items.append(GameState.new_item(k[0], k[1], k[2], k[3]))
		GameState.changed.emit()
	if "autotoast" in args:
		# A drop that auto merges a few seconds in (battle toast check).
		get_tree().create_timer(2.0).timeout.connect(func() -> void:
			GameState.auto_merge = true
			GameState.add_item(GameState.new_item("boots", "", 0, 1)))
	if "allgrades" in args:
		# One of every grade for each gun and armor kind (picture check).
		for g in Balance.GRADE_LETTERS.size():
			for k in [["gun", "rifle"], ["gun", "pistol"], ["gun", "smg"], ["gun", "shotgun"], ["helmet", ""], ["shoulder", ""], ["armor", ""], ["hands", ""], ["knee", ""], ["boots", ""]]:
				var it := GameState.new_item(k[0], k[1], g, 1)
				GameState.items.append(it)
				GameState.note_gear(it, false)
		GameState.changed.emit()
	for a in args:
		if a.begins_with("gun="):
			# Hold a gun of this type: -- gun=sniper [ggrade=4] (part levels kept).
			var key := a.substr(4)
			var gg := 3
			for b in args:
				if b.begins_with("ggrade="):
					gg = int(b.substr(7))
			if Balance.WEAPONS.has(key):
				var it := GameState.new_item("gun", key, gg, 12)
				for p in Balance.GUN_PARTS:
					it["parts"][p] = int(GameState.equip[p])
				GameState.items.append(it)
				GameState.max_stage = maxi(GameState.max_stage, int(Balance.WEAPONS[key]["unlock"]))
				GameState.equip_item(int(it["id"]))
				GameState.changed.emit()
		if a.begins_with("snap="):
			# Save a screenshot after a few seconds and quit: -- snap=/tmp/a.png [snapat=6]
			var at := 6.0
			for b in args:
				if b.begins_with("snapat="):
					at = float(b.substr(7))
			var path := a.substr(5)
			get_tree().create_timer(at).timeout.connect(func() -> void:
				get_viewport().get_texture().get_image().save_png(path)
				get_tree().quit())
	if "newguns" in args:
		# One of each newer gun type, mixed grades (bag picture check).
		for k in ["lmg", "sniper", "flame", "gl"]:
			for g in [0, 2, 4, 6, 8]:
				var it := GameState.new_item("gun", k, g, 1)
				GameState.items.append(it)
				GameState.note_gear(it, false)
		GameState.changed.emit()
	if "ending" in args:
		_show_ending_popup()
	if "vestbag" in args:
		# First-vest check: a vest in the bag, none worn.
		GameState.worn["armor"] = -1
		GameState.items.append(GameState.new_item("armor", Balance.SET_ORDER[0], 0, 1))
		GameState.changed.emit()
	if "fall" in args:
		# Down card check: the survivor falls 6 s after start.
		get_tree().create_timer(6.0).timeout.connect(battle._on_hero_down)
	if "rebirthnow" in args:
		GameState.do_rebirth()
	for a in args:
		if a.begins_with("ui="):
			var sc: Variant = {"char": _char_screen, "bag": _bag_screen, "defense": _defense_screen, "profile": _profile_screen,
				"daily": _daily_screen, "settings": _settings_screen, "equip": _equip_screen}.get(a.substr(3))
			if sc != null:
				_open_screen(sc)
	if "tab2" in args:
		_bag_screen._pick_tab(1)
	if "pick" in args:
		# Look at the first bag item that is not worn.
		for it in GameState.items:
			if not GameState.is_worn(int(it["id"])) and (it["kind"] == "gun") == (_bag_screen._tab == 0):
				_bag_screen._pick_item(int(it["id"]))
				break
	for a in args:
		if a.begins_with("ptab="):
			_profile_screen._pick_tab(int(a.substr(5)))
	if "confirm" in args:
		_profile_screen._confirm = true
		_profile_screen.refresh()
	for a in args:
		if a.begins_with("filt="):
			_bag_screen._pick_filter(a.substr(5))
		elif a == "sort":
			_bag_screen._next_sort()
		elif a.begins_with("part="):
			_bag_screen._pick_part(a.substr(5))
	if "merge" in args:
		_bag_screen._merge_now()
	# First-user layer: -- guide=N (jump to guide step N, features before
	# it open), dtab=1 (출석 tab), card=bag (show a feature card).
	for a in args:
		if a.begins_with("guide="):
			Guide.step = int(a.substr(6))
			Guide.opened = Guide.opened.filter(func(f: String) -> bool: return f.begins_with("skill:"))
			for i in mini(Guide.step, Guide.STEPS.size()):
				if Guide.STEPS[i].has("open"):
					Guide.opened.append(Guide.STEPS[i]["open"])
			Guide.changed.emit()
		elif a.begins_with("dtab="):
			_daily_screen.open(int(a.substr(5)))
			_daily_screen.refresh()
		elif a.begins_with("card="):
			_retention._queue_card(a.substr(5))
	if "detail" in args:
		_bag_screen.detail.open(GameState.weapon)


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
	var psb := _box(PANEL_BG, 0, 12)
	psb.content_margin_right = 18
	panel.add_theme_stylebox_override("panel", psb)
	add_child(panel)
	# Top left: the survivor's portrait with the level under it; tap for
	# 능력치 / 도감 / 업적. The stage, gold and exp bar sit to its right.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	panel.add_child(top)
	_portrait = Button.new()
	_portrait.custom_minimum_size = Vector2(86, 86)
	_portrait.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed"]:
		_portrait.add_theme_stylebox_override(st, UiKit.box(UiKit.TILE, 43, 0, 3, UiKit.ACCENT if st == "pressed" else Color("8a8a92")))
	_portrait.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var face := UiKit.art_rect(load("res://assets/ui/hero_head.png"), 78)
	face.position = Vector2(4, 4)
	_portrait.add_child(face)
	_level_label = Label.new()
	_level_label.add_theme_font_size_override("font_size", 17)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pill := UiKit.box(Color(0.05, 0.05, 0.06, 0.92), 12, 0, 2, Color("8a8a92"))
	pill.content_margin_left = 6
	pill.content_margin_right = 6
	_level_label.add_theme_stylebox_override("normal", pill)
	UiKit.place(_level_label, Vector2(13, 66), Vector2(60, 26))
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.add_child(_level_label)
	_profile_badge = Panel.new()
	_profile_badge.add_theme_stylebox_override("panel", UiKit.box(UiKit.ACCENT, 9, 0, 2, Color("0b0b0d")))
	UiKit.place(_profile_badge, Vector2(66, 2), Vector2(18, 18))
	_profile_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.add_child(_profile_badge)
	top.add_child(_portrait)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(col)

	var row := HBoxContainer.new()
	col.add_child(row)
	_stage_label = Label.new()
	_stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_kill_label.position = Vector2(16, Battle.AREA_TOP + 14)
	_kill_label.add_theme_font_size_override("font_size", 26)
	_kill_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.92))
	var pill := UiKit.box(Color(0, 0, 0, 0.6), 20, 4)
	pill.content_margin_left = 16
	pill.content_margin_right = 16
	_kill_label.add_theme_stylebox_override("normal", pill)
	add_child(_kill_label)

	_boss_box = VBoxContainer.new()
	_boss_box.position = Vector2(40, Battle.AREA_TOP + 16)
	_boss_box.size = Vector2(640, 0)
	_boss_box.add_theme_constant_override("separation", 6)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_box)
	_boss_time_label = Label.new()
	_boss_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Bright ground under it: white with a thick dark outline (release polish 7).
	_boss_time_label.add_theme_color_override("font_color", Color.WHITE)
	_boss_time_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_boss_time_label.add_theme_constant_override("outline_size", 8)
	_boss_time_label.add_theme_font_size_override("font_size", 26)
	_boss_box.add_child(_boss_time_label)
	_boss_bar = _make_bar(Color("e0202a"))
	_boss_box.add_child(_boss_bar)
	_hero_bar = _make_bar(Color("d0d0d4"))
	_hero_bar.custom_minimum_size = Vector2(0, 16)
	_boss_box.add_child(_hero_bar)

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


## Thumb HUD over the battle (no solid bar): the movement stick sits at
## the bottom right (drawn by the battle), round menu buttons and the
## mode switch fan out from the bottom left. Menus open full screen.
func _build_hud() -> void:
	var shade := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.gradient = Gradient.new()
	grad.gradient.set_color(0, Color(0, 0, 0, 0))
	grad.gradient.set_color(1, Color(0, 0, 0, 0.7))
	grad.fill_from = Vector2(0, 0)
	grad.fill_to = Vector2(0, 1)
	shade.texture = grad
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	UiKit.place(shade, Vector2(0, 940 + UiKit.EXTRA_H), Vector2(720, 340))
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	# One-hand layout (option G): the stick is fixed at the bottom right
	# (drawn by the battle); the four skills fan out above-left of it,
	# inside the right thumb's reach; the menus, used between fights, sit
	# small at the bottom left; the reload button (rounds left) tops the fan.
	var y := 1222.0 + UiKit.EXTRA_H
	# 88 px: about 48 dp on phones, the smallest comfortable touch target.
	_char_button = _hud_button("person", "캐릭터", Vector2(58, y - 4), 88)
	_bag_button = _hud_button("bag", "가방", Vector2(156, y - 4), 88)
	_defense_button = _hud_button("drone", "드론", Vector2(254, y - 4), 88)
	_points_badge = UiKit.badge(_char_button)
	_mode_button = Button.new()
	UiKit.place(_mode_button, Vector2(648 - 44, 938 - 44 + UiKit.EXTRA_H), Vector2(88, 88))
	_mode_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	_mode_button.add_theme_font_size_override("font_size", 15)
	_mode_button.pressed.connect(battle.reload_now)
	add_child(_mode_button)

	# In the order they open (stage 1-1, 1-2, ...), so the locked ones read
	# top to bottom instead of jumping around (QA 2026-12-21).
	var order := ["grenade", "aid", "hide", "decoy", "focus"]
	order.sort_custom(func(a: String, b: String) -> bool: return int(Balance.AGENT_SKILLS[a]["unlock"]) < int(Balance.AGENT_SKILLS[b]["unlock"]))
	var fan := UiKit.skill_fan(order.size())
	for i in order.size():
		var sb := SkillButton.new(order[i], battle, UiKit.SKILL_D)
		sb.position = fan[i] - Vector2(UiKit.SKILL_D, UiKit.SKILL_D) / 2.0
		add_child(sb)
		_skill_buttons.append(sb)

	_char_screen = CharScreen.new()
	_bag_screen = BagScreen.new()
	_equip_screen = EquipScreen.new()
	_equip_screen.open_bag.connect(_open_bag_at)
	_defense_screen = DefenseScreen.new()
	_profile_screen = ProfileScreen.new()
	_profile_screen.growth_requested.connect(_open_screen.bind(_char_screen))
	_char_screen.open_requested.connect(func(what: String) -> void:
		if what == "rebirth":
			_profile_screen.open(3)
			_open_screen(_profile_screen)
		else:
			_open_feature(what))
	_portrait.pressed.connect(func() -> void:
		_profile_screen.open(2 if GameState.achievements_ready() > 0 else 0)
		_open_screen(_profile_screen))
	_daily_screen = DailyScreen.new()
	_settings_screen = SettingsScreen.new()
	_settings_screen.set_view(battle.view)
	# First-user layer: guide quest line, 출석/미션/설정, locks, finger, cards.
	_retention = RetentionHud.new(self)
	add_child(_retention)
	_retention.open_feature.connect(_open_feature)
	# What is at stake: backpack line, 포위전 line, crossroads card.
	_stakes = StakesHud.new(self, battle)
	add_child(_stakes)
	# Menus go on top of every battle layer: a toast, the crossroads card or
	# a battle line never shows over an open menu (QA 2026-12-21).
	for sc in _screens():
		add_child(sc)
		if sc == _bag_screen:
			# Back to the 장비 screen when the bag was opened from it.
			sc.close_requested.connect(func() -> void:
				_open_screen(_equip_screen if _bag_from_equip else null))
		else:
			sc.close_requested.connect(_open_screen.bind(null))
	_retention.open_settings.connect(_open_screen.bind(_settings_screen))
	_settings_screen.replay_cards.connect(func() -> void:
		_open_screen(null)
		_retention.replay_cards())
	_char_button.pressed.connect(_open_screen.bind(_char_screen))
	# 가방 opens the 장비 screen (survivor + worn gear); its slots lead into the bag.
	_bag_button.pressed.connect(_open_screen.bind(_equip_screen))
	_defense_button.pressed.connect(_open_screen.bind(_defense_screen))


func _hud_button(icon_name: String, text: String, center: Vector2, d: float) -> Button:
	var b := UiKit.round_button(icon_name, text, d)
	# Compact for the bottom row: smaller icon and caption so it stays round.
	b.icon = UiKit.icon(icon_name, int(d * 0.34), UiKit.WHITE, 2.2)
	b.add_theme_font_size_override("font_size", 17)
	for st in ["normal", "hover", "pressed"]:
		var sb := b.get_theme_stylebox(st) as StyleBoxFlat
		sb.content_margin_top = d * 0.15
		sb.content_margin_bottom = 0
	b.size = Vector2(d, d)
	b.position = center - Vector2(d, d) / 2.0
	add_child(b)
	return b


## Small floor plan at the top right (below the boss bars in a boss
## fight).
func _build_mini_map() -> void:
	_mini_map = MiniMap.new(battle)
	_mini_map.size = MINI_MAP_SIZE
	_mini_map.position = Vector2(720 - 14 - MINI_MAP_SIZE.x, Battle.AREA_TOP + 14)
	add_child(_mini_map)


func _screens() -> Array:
	return [_char_screen, _bag_screen, _defense_screen, _profile_screen, _daily_screen, _settings_screen, _equip_screen]


## A guide / feature card asks for a menu: 캐릭터, 가방, 진지, 미션, 출석.
func _open_feature(f: String) -> void:
	if not Guide.is_open(f):
		return
	match f:
		"char":
			_open_screen(_char_screen)
		"bag":
			_open_screen(_bag_screen)
		"camp":
			_open_screen(_defense_screen)
		"daily", "attend":
			_daily_screen.open(1 if f == "attend" else 0)
			_open_screen(_daily_screen)


## Music by fight (field / boss), effects for skills, settings applied to
## the 3D view.
func _hook_sound() -> void:
	Settings.apply_view(battle.view)
	Sfx.music("field")
	battle.boss_started.connect(func() -> void:
		Sfx.music("boss")
		Sfx.play("boss")
		Settings.buzz(120))
	battle.boss_ended.connect(func(cleared: bool) -> void:
		Sfx.music("field")
		if cleared:
			Sfx.play("clear"))
	battle.skill_cast.connect(func(k: String) -> void:
		Daily.note("skills")
		Sfx.play("sk_" + k if Sfx.SOUNDS.has("sk_" + k) else "skill"))
	battle.hero_down.connect(func() -> void: Sfx.play("down"))
	battle.drone_ability.connect(func(kind: String, _from: Vector2, _to: Vector2) -> void:
		Sfx.play(kind))
	GameState.leveled_up.connect(func(_lv: int) -> void: Sfx.play("level_up"))
	GameState.item_dropped.connect(func(_it: Dictionary, kept: bool) -> void:
		if kept:
			Sfx.play("drop"))


## A slot on the 장비 screen: the bag at that part (gun tab or the armour
## part's filter).
func _open_bag_at(slot: String) -> void:
	_open_screen(_bag_screen)
	_bag_from_equip = true
	_bag_screen._pick_tab(0 if slot == "gun" else 1)
	if slot != "gun":
		_bag_screen._pick_armor(slot)
		_bag_screen._pick_filter(slot)


func _open_screen(sc: Variant) -> void:
	if sc != _bag_screen:
		_bag_from_equip = false
	for s in _screens():
		s.visible = s == sc
	if sc != null:
		if sc == _bag_screen:
			_bag_screen.open()
		sc.refresh()
	var hud_on: bool = sc == null
	for b in [_char_button, _bag_button, _defense_button, _mode_button] + _skill_buttons:
		b.visible = hud_on
	if _perf:
		_perf.visible = hud_on
	battle.set_stick_visible(hud_on)
	if _retention:
		_retention.set_hud(hud_on, battle.in_boss)


# --- Refresh ---------------------------------------------------------------

func _process(_delta: float) -> void:
	if _menu_dirty and not TouchScroll.busy():
		_menu_dirty = false
		for sc in _screens():
			if sc.visible:
				sc.refresh()
	_fade_over_zombies(_delta)
	var menu: bool = _screens().any(func(x: Control) -> bool: return x.visible)
	battle.menu_open = menu
	var cov := menu or not get_tree().get_nodes_in_group("ui_dim").is_empty()
	if cov != battle.ui_covered:
		battle.ui_covered = cov
		battle._edge_arrow.queue_redraw()
		battle._stick_draw.queue_redraw()
	# Reload button: rounds left, "장전" while reloading (red).
	var busy := battle.reload_left > 0.0
	var t := "장전" if busy else "%d/%d" % [battle.ammo, battle.mag_size()]
	if t != _mode_text:
		_mode_text = t
		_mode_button.text = t
		_mode_button.icon = UiKit.icon("mag", 26, Color.WHITE, 2.4)
		var col := UiKit.ACCENT if busy else Color(0.04, 0.04, 0.05, 0.6)
		UiKit.style_button(_mode_button, col, 40, 3, UiKit.ACCENT if busy else UiKit.WHITE)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := _mode_button.get_theme_stylebox(st) as StyleBoxFlat
			if sb:
				sb.content_margin_top = 10
				sb.content_margin_bottom = 2
				sb.content_margin_left = 2
				sb.content_margin_right = 2
		_mode_button.size = Vector2(88, 88)


func _refresh() -> void:
	var gs := GameState
	_level_label.text = "Lv.%d" % gs.level
	_profile_badge.visible = gs.achievements_ready() > 0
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

	_points_badge.text = str(gs.stat_points)
	_points_badge.visible = gs.stat_points > 0 and Guide.is_open("char")
	_mini_map.position.y = Battle.AREA_TOP + (124.0 if in_boss else 14.0)
	if TouchScroll.busy():
		# A finger is scrolling a menu list: rebuild once it lets go.
		_menu_dirty = true
	else:
		_menu_dirty = false
		for sc in _screens():
			if sc.visible:
				sc.refresh()
	if _retention:
		_retention.set_hud(not _screens().any(func(x: Control) -> bool: return x.visible), in_boss)


func _on_boss_updated(boss_ratio: float, hero_ratio: float, time_left: float) -> void:
	_boss_bar.value = boss_ratio
	_hero_bar.value = hero_ratio
	var fb: Zombie = battle.boss
	if fb != null and fb.is_final:
		_boss_time_label.text = "최종 보스 %s · %d단계  %.1f초" % [fb.boss_kind, fb.phase, time_left]
	else:
		_boss_time_label.text = "보스  %.1f초" % time_left


# --- 1st ending ------------------------------------------------------------

## The final boss fell: the 1st ending, then on to endless stages or a
## rebirth.
func _show_ending_popup() -> void:
	var gs := GameState
	_big_card("1차 엔딩", "최종 보스를 쓰러뜨리고\n도시의 마지막 건물을 되찾았어요", [
		["최고 스테이지", Balance.stage_label(gs.max_stage)],
		["쓰러뜨린 좀비", Balance.format_num(gs.count("kills"))],
		["쓰러뜨린 보스", Balance.format_num(gs.count("bosses"))],
	], "환생 포인트 +%d" % gs.rebirth_gain(), "환생하면 영구 능력치를 사서 더 강하게 다시 시작해요",
		"환생 보러 가기", func() -> void:
			_profile_screen.open(3)
			_open_screen(_profile_screen),
		"계속 더 깊이 싸우기", Callable())


## After a rebirth: what it gave and where to spend it.
func _show_rebirth_popup() -> void:
	var gs := GameState
	var pts := int(gs.rebirth["points"])
	_big_card("환생 완료", "%d번째 환생 · 1-1부터 다시 시작해요" % int(gs.rebirth["count"]), [
		["이번에 받은 포인트", "+%d점" % gs.last_rebirth_gain],
		["쓸 수 있는 포인트", "%d점" % pts],
		["유지된 것", "도감 · 업적 · 환생 상점 · 엔딩 기록"],
	], "+%d점" % gs.last_rebirth_gain, "환생 상점에서 화력·체력·골드를 영구로 올려요",
		"환생 상점 열기", func() -> void:
			_profile_screen.open(3)
			_open_screen(_profile_screen),
		"바로 시작", Callable())


## A full-screen reward card: title, a few record rows, one big gold
## number, a main red button and a quiet second button.
func _big_card(title_t: String, sub_t: String, rows: Array, big_t: String, hint_t: String,
		main_t: String, main_cb: Callable, second_t: String, second_cb: Callable) -> void:
	var dim := ColorRect.new()
	dim.add_to_group("ui_dim")
	dim.color = Color(0.02, 0.02, 0.03, 0.92)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.place(dim, Vector2.ZERO, Vector2(720, 1280 + UiKit.EXTRA_H))
	add_child(dim)
	var y := 250.0 + UiKit.EXTRA_H * 0.3
	var glow := UiKit.label("★", 90, Color(UiKit.GOLD, 0.9))
	glow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(glow, Vector2(0, y - 120), Vector2(720, 110))
	dim.add_child(glow)
	var title := UiKit.label(title_t, 64, UiKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(title, Vector2(0, y), Vector2(720, 84))
	dim.add_child(title)
	var sub := UiKit.label(sub_t, 26, Color("d8d8de"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.place(sub, Vector2(40, y + 96), Vector2(640, 80))
	dim.add_child(sub)
	var box := Panel.new()
	box.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 22, 0, 2, Color(UiKit.GOLD, 0.45)))
	UiKit.place(box, Vector2(60, y + 196), Vector2(600, 30 + rows.size() * 56))
	dim.add_child(box)
	for i in rows.size():
		var k := UiKit.label(str(rows[i][0]), 23, UiKit.DIM)
		UiKit.place(k, Vector2(28, 18 + i * 56), Vector2(260, 40))
		box.add_child(k)
		var v := UiKit.label(str(rows[i][1]), 25, UiKit.WHITE)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UiKit.place(v, Vector2(250, 18 + i * 56), Vector2(322, 40))
		UiKit.fit_font(v, 25, 18)
		box.add_child(v)
	var by := y + 226 + rows.size() * 56 + 24
	var big := UiKit.label(big_t, 54, UiKit.GOLD)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(big, Vector2(0, by), Vector2(720, 70))
	dim.add_child(big)
	var hint := UiKit.label(hint_t, 21, Color("c8c8d0"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.place(hint, Vector2(60, by + 74), Vector2(600, 60))
	dim.add_child(hint)
	var main_b := Button.new()
	main_b.text = main_t
	main_b.focus_mode = Control.FOCUS_NONE
	main_b.add_theme_font_size_override("font_size", 30)
	UiKit.style_button(main_b, UiKit.ACCENT, 48)
	UiKit.place(main_b, Vector2(90, by + 150), Vector2(540, 96))
	dim.add_child(main_b)
	var second := Button.new()
	second.text = second_t
	second.focus_mode = Control.FOCUS_NONE
	second.add_theme_font_size_override("font_size", 24)
	UiKit.style_button(second, Color(0, 0, 0, 0), 44, 2, UiKit.LINE)
	UiKit.place(second, Vector2(160, by + 262), Vector2(400, 88))
	dim.add_child(second)
	main_b.pressed.connect(func() -> void:
		dim.queue_free()
		if main_cb.is_valid():
			main_cb.call())
	second.pressed.connect(func() -> void:
		dim.queue_free()
		if second_cb.is_valid():
			second_cb.call())
	# A short rise so the moment reads as a reward, not a notice.
	dim.modulate.a = 0.0
	var tw := dim.create_tween()
	tw.tween_property(dim, "modulate:a", 1.0, 0.35)
	big.scale = Vector2.ONE * 0.6
	big.pivot_offset = Vector2(360, 35)
	tw.parallel().tween_property(big, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("reward")


# --- Offline reward popup --------------------------------------------------

var _offline_dim: Control


func _show_offline_popup(seconds: int, xp_gain: float, gold_gain: float) -> void:
	# A newer check replaces the open popup (the reward itself has grown).
	if _offline_dim and is_instance_valid(_offline_dim):
		_offline_dim.queue_free()
	var dim := ColorRect.new()
	dim.add_to_group("ui_dim")
	_offline_dim = dim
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
	var hh := seconds / 3600
	var mm := maxi(1, (seconds % 3600) / 60) if hh == 0 else (seconds % 3600) / 60
	when.text = ("%d시간 %d분" % [hh, mm] if hh > 0 else "%d분" % mm) + " 동안 사냥했어요"
	when.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(when)
	var gains := Label.new()
	# Shown with the rebirth bonus, as add_rewards pays it, and with scrap.
	var xp_show := xp_gain * (1.0 + GameState.rebirth_bonus("exp"))
	var gold_show := gold_gain * (1.0 + GameState.rebirth_bonus("gold"))
	var scrap_show := int(GameState.pending_offline.get("scrap", 0))
	gains.text = "경험치 +%s\n골드 +%s" % [Balance.format_num(xp_show), Balance.format_num(gold_show)]
	if scrap_show > 0:
		gains.text += "\n고철 +%d" % scrap_show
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


## The minimap and the lines at the top fade while a zombie is under them,
## so nothing coming from the top is hidden (QA 2026-12-21).
func _fade_over_zombies(delta: float) -> void:
	# The guide line is never faded: it holds the first rewards (받기).
	var over: Array[Control] = [_mini_map, _kill_label]
	if _stakes and _stakes._line:
		over.append(_stakes._line)
	_fade_t -= delta
	if _fade_t <= 0.0:
		_fade_t = 0.1
		var pts: Array[Vector2] = []
		for z in battle._zombies():
			pts.append(battle.to_screen(z.position))
		for c in over:
			if c == null:
				continue
			var r := c.get_global_rect().grow(26.0)
			var hit := false
			for p in pts:
				if r.has_point(p):
					hit = true
					break
			c.set_meta("fade_to", 0.28 if hit else 1.0)
	for c in over:
		if c and c.has_meta("fade_to"):
			c.modulate.a = move_toward(c.modulate.a, float(c.get_meta("fade_to")), delta * 4.0)

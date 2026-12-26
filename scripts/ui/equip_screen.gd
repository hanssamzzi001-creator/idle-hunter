class_name EquipScreen
extends MenuScreen
## 장비: the survivor stands in the middle in 3D (the same model and growth
## look as in battle), the gun and the six armour parts sit around them as
## big grade-coloured slots. A green ▲ on a slot means the bag holds a
## stronger piece; one button puts all of them on. Tapping a slot opens
## the bag at that part (이드 2026-12-21: "주인공이 서 있고 파밍된 아이템이
## 보이는 화면").

signal open_bag(slot: String)

const LEFT := ["helmet", "shoulder", "armor"]
const RIGHT := ["hands", "knee", "boots"]
const SLOT := 128.0
const VIEW_POS := Vector2(160, 214)
const VIEW_SIZE := Vector2(400, 520)

## Tall phones: the survivor's stage grows, everything under it moves down.
var _ex := 0.0

var _slots := {}  # slot -> {"button", "art", "grade", "lv", "up"}
var _power: Label
var _power_up: Label
var _sets: HBoxContainer
var _tiers: Array[Label] = []
var _next: Label
var _halo: TextureRect

var _vp: SubViewport
var _hero: Character3D
var _look: HeroLook
var _ring: Node3D
var _pivot: Node3D
var _look_sig := ""
var _yaw := 0.0
var _drag := false
var _idle_t := 0.0


func _init() -> void:
	super()
	_ex = UiKit.EXTRA_H
	var title := UiKit.label("장비", 32)
	title.position = at(36, 122)
	add_child(title)
	# Growth looks: where the survivor is on the five-step road.
	for i in HeroLook.NAMES.size():
		var t := UiKit.label(str(HeroLook.NAMES[i]), 22)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UiKit.place(t, at(118 + i * 118, 120), Vector2(114, 46))
		add_child(t)
		UiKit.fit_font(t, 22, 18)
		_tiers.append(t)

	_halo = TextureRect.new()
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.62)
	g.fill_to = Vector2(0.5, 0.0)
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(1, 1, 1, 0.32))
	g.gradient.set_color(1, Color(1, 1, 1, 0.0))
	_halo.texture = g
	_halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(_halo, at(VIEW_POS.x - 120, VIEW_POS.y - 20), VIEW_SIZE + Vector2(240, 80 + _ex))
	add_child(_halo)

	if Battle.use_3d:
		_build_view()

	for i in 3:
		_add_slot(LEFT[i], at(22, 222 + i * 150 + _ex * 0.4), Vector2(SLOT, SLOT))
		_add_slot(RIGHT[i], at(720 - 22 - SLOT, 222 + i * 150 + _ex * 0.4), Vector2(SLOT, SLOT))
	_add_slot("gun", at(160, 694 + _ex), Vector2(400, 120))

	var pl := UiKit.label("전투력", 20, UiKit.DIM)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(pl, at(0, 828 + _ex), Vector2(720, 28))
	add_child(pl)
	_power = UiKit.label("", 50)
	_power.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(_power, at(0, 852 + _ex), Vector2(720, 66))
	add_child(_power)
	_power_up = UiKit.label("", 22, Color("5ee07a"))
	UiKit.place(_power_up, at(470, 872 + _ex), Vector2(200, 36))
	add_child(_power_up)
	_sets = HBoxContainer.new()
	_sets.alignment = BoxContainer.ALIGNMENT_CENTER
	_sets.add_theme_constant_override("separation", 8)
	_sets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(_sets, at(0, 926 + _ex), Vector2(720, 32))
	add_child(_sets)
	_next = UiKit.label("", 19, UiKit.DIM)
	_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(_next, at(0, 970 + _ex), Vector2(720, 30))
	add_child(_next)

	action.pressed.connect(_on_action)


# --- 3D survivor ---------------------------------------------------------------

func _build_view() -> void:
	var box := SubViewportContainer.new()
	box.stretch = true
	UiKit.place(box, at(VIEW_POS.x, VIEW_POS.y), VIEW_SIZE + Vector2(0, _ex))
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.gui_input.connect(_on_view_input)
	add_child(box)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	box.add_child(_vp)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("50545c")
	env.environment.ambient_light_energy = 0.9
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true
	env.environment.glow_intensity = 0.6
	_vp.add_child(env)

	var cam := Camera3D.new()
	cam.fov = 30.0
	# Not in the tree yet: set the transform directly (look_at needs the tree).
	var eye := Vector3(0, 1.0, 3.4)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, 0.6, 0) - eye, Vector3.UP), eye)
	_vp.add_child(cam)
	_cam = cam
	# Studio light: warm key from the front left, cool fill, hard rim behind.
	var key := DirectionalLight3D.new()
	key.light_color = Color("fff0dc")
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-35, -30, 0)
	key.shadow_enabled = false
	_vp.add_child(key)
	var fill := OmniLight3D.new()
	fill.light_color = Color("9fb8ff")
	fill.light_energy = 0.8
	fill.omni_range = 6.0
	fill.position = Vector3(1.8, 1.2, 1.6)
	_vp.add_child(fill)
	var rim := OmniLight3D.new()
	rim.name = "Rim"
	rim.light_energy = 3.0
	rim.omni_range = 4.0
	rim.position = Vector3(-0.6, 1.6, -1.4)
	_vp.add_child(rim)
	# A dark round stand to stand on.
	var stand := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.62
	cyl.bottom_radius = 0.66
	cyl.height = 0.06
	stand.mesh = cyl
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("1b1c20")
	sm.metallic = 0.4
	sm.roughness = 0.35
	stand.material_override = sm
	stand.position = Vector3(0, -0.03, 0)
	_vp.add_child(stand)

	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_hero = Character3D.new(BattleView3D.HERO_SCENE, BattleView3D.HERO_HEIGHT)
	_pivot.add_child(_hero)
	# Stands still (no idle sway: 이드 2026-12-26), only the turntable
	# turns. The idle clip's first frame is a natural upright stance.
	_hero.play("idle", 0.0, 0.0)


func _on_view_input(e: InputEvent) -> void:
	# Drag sideways to turn the survivor around.
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		_yaw += (e as InputEventMouseMotion).relative.x * 0.012
		_idle_t = 0.0


## Stand the posed body on the stand and frame it head to toe (the
## packed model's origin is not at its feet).
var _framed := 0
var _cam: Camera3D


func _frame_hero() -> void:
	var sk := _hero.find_child("*", true, false) as Skeleton3D
	for n in _hero.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
	if sk == null:
		return
	var lo := INF
	var hi := -INF
	for i in sk.get_bone_count():
		var y := (sk.global_transform * sk.get_bone_global_pose(i).origin).y
		lo = minf(lo, y)
		hi = maxf(hi, y)
	if lo == INF:
		return
	_hero.position.y -= lo - 0.02
	var h := (hi - lo) * 1.1  # the head reaches above its top bone
	var mid := h * 0.5
	var dist := h * 0.56 / tan(deg_to_rad(_cam.fov * 0.5))
	var eye := Vector3(0, mid + h * 0.18, dist)
	_cam.transform = Transform3D(Basis.looking_at(Vector3(0, mid - h * 0.04, 0) - eye, Vector3.UP), eye)


func _process(delta: float) -> void:
	if not visible or _pivot == null:
		return
	if _framed < 3:
		# A few frames in, once the idle pose is applied.
		_framed += 1
		if _framed == 3:
			_frame_hero()
	_idle_t += delta
	if not _drag and _idle_t > 1.0:
		_yaw += delta * 0.35  # slow turntable when left alone
	_pivot.rotation.y = _yaw


func _apply_look(t: int) -> void:
	# Each armour piece is drawn by its own grade, so a change of any one
	# piece re-dresses the figure (it used to wait for the average tier).
	var slots := {}
	for slot in HeroLook.SLOTS:
		slots[slot] = GameState.armor_grade(slot)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("herotier="):
			slots = {}
	var sig := "%d %s" % [t, slots]
	if _hero == null or sig == _look_sig:
		return
	_look_sig = sig
	if _look == null:
		_look = HeroLook.new(_hero, BattleView3D.HERO_HEIGHT)
		_hero.add_child(_look)
	_look.apply(t, slots)
	if _ring:
		_ring.queue_free()
	_ring = _look.make_ring()
	_ring.scale = Vector3.ONE * 1.6
	_pivot.add_child(_ring)
	var rim := _vp.get_node("Rim") as OmniLight3D
	rim.light_color = Color("ff5a40") if t == 0 else HeroLook.TIERS[t]["accent"]


# --- Slots -------------------------------------------------------------------

func _add_slot(slot: String, pos: Vector2, sz: Vector2) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	UiKit.place(b, pos, sz)
	b.pressed.connect(func() -> void: open_bag.emit(slot))
	add_child(b)
	var art := TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(art, Vector2(8, 8), sz - Vector2(16, 16))
	b.add_child(art)
	var gl := UiKit.label("", 24)
	gl.position = Vector2(10, 2)
	gl.add_theme_constant_override("outline_size", 6)
	gl.add_theme_color_override("font_outline_color", Color.BLACK)
	b.add_child(gl)
	var lv := UiKit.label("", 18)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lv.add_theme_constant_override("outline_size", 6)
	lv.add_theme_color_override("font_outline_color", Color.BLACK)
	UiKit.place(lv, Vector2(sz.x - 100, sz.y - 30), Vector2(90, 26))
	b.add_child(lv)
	var up := UiKit.label("▲", 26, Color("5ee07a"))
	up.add_theme_constant_override("outline_size", 6)
	up.add_theme_color_override("font_outline_color", Color.BLACK)
	up.position = Vector2(sz.x - 28, -8)
	b.add_child(up)
	var empty := UiKit.label(str(Balance.ITEM_SHORT.get(slot, "총")), 18, UiKit.DIM)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiKit.place(empty, Vector2.ZERO, sz)
	b.add_child(empty)
	UiKit.add_tip(b, func() -> String: return _tip(slot))
	_slots[slot] = {"button": b, "art": art, "grade": gl, "lv": lv, "up": up, "empty": empty}


func _tip(slot: String) -> String:
	var it := GameState.worn_item(slot)
	if it.is_empty():
		return "%s 없음 · 눌러서 가방에서 고르기" % Balance.ITEM_SHORT.get(slot, "총")
	return "%s등급 %s · Lv.%d / %d" % [Balance.GRADE_LETTERS[int(it["grade"])], GameState.item_name(it), int(it["level"]), GameState.item_cap(it)]


## Total power with this piece worn instead (tried quietly, then put back),
## so a high-grade piece at a low level is not called "better".
static func _score(it: Dictionary) -> float:
	if it.is_empty():
		return -1.0
	var gs := GameState
	var slot := str(it["kind"])
	var was := int(gs.worn.get(slot, -1))
	var suit := gs.suit
	# A gun taken in hand gets 강화 계승: score it with the carried level.
	var keep_lv := int(it["level"])
	var keep_parts: Variant = it.get("parts")
	if slot == "gun":
		var c := gs.carried(it)
		it["level"] = int(c["level"])
		it["parts"] = c["parts"]
	gs.worn[slot] = int(it["id"])
	gs._sync_equip()
	var p := gs.power()
	if slot == "gun":
		it["level"] = keep_lv
		if keep_parts == null:
			it.erase("parts")
		else:
			it["parts"] = keep_parts
	gs.worn[slot] = was
	gs.suit = suit  # a tie keeps the current look: put it back first
	gs._sync_equip()
	return p


## The strongest piece in the bag for a slot (the worn one if none beats it
## by at least 0.5 %).
static func best_for(slot: String) -> Dictionary:
	var best := GameState.worn_item(slot)
	var top := _score(best)
	for it in GameState.items:
		if str(it["kind"]) == slot and not GameState.is_worn(int(it["id"])):
			var sc := _score(it)
			if sc > top * 1.005 + 0.0001:
				best = it
				top = sc
	return best


static func upgrades() -> Array:
	var out: Array = []
	for slot in ["gun"] + LEFT + RIGHT:
		var b := best_for(slot)
		if not b.is_empty() and not GameState.is_worn(int(b["id"])):
			out.append(int(b["id"]))
	return out


func _on_action() -> void:
	var ups := upgrades()
	if ups.is_empty():
		open_bag.emit("gun")
		return
	var p0 := GameState.power()
	for slot in ["gun"] + LEFT + RIGHT:
		var best := best_for(slot)
		if not best.is_empty() and not GameState.is_worn(int(best["id"])):
			GameState.equip_item(int(best["id"]))
	Sfx.play("reward")
	var gain := GameState.power() / maxf(p0, 1.0) - 1.0
	_power_up.text = "▲ %d%%" % roundi(gain * 100.0) if gain > 0.0005 else ""
	refresh()


func refresh() -> void:
	var gs := GameState
	var grades: Array = []
	for slot in _slots:
		var s: Dictionary = _slots[slot]
		var it := gs.worn_item(slot)
		var g := -1 if it.is_empty() else int(it["grade"])
		grades.append(g)
		var col := Balance.grade_color(maxi(g, 0)) if g >= 0 else Color(1, 1, 1, 0.18)
		var b: Button = s["button"]
		for st in ["normal", "hover", "pressed"]:
			var sb := UiKit.box(Color(0.07, 0.07, 0.09, 0.92) if st != "pressed" else Color(col, 0.25), 18, 0, 4 if g >= 0 else 2, col)
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		(s["empty"] as Label).visible = g < 0
		(s["art"] as TextureRect).texture = null if g < 0 else (UiKit.gun_art(str(it["type"]), g) if slot == "gun" else UiKit.armor_art(slot, g))
		var gl: Label = s["grade"]
		gl.text = "" if g < 0 else str(Balance.GRADE_LETTERS[g]) + ("  " + gs.item_name(it) if slot == "gun" else "")
		gl.add_theme_color_override("font_color", col)
		(s["lv"] as Label).text = "" if g < 0 else "Lv.%d" % int(it["level"])
		var best := best_for(slot)
		(s["up"] as Label).visible = not best.is_empty() and not gs.is_worn(int(best["id"]))
	_power.text = Balance.format_num(gs.power())
	if not visible:
		_power_up.text = ""
	# Set chips: pieces of each armour set worn.
	for c in _sets.get_children():
		c.queue_free()
	for k in Balance.SETS:
		var n := gs.set_step(k)
		var have := int(gs.set_pieces.get(k, 0))
		if have <= 0:
			continue
		var chip := UiKit.label("%s %d/6" % [Balance.SETS[k]["name"], have], 18, UiKit.set_color(k) if n > 0 else UiKit.DIM)
		var sb := UiKit.box(Color("1e1e24"), 12, 0)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		chip.add_theme_stylebox_override("normal", sb)
		_sets.add_child(chip)
	# Growth look: the same tier the battle shows.
	var wg: Array = [grades[_slots.keys().find("gun")]]
	for slot in LEFT + RIGHT:
		wg.append(gs.armor_grade(slot))
	var t := HeroLook.tier_for(wg)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("herotier="):
			t = int(a.substr(9))
	for i in _tiers.size():
		var l := _tiers[i]
		var acc: Color = Color("ff5a40") if i == 0 else HeroLook.TIERS[i]["accent"]
		var on := i == t
		var sb := UiKit.box(Color(acc, 0.9) if on else (Color("1e1e24") if i < t else Color("141417")), 10, 0, 0 if on else 2, Color(acc, 0.5) if i < t else Color("26262c"))
		l.add_theme_stylebox_override("normal", sb)
		l.add_theme_color_override("font_color", Color("111114") if on else (Color(1, 1, 1, 0.8) if i < t else Color(1, 1, 1, 0.3)))
	var acc_now: Color = Color("ff5a40") if t == 0 else HeroLook.TIERS[t]["accent"]
	_halo.modulate = acc_now
	if t < HeroLook.NAMES.size() - 1:
		var need: String = Balance.GRADE_LETTERS[mini((t + 1) * 2, 7)]
		_next.text = "다음 모습 %s · 장비 평균 %s등급" % [HeroLook.NAMES[t + 1], need]
	else:
		_next.text = "최종 모습"
	_apply_look(t)
	var ups := upgrades().size()
	action.text = "▲ 더 센 장비로 한 번에 (%d)" % ups if ups > 0 else "가방 열기"

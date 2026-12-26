class_name UiKit
extends RefCounted
## Shared look for the HUD and menu screens: monochrome + one red, white
## outline icons (built from SVG text at runtime, so no import step), round
## buttons and gun silhouettes.

const BG := Color("0d0d10")
const PANEL := Color("17171b")
const TILE := Color("1d1d22")
const LINE := Color("2e2e34")
const DIM := Color(1, 1, 1, 0.55)
const WHITE := Color("f2f2f4")
const ACCENT := Color("e0202a")
const GOLD := Color("f2c94c")

const _ICONS := {
	"person": '<circle cx="12" cy="7" r="3.5"/><path d="M4.5 20c.5-4.5 3.5-7 7.5-7s7 2.5 7.5 7"/>',
	"bag": '<path d="M5 9h14l-1 11H6z"/><path d="M9 9V7a3 3 0 0 1 6 0v2"/><path d="M9 13h6"/>',
	"shield": '<path d="M12 3l8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6z"/>',
	"auto": '<path d="M12 4a8 8 0 1 0 8 8"/><path d="M20 4v5h-5"/>',
	"hand": '<path d="M8 13V5.5a1.5 1.5 0 0 1 3 0V11"/><path d="M11 10.5V4.5a1.5 1.5 0 0 1 3 0V11"/><path d="M14 10.5V6a1.5 1.5 0 0 1 3 0v8c0 4-2.5 6.5-6 6.5-2.5 0-4-1.2-5.5-3.5L4 14a1.5 1.5 0 0 1 2.5-1.5L8 14"/>',
	"lock": '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
	"x": '<path d="M6 6l12 12M18 6L6 18"/>',
	"plus": '<path d="M12 5v14M5 12h14"/>',
	"barrel": '<path d="M2 10h20v4H2z"/><path d="M6 10v4M18 9v6"/>',
	"mag": '<path d="M8 3h6l1.5 9L14 21H9.5L11 12z"/><path d="M9 7h5.5"/>',
	"scope": '<circle cx="12" cy="12" r="7.5"/><path d="M12 2v6M12 16v6M2 12h6M16 12h6"/>',
	"sil": '<path d="M2 10h4v4H2z"/><rect x="6" y="8.5" width="16" height="7" rx="1.5"/><path d="M10 8.5v7M14 8.5v7M18 8.5v7"/>',
	"helmet": '<path d="M3.5 16a8.5 8.5 0 0 1 17 0v1.5h-17z"/><path d="M12 7.5v5M3.5 17.5h17"/>',
	"vest": '<path d="M8 3L4 6v14h16V6l-4-3-1.5 3h-5z"/><path d="M4 12h16M12 6v14"/>',
	"boot": '<path d="M7 3h5v9l6.5 3v4.5H5V15l2-3z"/><path d="M5 17.5h13.5"/>',
	"suit": '<path d="M8 3L3 6l2 5 2-1v11h10V10l2 1 2-5-5-3-2 2h-2z"/>',
	"suit_assault": '<path d="M8 3L3 6l2 5 2-1v11h10V10l2 1 2-5-5-3-2 2h-2z"/><path d="M8.5 12h3v3h-3zM12.5 12h3v3h-3zM12 5v16"/>',
	"suit_scout": '<path d="M12 2c-3.5 0-5.5 2.6-5.5 6v2L3 12l2.5 9h13L21 12l-3.5-2V8c0-3.4-2-6-5.5-6z"/><path d="M9 9.5c1.8 1.3 4.2 1.3 6 0"/>',
	"suit_heavy": '<path d="M7 4h10l3 3v5l-2 1v8H6v-8l-2-1V7z"/><path d="M8.5 8h7v5h-7zM8.5 16h7M12 4v4"/>',
	"wall": '<path d="M3 8h18v12H3z"/><path d="M3 14h18M9 8v6M15 8v6M6 14v6M12 14v6M18 14v6"/><path d="M5 8l1-3h12l1 3"/>',
	"turret": '<circle cx="10" cy="13" r="5"/><path d="M14 11h8v3h-8"/><path d="M6 18l-2 3h12l-2-3"/>',
	"missile": '<path d="M5 19l3-3"/><path d="M8 16l9-9 3-3-3 3"/><path d="M14 4h6v6l-9 9-6-6z"/><path d="M4 14l-1 6 6-1"/>',
	"drone": '<path d="M12 3l8 15-8-4-8 4z"/><path d="M12 3v-1"/><circle cx="12" cy="11" r="1.5"/>',
	"zap": '<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>',
	"mine": '<ellipse cx="12" cy="15" rx="8" ry="4"/><path d="M12 11V7"/><circle cx="12" cy="6" r="1.5"/>',
	"grenade": '<circle cx="11" cy="14" r="6.5"/><path d="M9 7.5h4v-2h-4z"/><path d="M13 6l4-2.5 1.5 1.5"/><path d="M8 13h6M8 16h6"/>',
	"hide": '<path d="M2 12s3.6-6 10-6c2 0 3.7.6 5.1 1.4M22 12s-3.6 6-10 6c-2 0-3.7-.6-5.1-1.4"/><path d="M9.5 14.5a3.5 3.5 0 0 1 5-5M3 21L21 3"/>',
	"decoy": '<rect x="9" y="11" width="6" height="9" rx="1.2"/><circle cx="12" cy="8" r="1.4"/><path d="M6.5 6.5a7.5 7.5 0 0 0 0 10M17.5 6.5a7.5 7.5 0 0 1 0 10M3.8 4a11 11 0 0 0 0 15M20.2 4a11 11 0 0 1 0 15"/>',
	"focus": '<circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="3.5"/><path d="M12 1.5v5M12 17.5v5M1.5 12h5M17.5 12h5"/>',
	"aid": '<rect x="3.5" y="6.5" width="17" height="13" rx="2"/><path d="M9 6.5V4.5h6v2"/><path d="M12 10v6M9 13h6"/>',
	"list": '<path d="M10 6h10M10 12h10M10 18h10"/><path d="M3.5 6l1.2 1.2L7 5M3.5 12l1.2 1.2L7 11M3.5 18l1.2 1.2L7 17"/>',
	"calendar": '<rect x="3.5" y="5" width="17" height="15.5" rx="2"/><path d="M3.5 10h17M8 3v4M16 3v4M9 15l2 2 4-4"/>',
	"gear": '<circle cx="12" cy="12" r="3.2"/><path d="M12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M5.3 18.7l2.1-2.1M16.6 7.4l2.1-2.1"/>',
	"scrap": '<path d="M12 2.8l8 4.6v9.2l-8 4.6-8-4.6V7.4z"/><circle cx="12" cy="12" r="3.6"/>',
	"coin": '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="5.5"/><path d="M12 9.5v5"/>',
	"check": '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
	"chest": '<rect x="3" y="9" width="18" height="11" rx="1.5"/><path d="M3 9l2-4h14l2 4M3 13h18"/><rect x="10" y="11.5" width="4" height="4" rx=".8"/>',
	"wire": '<path d="M2 12c2-3 4 3 6 0s4 3 6 0 4 3 6 0 2 1 2 1"/><path d="M5 9l1.5 3M9 15l1.5-3M13 9l1.5 3M17 15l1.5-3"/>',
}

## Gun outlines in a 24 x 9 box, for the HUD and the gun cards.
const GUNS := {
	"pistol": [[3, 2], [16, 2], [17, 1], [19.5, 1], [19.5, 4], [13.5, 4], [12, 8.5], [8.5, 8.5], [10, 4], [3, 4]],
	"smg": [[1, 3], [4, 3], [5, 2], [15, 2], [16, 1.5], [21.5, 1.5], [21.5, 3.5], [15, 3.5], [14, 4.5], [12.5, 4.5], [13.5, 8.5], [11, 8.5], [10, 4.5], [7, 4.5], [5, 5.8], [1, 5.8]],
	"rifle": [[1, 3], [5, 3], [6, 2], [17, 2], [18, 1], [23, 1], [23, 4], [20, 4], [20, 5], [16, 5], [15, 6], [13, 6], [12, 8.5], [9.5, 8.5], [10.5, 5], [6, 5], [4, 7], [1, 7]],
	"shotgun": [[1, 3.5], [5, 3.5], [6, 2.5], [23, 2.5], [23, 4], [15, 4], [15, 5.2], [9, 5.2], [8, 4.5], [6, 4.5], [4, 7.2], [1, 7.2]],
	"lmg": [[1, 3], [5, 3], [6, 2], [19, 2], [19, 2.6], [23.5, 2.6], [23.5, 3.6], [19, 3.6], [19, 4.4], [18.6, 4.4], [20, 8.5], [19, 8.5], [17.6, 4.4], [12, 4.4], [12, 6.5], [9, 6.5], [9, 4.4], [6, 4.4], [4, 6.5], [1, 6.5]],
	"sniper": [[1, 4], [5, 4], [6, 3.5], [9, 3.5], [9, 1.5], [15, 1.5], [15, 3.5], [23.5, 3.5], [23.5, 4.3], [15, 4.3], [14, 5.5], [11, 5.5], [10.5, 7.5], [9, 7.5], [9.5, 5], [6, 5], [4, 6.8], [1, 6.8]],
	"flame": [[1, 3.5], [6, 3.5], [6, 2.6], [21.5, 2.6], [21.5, 1.8], [23.5, 1.8], [23.5, 4.2], [16, 4.2], [16, 7.8], [11, 7.8], [11, 4.2], [8, 4.2], [7, 7], [5, 7], [5.5, 4.2], [1, 4.2]],
	"gl": [[5, 1.5], [19, 1.5], [19, 5], [12, 5], [10.5, 8.5], [7.5, 8.5], [8.5, 5], [5, 5]],
}

static var _cache := {}


## Rendered armor picture for an item kind (any of Balance.ARMOR_PARTS): every
## grade has its own look (work gear -> police -> army -> special forces ->
## exosuit -> future suit), pre-rendered from CC0 models.
static func armor_art(kind: String, grade: int) -> Texture2D:
	var file: String = {"helmet": "helmet", "shoulder": "shoulder", "armor": "vest", "hands": "hands", "knee": "knee", "boots": "boots"}.get(kind, "vest")
	return load("res://assets/ui/gear/%s_g%d.png" % [file, clampi(grade, 0, 8)])


## Rendered gun picture for a gun type and grade (a different gun per grade
## band, with scopes / silencers on the higher ones). 640 x 256, transparent.
static func gun_art(key: String, grade: int) -> Texture2D:
	return load("res://assets/ui/gear/%s_g%d.png" % [key, clampi(grade, 0, 8)])


## The same picture shrunk to px (for button icons, which keep the
## texture's own size).
static func armor_icon(kind: String, grade: int, px: int) -> Texture2D:
	var key := "armor/%s/%d/%d" % [kind, grade, px]
	if not _cache.has(key):
		var img := armor_art(kind, grade).get_image()
		img.resize(px, px, Image.INTERPOLATE_LANCZOS)
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## Armor set colour (돌격 olive, 정찰 steel, 중장갑 tan).
static func set_color(key: String) -> Color:
	return Color(str(Balance.SETS[key]["color"])) if Balance.SETS.has(key) else DIM


## Small set-type chip ("돌격" / "정찰" / "중장갑") for an armor piece.
static func set_tag(key: String, font := 14) -> Label:
	var t := label(str(Balance.SETS[key]["name"]) if Balance.SETS.has(key) else "", font, Color("111114"))
	var sb := box(set_color(key), 8, 0)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	t.add_theme_stylebox_override("normal", sb)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func armor_stage(grade: int) -> int:
	return clampi(grade / 2, 0, 3)


static func art_rect(tex: Texture2D, px: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size = Vector2(px, px)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func icon(name: String, px: int, color := WHITE, width := 1.8) -> Texture2D:
	var key := "%s/%d/%s/%.1f" % [name, px, color.to_html(), width]
	if _cache.has(key):
		return _cache[key]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#%s" stroke-width="%.1f" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % [color.to_html(false), width, _ICONS[name]]
	var img := Image.new()
	img.load_svg_from_string(svg, px / 24.0)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func box(color: Color, radius := 18, pad := 12, border := 0, border_color := WHITE) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	if border > 0:
		sb.set_border_width_all(border)
		sb.border_color = border_color
	sb.anti_aliasing = true
	return sb


static func style_button(b: Button, color: Color, radius := 18, border := 0, border_color := WHITE) -> void:
	b.add_theme_stylebox_override("normal", box(color, radius, 6, border, border_color))
	b.add_theme_stylebox_override("hover", box(color.lightened(0.08), radius, 6, border, border_color))
	b.add_theme_stylebox_override("pressed", box(color.darkened(0.25), radius, 6, border, border_color))
	b.add_theme_stylebox_override("disabled", box(Color("2a2a30"), radius, 6, border, Color(border_color, 0.3)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func label(text: String, size := 24, color := WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func place(c: Control, at: Vector2, sz: Vector2) -> Control:
	c.position = at
	c.size = sz
	return c


## A round button: white outline ring, icon over a short label.
static func round_button(icon_name: String, text: String, diameter: float) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = icon(icon_name, int(diameter * 0.4), WHITE, 2.2)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", WHITE)
	b.add_theme_constant_override("h_separation", 0)
	b.size = Vector2(diameter, diameter)
	var pad := int(diameter * 0.16)
	for state in ["normal", "hover", "pressed"]:
		var sb := box(Color(0.04, 0.04, 0.05, 0.6) if state != "pressed" else Color(ACCENT, 0.5), int(diameter / 2.0), pad, 4, WHITE)
		sb.content_margin_top = pad
		sb.content_margin_bottom = pad * 0.5
		sb.shadow_color = Color(1, 1, 1, 0.18)
		sb.shadow_size = 6
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## A small red count bubble on a button's top-right.
static func badge(parent: Control) -> Label:
	var l := label("", 20, Color.WHITE)
	var sb := box(ACCENT, 19, 0)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	l.add_theme_stylebox_override("normal", sb)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(38, 38)
	l.position = Vector2(parent.size.x - 32, -8)
	parent.add_child(l)
	return l


## A gun silhouette scaled into a box; solid or outline only.
static func gun_shape(key: String, width: float, solid: bool, color := WHITE) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := width / 24.0
	holder.custom_minimum_size = Vector2(width, 9.0 * s)
	holder.size = holder.custom_minimum_size
	var pts := PackedVector2Array()
	for p in GUNS.get(key, GUNS["rifle"]):
		pts.append(Vector2(p[0], p[1]) * s)
	if solid:
		var poly := Polygon2D.new()
		poly.polygon = pts
		poly.color = color
		poly.antialiased = true
		holder.add_child(poly)
	else:
		var glow := Line2D.new()
		glow.points = pts
		glow.closed = true
		glow.width = maxf(3.0, s * 0.45) * 3.0
		glow.default_color = Color(color, 0.12)
		glow.joint_mode = Line2D.LINE_JOINT_ROUND
		holder.add_child(glow)
		var line := Line2D.new()
		line.points = pts
		line.closed = true
		line.width = maxf(3.0, s * 0.45)
		line.default_color = color
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.antialiased = true
		holder.add_child(line)
	return holder


## What a part level does, in one line.
static func part_effect(slot: String, lv: int) -> String:
	var b := roundi(lv * Balance.EQUIP_BONUS_PER_LEVEL * (Balance.ARMOR_LEVEL_SHARE if slot in Balance.ARMOR_PARTS else 1.0) * 100.0)
	match slot:
		"weapon":
			return "피해 +%d%%" % roundi(lv * Balance.BARREL_DMG_PER_LEVEL * 100.0)
		"gloves":
			return "장탄수 +%d%% · 재장전 -%d%%" % [roundi(lv * Balance.MAG_SIZE_PER_LEVEL * 100.0), roundi(minf(lv * Balance.MAG_RELOAD_PER_LEVEL, Balance.MAG_RELOAD_CAP) * 100.0)]
		"ring":
			return "조준 빠르기 +%d%% · 헤드샷 +%.1f%%" % [roundi(lv * Balance.SCOPE_AIM_PER_LEVEL * 100.0), lv * Balance.SCOPE_CRIT_PER_LEVEL * 100.0]
		"silencer":
			return "총소리 거리 -%d%%" % roundi(minf(lv * Balance.SILENCER_PER_LEVEL, Balance.SILENCER_CAP) * 100.0)
		"boots":
			return "체력 +%d%% · 발소리 -%d%%" % [b, roundi((1.0 - 1.0 / (1.0 + 0.03 * lv)) * 100.0)]
		"helmet":
			return "체력 +%d%% · 기습 피해 -%d%%" % [b, roundi(Balance.helmet_ambush(lv) * 100.0)]
		"armor":
			return "체력 +%d%% · 받는 피해 -%.1f%%" % [b, Balance.vest_reduction(lv) * 100.0]
	return "체력 +%d%%" % b


## Its one key number, for the short row (full text on a long press).
static func defense_stat(key: String, lv: int) -> String:
	# Each number names what it is a share of, and shows what the next
	# upgrade makes it (release check 12-26: "내구 18%" said nothing).
	var now := _stat_value(key, maxi(lv, 1))
	var head: String = {"wall": "1장에 요원 체력의 ", "turret": "합계 요원 화력의 ", "mine": "공격력 ", "wire": "좀비 속도 "}.get(key, "")
	if lv <= 0:
		return head + now
	var nxt := _stat_value(key, lv + 1)
	return head + now + ("" if nxt == now else " → " + nxt)


static func _stat_value(key: String, lv: int) -> String:
	match key:
		"wall":
			return "%d%%" % roundi(Balance.wall_hp_ratio(lv) * Balance.WALL_PIECE_HP * 100.0)
		"turret":
			var gs := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameState")
			var form: String = str(gs.formation) if gs else "front"
			return "%d%%" % roundi(Balance.turret_ratio(lv) * Balance.formation_count(form, "turret") * 100.0)
		"mine":
			return "x%.1f" % Balance.mine_mult(lv)
		"wire":
			return "-%d%%" % roundi(Balance.wire_slow(lv) * 100.0)
	return ""


## What a defense does at a level (level 1 shown before it is built).
static func defense_effect(key: String, lv: int) -> String:
	var show := maxi(lv, 1)
	match key:
		"wall":
			return "한 칸 내구도 체력의 %d%% · 실드 안에선 받는 피해 -%d%% · 깨져도 다시 충전" % [roundi(Balance.wall_hp_ratio(show) * Balance.WALL_PIECE_HP * 100.0), roundi(Balance.WALL_COVER_REDUCTION * 100.0)]
		"turret":
			# ui_kit is also loaded without autoloads (tests): find the save by path.
			var gs := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameState")
			var form: String = str(gs.formation) if gs else "front"
			return "드론 %d대 · 옆·뒤로 오는 좀비 우선 · 모두 합쳐 화력의 %d%%로 자동 사격" % [Balance.drone_count(show), roundi(Balance.turret_ratio(show) * Balance.formation_count(form, "turret") * 100.0)]
		"mine":
			var gs := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameState")
			var form: String = str(gs.formation) if gs else "front"
			return "드론이 좀비가 몰린 곳에 미사일 · 화력 x%.1f 폭발 · %.1f초마다" % [Balance.mine_mult(show), Balance.missile_every(form)]
		"wire":
			return "%d초마다 드론이 몰린 좀비에 전기 충격 · %.1f초 동안 속도 -%d%%" % [int(Balance.ZAP_EVERY), Balance.ZAP_SLOW_SEC, roundi(Balance.wire_slow(show) * 100.0)]
	return ""


# --- One-hand battle HUD (option G) --------------------------------------

## The movement stick is fixed at the bottom right under the right thumb;
## a touch within STICK_GRAB of its centre takes it.
static var STICK_CENTER := Vector2(578, 1130)
## Screen height beyond the 1280 layout on taller phones (20:9 = ~320).
## Everything in the bottom thumb zone moves down by this much.
static var EXTRA_H := 0.0


## Hold a finger on a control (0.45 s) to read its explanation in a small
## bubble above it (이드: less text on screen, details only on a long
## press). The press that showed the bubble does not also tap the button.
## text can be a Callable returning the text, for values that change.
static func add_tip(c: Control, text: Variant) -> void:
	c.set_meta("tip_text", text)
	if c.has_meta("tip_on"):
		return
	c.set_meta("tip_on", true)
	c.gui_input.connect(func(e: InputEvent) -> void:
		var down := -1
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			down = 1 if e.pressed else 0
		elif e is InputEventScreenTouch:
			down = 1 if e.pressed else 0
		if down == 1:
			var n := int(c.get_meta("tip_n", 0)) + 1
			c.set_meta("tip_n", n)
			c.get_tree().create_timer(0.45).timeout.connect(func() -> void:
				if int(c.get_meta("tip_n", 0)) == n and c.is_visible_in_tree():
					_show_tip(c)
					# Swallow this press: no tap when the finger lifts.
					c.set_block_signals(true))
		elif down == 0:
			c.set_meta("tip_n", int(c.get_meta("tip_n", 0)) + 1)
			if c.is_blocking_signals():
				(func() -> void: c.set_block_signals(false)).call_deferred()
			_hide_tip(c))


static func _show_tip(c: Control) -> void:
	_hide_tip(c)
	var t: Variant = c.get_meta("tip_text")
	var txt := str(t.call()) if t is Callable else str(t)
	if txt == "":
		return
	var l := label(txt, 22)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_stylebox_override("normal", box(Color(0.05, 0.05, 0.06, 0.95), 14, 14, 2, LINE))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.top_level = true
	l.z_index = 100
	# Width from the longest line (an autowrap label has no width of its own).
	var f := l.get_theme_font("font")
	var tw := 0.0
	for line in txt.split("\n"):
		tw = maxf(tw, f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x)
	var w := minf(460.0, tw + 34.0)
	l.custom_minimum_size = Vector2(w, 0)
	c.add_child(l)
	l.size = Vector2(w, 0)
	l.reset_size()
	var r := c.get_global_rect()
	var x := clampf(r.get_center().x - l.size.x / 2.0, 12.0, 708.0 - l.size.x)
	var y := r.position.y - l.size.y - 12.0
	if y < 120.0:
		y = r.end.y + 12.0
	l.global_position = Vector2(x, y)
	c.set_meta("tip_label", l)


static func _hide_tip(c: Control) -> void:
	if c.has_meta("tip_label"):
		var l: Variant = c.get_meta("tip_label")
		if is_instance_valid(l):
			(l as Node).queue_free()
		c.remove_meta("tip_label")


## Shrinks a one-line label's font until its text fits its width, so a
## long line is not cut off (down to min_px, then it is clipped).
static func fit_font(l: Label, max_px: int, min_px := 15) -> void:
	var f := l.get_theme_font("font")
	var px := max_px
	while px > min_px and f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > l.size.x:
		px -= 1
	l.add_theme_font_size_override("font_size", px)


## Fit the layout to the phone: the width is always 720 (keep_width), a
## taller screen adds height at the bottom. Call once before building
## (main.gd also sets Battle.AREA_BOTTOM; UiKit stays free of Battle).
static func fit_screen(h: float) -> void:
	EXTRA_H = maxf(0.0, roundf(h) - 1280.0)
	STICK_CENTER = Vector2(578, 1130 + EXTRA_H)
const STICK_GRAB := 150.0
const STICK_BASE := 96.0
const SKILL_D := 92.0


## Centres of the n skill buttons (up to 5), fanned above-left of the
## stick. A fifth skill tightens the fan so it still fits on screen.
static func skill_fan(n: int) -> Array:
	var step := 30.0 if n <= 4 else 27.0
	var radius := 205.0 if n <= 4 else 212.0
	var out: Array = []
	for i in n:
		var ang := deg_to_rad(100.0 + step * i)
		out.append(STICK_CENTER + Vector2(cos(ang), -sin(ang)) * radius)
	return out

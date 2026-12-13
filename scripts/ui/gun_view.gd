class_name GunView
extends Control
## A rendered gun (pre-lit 3D renders, one layer per part) that shows the
## fitted parts: barrel, magazine, sight and silencer change with their
## levels. Layers share one frame, so they simply stack.

const DIR := "res://assets/ui/guns/"
## Part looks change at these levels: none / 1 / 10 / 20.
const STAGE_LEVELS: Array[int] = [1, 10, 20]

var gun := "rifle"
var levels := {}  # equip slot -> level


static func stage(lv: int) -> int:
	var s := 0
	for need in STAGE_LEVELS:
		if lv >= need:
			s += 1
	return s


## Which picture each part uses for these levels.
static func variants(lv: Dictionary) -> Dictionary:
	var b := maxi(0, stage(int(lv.get("weapon", 0))) - 1)
	return {
		"barrel": b,
		"mag": maxi(0, stage(int(lv.get("gloves", 0))) - 1),
		"scope": stage(int(lv.get("ring", 0))),
		"sil": stage(int(lv.get("silencer", 0))),
	}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Adds a small "tap to enlarge" note at the bottom right.
func add_hint() -> void:
	var l := UiKit.label("눌러서 크게 보기", 17, Color(1, 1, 1, 0.45))
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.name = "Hint"
	add_child(l)


## grade >= 0: show that grade's own rendered gun (one picture); otherwise
## the older layered look built from the part levels.
func show_gun(key: String, part_levels: Dictionary, grade := -1) -> void:
	gun = key
	levels = part_levels
	for c in get_children():
		if c.name != "Hint":
			c.queue_free()
	if grade >= 0:
		var one := TextureRect.new()
		one.texture = UiKit.gun_art(key, grade)
		one.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		one.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		one.set_anchors_preset(Control.PRESET_FULL_RECT)
		one.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(one)
		var h := get_node_or_null("Hint")
		if h:
			move_child(h, -1)
		return
	var v := variants(levels)
	var order := ["barrel", "body", "mag"] if gun == "shotgun" else ["mag", "barrel", "body"]
	order.append_array(["sil", "scope"])
	for layer in order:
		var file := ""
		match layer:
			"body":
				file = "%s_body.png" % gun
			"sil":
				if v["sil"] == 0:
					continue
				file = "%s_sil%d_b%d.png" % [gun, v["sil"], v["barrel"]]
			_:
				file = "%s_%s%d.png" % [gun, layer, v[layer]]
		var tr := TextureRect.new()
		tr.texture = load(DIR + file)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tr)
	var hint := get_node_or_null("Hint")
	if hint:
		move_child(hint, -1)


## Names for what each part looks like now, for the detail window.
static func part_look(gun_key: String, slot: String, lv: int) -> String:
	var v := variants({slot: lv})
	var own := _own_look(gun_key, slot, v)
	if own != "":
		return own
	match slot:
		"weapon":
			return ["표준 총열", "보정기", "롱 배럴 + 제퇴기"][v["barrel"]]
		"gloves":
			if gun_key == "shotgun":
				return ["탄 홀더 없음", "사이드 새들 4발", "새들 6발 + 튜브 연장"][v["mag"]]
			if gun_key == "pistol":
				return ["표준 탄창", "확장 베이스", "롱 탄창"][v["mag"]]
			return ["표준 탄창", "확장 탄창", "드럼 탄창"][v["mag"]]
		"ring":
			return ["기본 가늠자", "레드닷", "홀로그램", "대형 도트" if gun_key == "pistol" else "4배율 스코프"][v["scope"]]
		"silencer":
			return ["없음", "소형 소음기", "중형 소음기", "대형 소음기"][v["sil"]]
	return ""


## Looks for the parts of the newer guns (석궁 / 경기관총 / 화염방사기 /
## 유탄 권총); "" = the usual names.
static func _own_look(gun_key: String, slot: String, v: Dictionary) -> String:
	match [gun_key, slot]:
		["crossbow", "weapon"]:
			return ["나무 활대", "합판 활대", "카본 활대"][v["barrel"]]
		["crossbow", "gloves"]:
			return ["볼트 1발", "빠른 장전 레버", "크랭크 장전기"][v["mag"]]
		["crossbow", "silencer"]:
			return ["없음", "강철 화살촉", "날개 화살촉", "관통 화살촉"][v["sil"]]
		["lmg", "gloves"]:
			return ["탄띠 80발", "탄띠 상자", "대형 탄띠 상자"][v["mag"]]
		["flame", "weapon"]:
			return ["표준 노즐", "고압 노즐", "이중 노즐"][v["barrel"]]
		["flame", "gloves"]:
			return ["연료통", "대형 연료통", "이중 연료통"][v["mag"]]
		["flame", "ring"]:
			return ["기본 분사관", "연장 분사관", "가압 분사관", "장거리 분사관"][v["scope"]]
		["gl", "gloves"]:
			return ["탄 주머니", "탄 띠", "속사 장전기"][v["mag"]]
		["gl", "ring"]:
			return ["충격 신관", "근접 신관", "공중 폭발 신관", "확산 신관"][v["scope"]]
		["sniper", "ring"]:
			return ["기본 가늠자", "4배율 스코프", "8배율 스코프", "12배율 스코프"][v["scope"]]
	return ""

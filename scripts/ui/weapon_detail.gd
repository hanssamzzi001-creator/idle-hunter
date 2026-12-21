class_name WeaponDetail
extends Control
## The big gun window: the rendered gun across the screen with its fitted
## parts listed below. Opened by tapping the gun on a 가방 card.

const TOP := 110.0

var _name: Label
var _sub: Label
var _view: GunView
var _rows := {}


func _init() -> void:
	position = Vector2(0, TOP)
	size = Vector2(720, 1280 + UiKit.EXTRA_H - TOP)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UiKit.BG
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	# A soft pool of light behind the gun.
	var glow := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.gradient = Gradient.new()
	grad.gradient.set_color(0, Color(1, 1, 1, 0.10))
	grad.gradient.set_color(1, Color(1, 1, 1, 0))
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.5, 0.5)
	grad.fill_to = Vector2(0.5, 0.0)
	glow.texture = grad
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	UiKit.place(glow, Vector2(-40, 90), Vector2(800, 420))
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	_name = UiKit.label("", 40)
	_name.position = Vector2(40, 24)
	add_child(_name)
	_sub = UiKit.label("", 22, UiKit.DIM)
	_sub.position = Vector2(40, 80)
	add_child(_sub)
	_view = GunView.new()
	UiKit.place(_view, Vector2(10, 130), Vector2(700, 340))
	add_child(_view)

	var head := UiKit.label("장착 부품", 24, UiKit.DIM)
	head.position = Vector2(40, 500)
	add_child(head)
	var n := 0
	for slot in Balance.GUN_PARTS:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UiKit.box(UiKit.TILE, 18, 0, 2, UiKit.LINE))
		UiKit.place(row, Vector2(40, 544 + n * 112), Vector2(640, 98))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		var ic := TextureRect.new()
		ic.texture = UiKit.icon({"weapon": "barrel", "gloves": "mag", "ring": "scope", "silencer": "sil"}[slot], 52)
		ic.position = Vector2(64, 567 + n * 112)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ic)
		var title := UiKit.label("", 26)
		title.position = Vector2(140, 556 + n * 112)
		add_child(title)
		var look := UiKit.label("", 21, UiKit.DIM)
		look.position = Vector2(140, 594 + n * 112)
		add_child(look)
		var nxt := UiKit.label("", 19, UiKit.DIM)
		nxt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UiKit.place(nxt, Vector2(420, 594 + n * 112), Vector2(240, 30))
		add_child(nxt)
		_rows[slot] = [title, look, nxt]
		n += 1

	var close := Button.new()
	close.icon = UiKit.icon("x", 54)
	close.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(close, Vector2(570, 1030 + UiKit.EXTRA_H), Vector2(120, 120))
	UiKit.style_button(close, Color("26262c"), 60)
	close.pressed.connect(func() -> void: visible = false)
	add_child(close)


## parts: that gun's own part levels (default: the gun in hand).
func open(key: String, parts := {}, grade := -1) -> void:
	var gs := GameState
	var info: Dictionary = Balance.WEAPONS[key]
	_name.text = str(info["name"])
	_sub.text = "%s · 사거리 %d" % [info["desc"], int(info["range"])]
	var lv := {}
	for slot in Balance.GUN_PARTS:
		lv[slot] = int(parts.get(slot, gs.equip[slot]))
	if grade < 0:
		var w := gs.worn_item("gun")
		if not w.is_empty() and str(w["type"]) == key:
			grade = int(w["grade"])
	_view.show_gun(key, lv, grade)
	for slot in _rows:
		var r: Array = _rows[slot]
		var level: int = lv[slot]
		r[0].text = "%s  Lv.%d" % [Balance.part_name(key, slot), level]
		r[1].text = GunView.part_look(key, slot, level)
		var nxt := -1
		for need in GunView.STAGE_LEVELS:
			if level < need and GunView.part_look(key, slot, need) != r[1].text:
				nxt = need
				break
		if grade >= 0:
			# The picture follows the gun's grade now; parts only name their stage.
			r[2].text = "다음 단계 Lv.%d" % nxt if nxt > 0 else "최종 단계"
		else:
			r[2].text = "Lv.%d에 외형 변화" % nxt if nxt > 0 else "최종 외형"
	visible = true

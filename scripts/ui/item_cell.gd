class_name ItemCell
extends Button
## A bag square for one gun or armor piece: grade-coloured frame and
## letter, the gun's outline (or the armor icon), its level, and marks
## for worn, selected and "can merge".

const SIZE := 104.0

var item_id := -1


func _init(it: Dictionary, selected: bool, worn: bool, mergeable: bool, sz := SIZE) -> void:
	item_id = int(it["id"])
	custom_minimum_size = Vector2(sz, sz)
	size = Vector2(sz, sz)
	focus_mode = Control.FOCUS_NONE
	var g := int(it["grade"])
	var gc := Balance.grade_color(g)
	for st in ["normal", "hover", "pressed"]:
		var sb := UiKit.box(Color("221c22") if selected else UiKit.TILE, 16, 0, 4 if selected else 3, Color.WHITE if selected else gc)
		add_theme_stylebox_override(st, sb)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var art: Control
	if it["kind"] == "gun":
		art = UiKit.gun_shape(str(it["type"]), sz * 0.8, true, Color(1, 1, 1, 0.92))
	else:
		var tr := TextureRect.new()
		tr.texture = UiKit.icon({"helmet": "helmet", "armor": "vest", "boots": "boot"}[it["kind"]], int(sz * 0.5), Color(1, 1, 1, 0.92), 2.0)
		tr.size = tr.texture.get_size()
		art = tr
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.position = (Vector2(sz, sz) - art.size) / 2.0 + Vector2(0, 2)
	add_child(art)
	var letter := UiKit.label(Balance.GRADE_LETTERS[g], int(sz * 0.2), gc)
	letter.position = Vector2(8, 1)
	letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(letter)
	var lv := UiKit.label("Lv.%d" % int(it["level"]), int(sz * 0.155), UiKit.DIM)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lv.size = Vector2(sz - 10, 20)
	lv.position = Vector2(2, sz - 26)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lv)
	if worn:
		var tag := UiKit.label("장착", 15, Color.WHITE)
		tag.add_theme_stylebox_override("normal", UiKit.box(UiKit.ACCENT, 8, 0))
		tag.get_theme_stylebox("normal").content_margin_left = 6
		tag.get_theme_stylebox("normal").content_margin_right = 6
		tag.position = Vector2(sz - 44, 4)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tag)
	elif mergeable:
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", UiKit.box(UiKit.GOLD, 7, 0))
		dot.size = Vector2(14, 14)
		dot.position = Vector2(sz - 22, 8)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dot)

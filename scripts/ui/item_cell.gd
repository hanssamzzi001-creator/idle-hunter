class_name ItemCell
extends Button
## A bag square for one gun or armor piece: grade-coloured frame and
## letter, the rendered gun or armor picture, its level, and marks
## for worn and selected. "n/3" on the top right counts the same item of
## the same grade in the bag (gold at 3: ready to merge). Armor pieces
## also carry their set type (돌격·정찰·중장갑) under the letter.

const SIZE := 104.0

var item_id := -1


func _init(it: Dictionary, selected: bool, worn: bool, same := 0, sz := SIZE) -> void:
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
		art = UiKit.art_rect(UiKit.gun_art(str(it["type"]), g), sz * 0.94)
	else:
		art = UiKit.art_rect(UiKit.armor_art(str(it["kind"]), g), sz * 0.74)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.position = (Vector2(sz, sz) - art.size) / 2.0 + Vector2(0, 2)
	add_child(art)
	var letter := UiKit.label(Balance.GRADE_LETTERS[g], int(sz * 0.2), gc)
	letter.position = Vector2(8, 1)
	letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(letter)
	# A bag gun shows the level it would carry over to (강화 계승) in green.
	var lv_n := int(it["level"])
	if it["kind"] == "gun" and not worn:
		lv_n = maxi(lv_n, int(GameState.carried(it)["level"]))
	var lv := UiKit.label("Lv.%d" % lv_n, int(sz * 0.155), Color("7ee08a") if lv_n > int(it["level"]) else UiKit.DIM)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lv.size = Vector2(sz - 10, 20)
	lv.position = Vector2(2, sz - 26)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lv)
	if it["kind"] != "gun":
		# Set type chip under the grade letter.
		var st := UiKit.set_tag(str(it["type"]), maxi(int(sz * 0.12), 11))
		st.position = Vector2(6, sz * 0.27)
		add_child(st)
	if worn:
		var tag := UiKit.label("장착", 15, Color.WHITE)
		tag.add_theme_stylebox_override("normal", UiKit.box(UiKit.ACCENT, 7, 0))
		tag.get_theme_stylebox("normal").content_margin_left = 5
		tag.get_theme_stylebox("normal").content_margin_right = 5
		tag.position = Vector2(7, sz - 27)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tag)
	if same > 0:
		var ready := same >= Balance.MERGE_COUNT
		var n := UiKit.label("%d/%d" % [mini(same, Balance.MERGE_COUNT), Balance.MERGE_COUNT], 15, Color("111114") if ready else Color("d8d8de"))
		n.add_theme_stylebox_override("normal", UiKit.box(UiKit.GOLD if ready else Color("3a3a42"), 9, 0))
		n.get_theme_stylebox("normal").content_margin_left = 6
		n.get_theme_stylebox("normal").content_margin_right = 6
		n.position = Vector2(sz - 42, 3)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(n)

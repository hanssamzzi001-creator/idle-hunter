class_name MergeResult
extends Control
## 합성 완료 popup after 한 번에 합성: each result as before -> after
## with what changed, the scrap paid back and a 확인 button.

const ROW_H := 112.0
const MAX_ROWS := 4

var _card: PanelContainer


func _init() -> void:
	UiKit.place(self, Vector2.ZERO, Vector2(720, 1280 + UiKit.EXTRA_H))
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func show_results(results: Array) -> void:
	for c in get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	UiKit.place(dim, Vector2.ZERO, size)
	add_child(dim)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 24, 28, 2, UiKit.LINE))
	add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_card.add_child(col)
	var title := UiKit.label("합성 완료!", 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	col.add_child(_gap(6))
	var refund := 0
	var equipped := false
	for i in results.size():
		var r: Dictionary = results[i]
		refund += int(r["refund"])
		if i < MAX_ROWS:
			col.add_child(_row(r))
			var line := ColorRect.new()
			line.color = UiKit.LINE
			line.custom_minimum_size = Vector2(0, 2)
			col.add_child(line)
		if bool(r.get("equipped", false)):
			equipped = true
	if results.size() > MAX_ROWS:
		col.add_child(UiKit.label("외 %d개 더 합성" % (results.size() - MAX_ROWS), 20, UiKit.DIM))
	col.add_child(_gap(4))
	if refund > 0:
		col.add_child(UiKit.label("돌려받음: 고철 +%d (재료에 쓴 레벨)" % refund, 21, UiKit.GOLD))
	col.add_child(UiKit.label("더 센 장비가 되어 바로 장착했어요" if equipped else "장착한 장비는 그대로 끼고 있어요", 20, UiKit.DIM))
	col.add_child(_gap(14))
	var ok := Button.new()
	ok.text = "확인"
	ok.custom_minimum_size = Vector2(0, 84)
	ok.add_theme_font_size_override("font_size", 28)
	ok.focus_mode = Control.FOCUS_NONE
	UiKit.style_button(ok, UiKit.ACCENT, 42)
	ok.pressed.connect(func() -> void: visible = false)
	col.add_child(ok)
	_card.size = Vector2(600, 0)
	_card.position = Vector2(60, 360)
	visible = true
	await get_tree().process_frame
	if is_instance_valid(_card):
		_card.size = Vector2(600, 0)
		_card.position = Vector2(60, maxf(180.0, (size.y - _card.size.y) / 2.0 - 40.0))


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _row(r: Dictionary) -> Control:
	var it: Dictionary = r["item"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size = Vector2(0, ROW_H - 12)
	var before := it.duplicate()
	before["grade"] = int(r["from"])
	var a := ItemCell.new(before, false, false, 0, 96.0)
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(a)
	var arrow := UiKit.label("→", 34, UiKit.DIM)
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(arrow)
	var b := ItemCell.new(it, false, GameState.is_worn(int(it["id"])), 0, 96.0)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(b)
	var txt := VBoxContainer.new()
	txt.alignment = BoxContainer.ALIGNMENT_CENTER
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := int(it["grade"])
	txt.add_child(UiKit.label("%s등급 %s" % [Balance.GRADE_LETTERS[g], GameState.item_name(it)], 25, Balance.grade_color(g)))
	var steps := g - int(r["from"])
	var what := "새 옵션" if bool(r["new_line"]) else "옵션 강해짐"
	var sub := "Lv.%d 유지 · %s" % [int(it["level"]), what]
	if steps > 1:
		sub = "%d단계 연속 합성 · %s" % [steps, what]
	txt.add_child(UiKit.label(sub, 19, UiKit.DIM))
	row.add_child(txt)
	return row

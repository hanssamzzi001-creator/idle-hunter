class_name MergeToast
extends PanelContainer
## Battle notice when 자동 합성 merged gear: the new item, what it came
## from, and whether it was put on. Fades out after a moment.

const SHOW_SEC := 2.4


func _init(results: Array) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The best result leads (highest grade).
	var r: Dictionary = results[0]
	for x in results:
		if int(x["item"]["grade"]) > int(r["item"]["grade"]):
			r = x
	var it: Dictionary = r["item"]
	var g := int(it["grade"])
	var gc := Balance.grade_color(g)
	add_theme_stylebox_override("panel", UiKit.box(Color(0.06, 0.06, 0.08, 0.92), 20, 12, 3, gc))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var cell := ItemCell.new(it, false, false, 0, 76.0)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cell)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(UiKit.label("%s등급 %s 완성!" % [Balance.GRADE_LETTERS[g], GameState.item_name(it)], 25, gc))
	var sub := "%s등급 3개가 자동으로 합쳐졌어요" % Balance.GRADE_LETTERS[g - 1]
	if g - int(r["from"]) > 1:
		sub = "%s등급부터 연속으로 합쳐졌어요" % Balance.GRADE_LETTERS[int(r["from"])]
	if bool(r.get("equipped", false)):
		sub += " · 바로 장착"
	if results.size() > 1:
		sub += " · 외 %d개" % (results.size() - 1)
	col.add_child(UiKit.label(sub, 18, Color("c8c8d0")))
	for c in col.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Show over the battle, centred at height y, then fade away.
static func spawn(parent: Control, results: Array, y: float) -> void:
	var t := MergeToast.new(results)
	parent.add_child(t)
	t.modulate.a = 0.0
	await t.get_tree().process_frame
	t.position = Vector2((720.0 - t.size.x) / 2.0, y)
	var tw := t.create_tween()
	tw.tween_property(t, "modulate:a", 1.0, 0.2)
	tw.tween_interval(SHOW_SEC)
	tw.tween_property(t, "modulate:a", 0.0, 0.4)
	tw.tween_callback(t.queue_free)

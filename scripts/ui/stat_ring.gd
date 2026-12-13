class_name StatRing
extends Control
## A round gauge: grey track with a red arc, filled by `ratio`.

var ratio := 0.0:
	set(v):
		ratio = clampf(v, 0.0, 1.0)
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 8.0
	draw_arc(c, r, 0.0, TAU, 64, Color("2a2a30"), 14.0, true)
	if ratio > 0.0:
		draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * ratio, 64, UiKit.ACCENT, 14.0, true)

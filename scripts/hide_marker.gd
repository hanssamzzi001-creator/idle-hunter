extends Node2D
## Floor mark of a hiding spot: four corner ticks, dim until the
## survivor stands in it.

var in_spot := false:
	set(v):
		if v != in_spot:
			in_spot = v
			queue_redraw()
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	modulate.a = (0.75 if in_spot else 0.35) + 0.2 * sin(_t * 4.0)


func _draw() -> void:
	var col := Color("b8c0d0")
	var s := 22.0
	var l := 9.0
	for c in [Vector2(-s, -s), Vector2(s, -s), Vector2(-s, s), Vector2(s, s)]:
		var dx := -signf(c.x) * l
		var dy := -signf(c.y) * l
		draw_line(c, c + Vector2(dx, 0), col, 2.5)
		draw_line(c, c + Vector2(0, dy), col, 2.5)
	if in_spot:
		draw_circle(Vector2.ZERO, 4.0, col)

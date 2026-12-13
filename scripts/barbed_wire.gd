class_name BarbedWire
extends Node2D
## A strip of barbed wire across the road in front of the wall.
## Zombies inside the strip walk slower and take damage over time.

const HALF_WIDTH := 72.0
const HALF_DEPTH := 18.0
## Half the width of this strip (a 진지 board cell, or a full strip).
var half_width := HALF_WIDTH

var level := 0
var _wobble := 0.0


var deployed := false


func covers(p: Vector2) -> bool:
	if level <= 0 or not deployed:
		return false
	var local := (p - position).rotated(-rotation)
	return absf(local.y) <= HALF_DEPTH and absf(local.x) <= half_width


func twang() -> void:
	_wobble = 1.0


func _process(delta: float) -> void:
	if _wobble > 0.0:
		_wobble = move_toward(_wobble, 0.0, delta * 3.0)
		queue_redraw()


func _draw() -> void:
	if Battle.use_3d:
		return
	if level <= 0:
		return
	var wire := Color("5a5a5a")
	for row in 2:
		var y := -8.0 + row * 14.0
		var pts := PackedVector2Array()
		var x := -half_width
		var i := 0
		while x <= half_width:
			pts.append(Vector2(x, y + (5.0 if i % 2 == 0 else -5.0) + sin(x * 0.2) * _wobble * 3.0))
			x += 14.0
			i += 1
		draw_polyline(pts, wire, 2.0)
		for p in pts:
			draw_line(p + Vector2(-3, -3), p + Vector2(3, 3), wire, 1.5)
	for x in [-half_width, -half_width / 2.0, 0.0, half_width / 2.0, half_width]:
		draw_rect(Rect2(Vector2(x - 3, -14), Vector2(6, 26)), Color("6b4a2a"))

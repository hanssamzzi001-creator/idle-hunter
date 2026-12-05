class_name Cover
extends Node2D
## Something the survivor can hide behind: a sandbag wall or a parked car.
## Zombies that reach it bang on it; it shakes when hit.

enum Kind { SANDBAGS, CAR }

var kind: Kind = Kind.SANDBAGS
var body_color := Color("e0524a")
var _shake := 0.0


static func make(k: Kind, at: Vector2) -> Cover:
	var c := Cover.new()
	c.kind = k
	c.position = at
	return c


## Where the survivor crouches: just behind (below) the cover.
func hide_spot() -> Vector2:
	return position + Vector2(0, 44)


## Where zombies stop to attack: just in front of (above) the cover.
func front_y() -> float:
	return position.y - 34.0


func half_width() -> float:
	return 70.0 if kind == Kind.SANDBAGS else 46.0


func bump() -> void:
	_shake = 1.0


func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = move_toward(_shake, 0.0, delta * 5.0)
		queue_redraw()


func _draw() -> void:
	var o := Vector2(randf_range(-3.0, 3.0), randf_range(-1.5, 1.5)) * _shake
	match kind:
		Kind.SANDBAGS:
			_draw_sandbags(o)
		Kind.CAR:
			_draw_car(o)


func _bag(c: Vector2, w: float, h: float) -> void:
	var r := Rect2(c - Vector2(w, h) / 2.0, Vector2(w, h))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("d9c08a")
	sb.set_corner_radius_all(int(h / 2.0))
	sb.border_color = Color("a68a56")
	sb.set_border_width_all(2)
	draw_style_box(sb, r)
	draw_line(c + Vector2(-w * 0.2, -h * 0.25), c + Vector2(-w * 0.2, h * 0.25), Color("b89c66"), 2.0)
	draw_line(c + Vector2(w * 0.2, -h * 0.25), c + Vector2(w * 0.2, h * 0.25), Color("b89c66"), 2.0)


func _draw_sandbags(o: Vector2) -> void:
	draw_rect(Rect2(o + Vector2(-72, 4), Vector2(144, 14)), Color(0, 0, 0, 0.18))
	for i in 4:
		_bag(o + Vector2(-54 + i * 36, 4), 40, 22)
	for i in 3:
		_bag(o + Vector2(-36 + i * 36, -12), 40, 22)


func _draw_car(o: Vector2) -> void:
	var body := Rect2(o + Vector2(-44, -40), Vector2(88, 80))
	draw_rect(Rect2(body.position + Vector2(4, 8), body.size), Color(0, 0, 0, 0.2))
	var sb := StyleBoxFlat.new()
	sb.bg_color = body_color
	sb.set_corner_radius_all(16)
	sb.border_color = body_color.darkened(0.3)
	sb.set_border_width_all(3)
	draw_style_box(sb, body)
	var glass := StyleBoxFlat.new()
	glass.bg_color = Color("bcd7e6")
	glass.set_corner_radius_all(8)
	draw_style_box(glass, Rect2(o + Vector2(-34, -30), Vector2(68, 20)))
	draw_style_box(glass, Rect2(o + Vector2(-34, 14), Vector2(68, 16)))
	draw_rect(Rect2(o + Vector2(-34, -6), Vector2(68, 16)), body_color.darkened(0.12))

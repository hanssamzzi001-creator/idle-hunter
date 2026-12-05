class_name BodyPart
extends Node2D
## A simple drawn shape used as a placeholder "bone sprite".
## Characters are trees of these nodes, animated by rotating and scaling
## the parent nodes, the same way skeletal 2D animation works with real art.

enum Kind { RECT, CIRCLE, ELLIPSE, POLYGON }

var kind: Kind = Kind.RECT
var rect := Rect2()
var center := Vector2.ZERO
var radius := 0.0
var radii := Vector2.ZERO
var points := PackedVector2Array()
var color := Color.WHITE
var outline := Color(0, 0, 0, 0.35)
var outline_width := 2.0


static func make_rect(r: Rect2, c: Color) -> BodyPart:
	var p := BodyPart.new()
	p.kind = Kind.RECT
	p.rect = r
	p.color = c
	return p


static func make_circle(at: Vector2, rad: float, c: Color) -> BodyPart:
	var p := BodyPart.new()
	p.kind = Kind.CIRCLE
	p.center = at
	p.radius = rad
	p.color = c
	return p


static func make_ellipse(at: Vector2, size: Vector2, c: Color) -> BodyPart:
	var p := BodyPart.new()
	p.kind = Kind.ELLIPSE
	p.center = at
	p.radii = size
	p.color = c
	return p


static func make_polygon(pts: PackedVector2Array, c: Color) -> BodyPart:
	var p := BodyPart.new()
	p.kind = Kind.POLYGON
	p.points = pts
	p.color = c
	return p


func _draw() -> void:
	match kind:
		Kind.RECT:
			draw_rect(rect, color)
			if outline.a > 0.0:
				draw_rect(rect, outline, false, outline_width)
		Kind.CIRCLE:
			draw_circle(center, radius, color)
			if outline.a > 0.0:
				draw_arc(center, radius, 0.0, TAU, 32, outline, outline_width)
		Kind.ELLIPSE:
			var pts := PackedVector2Array()
			for i in 36:
				var a := TAU * i / 36.0
				pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
			draw_colored_polygon(pts, color)
			if outline.a > 0.0:
				pts.append(pts[0])
				draw_polyline(pts, outline, outline_width)
		Kind.POLYGON:
			draw_colored_polygon(points, color)
			if outline.a > 0.0:
				var closed := points.duplicate()
				closed.append(points[0])
				draw_polyline(closed, outline, outline_width)

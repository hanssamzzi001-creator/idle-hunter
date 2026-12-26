class_name Turret
extends Node2D
## A small auto turret beside the survivor. Turns smoothly toward its
## target and fires on its own timer with recoil and a muzzle flash.

const BARREL := 30.0

var level := 0
var aim_angle := -PI / 2.0
## Last point it turned toward (world pixels), so the 3D barrel can point at it exactly.
var aim_at := Vector2.INF
var recoil := 0.0
var flash := 0.0
var timer := 0.0
## Set up beside the survivor while a fight is on.
var deployed := false
## Flying with the survivor: velocity (px/s), and seconds it still keeps its
## nose on the last target (else it faces where it flies).
var vel := Vector2.ZERO
var aim_hold := 0.0


func muzzle() -> Vector2:
	return position + Vector2(0, -14) + Vector2.from_angle(aim_angle) * (BARREL + 4.0)


func turn_towards(p: Vector2, delta: float) -> void:
	aim_at = p
	aim_hold = 0.8
	var want := (p - (position + Vector2(0, -14))).angle()
	aim_angle = lerp_angle(aim_angle, want, minf(delta * 10.0, 1.0))


func kick() -> void:
	recoil = 1.0
	flash = 1.0


func _process(delta: float) -> void:
	recoil = move_toward(recoil, 0.0, delta * 6.0)
	aim_hold = maxf(aim_hold - delta, 0.0)
	flash = move_toward(flash, 0.0, delta * 14.0)
	queue_redraw()


func _draw() -> void:
	if Battle.use_3d:
		return
	if level <= 0:
		return
	draw_circle(Vector2(0, 2), 20.0, Color(0, 0, 0, 0.2))
	draw_rect(Rect2(Vector2(-18, -6), Vector2(36, 16)), Color("4b5563"))
	var pivot := Vector2(0, -14)
	var d := Vector2.from_angle(aim_angle)
	var base := pivot - d * recoil * 6.0
	draw_line(base, base + d * BARREL, Color("2f3640"), 8.0)
	draw_line(base + d * 4.0, base + d * (BARREL - 2.0), Color("59636f"), 3.0)
	draw_circle(pivot, 12.0, Color("6b7684"))
	draw_circle(pivot, 5.0, Color("e0524a"))
	if flash > 0.01:
		var f := base + d * (BARREL + 6.0)
		draw_circle(f, 9.0 * flash, Color(1.0, 0.85, 0.3, flash))
		draw_circle(f, 4.0 * flash, Color(1, 1, 0.85, flash))

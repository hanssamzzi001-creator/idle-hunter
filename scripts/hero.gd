class_name Hero
extends Node2D
## The survivor, seen from above. Aims the gun at any angle while the
## body turns to one of four directions. Runs between covers with a
## walk cycle, crouches when in cover, and kicks back on every shot.
## All pose values are animated by code so real art can replace the
## procedural drawing later without changing battle logic.

signal shot_fired(muzzle: Vector2)

enum Facing { DOWN, UP, LEFT, RIGHT }

const SKIN := Color("f2c9a0")
const JACKET := Color("4f7d3a")
const PANTS := Color("3b4a6b")
const CAP := Color("e0524a")
const PACK := Color("8a6a3a")
const GUN := Color("3a3f4a")
const GUN_LENGTH := 40.0

var facing: Facing = Facing.UP
var running := false
var in_cover := false
var aim_angle := -PI / 2.0
var firing := false

## Animated pose values.
var walk_phase := 0.0
var breath := 0.0
var recoil := 0.0
var flash := 0.0
var hop := 0.0
var crouch := 0.0
## Health shown as a small bar under the survivor (0..1).
var hp_ratio := 1.0
## Rounds left in the magazine (0..1) and reload progress (0 = not reloading).
var ammo_ratio := 1.0
var reload_ratio := 0.0

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	breath = sin(_time * TAU / 1.8)
	if running:
		walk_phase += delta * 15.0
	else:
		walk_phase = move_toward(walk_phase, roundf(walk_phase / PI) * PI, delta * 10.0)
	crouch = move_toward(crouch, 1.0 if in_cover and not running else 0.0, delta * 5.0)
	queue_redraw()


func face_towards(v: Vector2) -> void:
	if v.length_squared() < 0.01:
		return
	if absf(v.x) > absf(v.y):
		facing = Facing.RIGHT if v.x > 0.0 else Facing.LEFT
	else:
		facing = Facing.DOWN if v.y > 0.0 else Facing.UP


func aim_at(world_point: Vector2) -> void:
	# World pixels (the field layer itself scrolls, so not global_position).
	var v := world_point - position
	aim_angle = v.angle()
	face_towards(v)


func _shoulder() -> Vector2:
	return Vector2(0, -30 + crouch * 6.0 - hop)


## Muzzle position in the parent's coordinates (for spawning bullets).
func muzzle_position() -> Vector2:
	var d := Vector2.from_angle(aim_angle)
	return position + (_shoulder() + d * (GUN_LENGTH + 8.0)) * scale


## Fire one shot: muzzle flash, gun kicks back, body jolts.
func shoot() -> void:
	if firing:
		return
	firing = true
	recoil = 1.0
	flash = 1.0
	shot_fired.emit(muzzle_position())
	var t := create_tween()
	t.tween_property(self, "flash", 0.0, 0.07)
	t.parallel().tween_property(self, "recoil", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: firing = false)


func hurt() -> void:
	var t := create_tween()
	t.tween_property(self, "modulate", Color(1.0, 0.45, 0.45), 0.05)
	t.tween_property(self, "modulate", Color.WHITE, 0.2)


func level_up_hop() -> void:
	var t := create_tween()
	t.tween_property(self, "hop", 30.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate", Color(1.6, 1.5, 0.8), 0.18)
	t.tween_property(self, "hop", 0.0, 0.26).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate", Color.WHITE, 0.3)


# --- Drawing ---------------------------------------------------------------

func _ellipse(c: Vector2, r: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, color)


func _draw() -> void:
	if Battle.use_3d:
		_draw_hp_bar()
		return
	_ellipse(Vector2.ZERO, Vector2(20, 7) * (1.0 - hop / 100.0), Color(0, 0, 0, 0.25))
	var o := Vector2(0, -hop)
	var step := sin(walk_phase)
	var bob := absf(step) * 3.0 if running else breath * 1.0
	var side := facing == Facing.LEFT or facing == Facing.RIGHT
	var squat := crouch * 6.0

	# Feet.
	var foot_off := Vector2(step * 7.0, 0) if side else Vector2(0, step * 5.0)
	var gap := Vector2(0, 4) if side else Vector2(8, 0)
	_ellipse(o + Vector2(0, -4) - gap + foot_off, Vector2(6, 5), PANTS)
	_ellipse(o + Vector2(0, -4) + gap - foot_off, Vector2(6, 5), PANTS)

	var aim := Vector2.from_angle(aim_angle)
	var shoulder := o + _shoulder() + Vector2(0, -bob)
	var gun_behind := aim.y < -0.3 and facing != Facing.UP
	if gun_behind:
		_draw_gun(shoulder, aim)

	# Body and backpack.
	var body_c := o + Vector2(0, -22 - bob + squat)
	var body_r := Vector2(15 - breath * 0.5, 15 + breath * 0.6 - crouch * 2.0)
	if facing == Facing.UP:
		_ellipse(body_c, body_r, JACKET)
		_ellipse(body_c + Vector2(0, -2), Vector2(11, 12), PACK)
		draw_line(body_c + Vector2(-8, -10), body_c + Vector2(8, -10), PACK.darkened(0.3), 2.0)
	else:
		_ellipse(body_c + Vector2(0, -2), Vector2(12, 11), PACK.darkened(0.15))
		_ellipse(body_c, body_r, JACKET)
		draw_line(body_c + Vector2(0, -12), body_c + Vector2(0, 12), JACKET.darkened(0.25), 2.0)

	# Head and cap.
	var head := o + Vector2(0, -46 - bob * 1.2 + squat * 1.2)
	draw_circle(head, 15.0, SKIN)
	match facing:
		Facing.UP:
			_ellipse(head + Vector2(0, -1), Vector2(15.5, 14), CAP)
			_ellipse(head + Vector2(0, 8), Vector2(10, 4), Color("4a2f1d"))
		Facing.DOWN:
			_ellipse(head + Vector2(0, -6), Vector2(15.5, 10), CAP)
			_ellipse(head + Vector2(0, -1), Vector2(13, 3.5), CAP.darkened(0.2))
			draw_circle(head + Vector2(-5, 4), 2.4, Color("1d1d1d"))
			draw_circle(head + Vector2(5, 4), 2.4, Color("1d1d1d"))
		Facing.LEFT, Facing.RIGHT:
			var sgn := 1.0 if facing == Facing.RIGHT else -1.0
			_ellipse(head + Vector2(-2 * sgn, -6), Vector2(15, 10), CAP)
			_ellipse(head + Vector2(11 * sgn, -3), Vector2(7, 3), CAP.darkened(0.2))
			draw_circle(head + Vector2(8 * sgn, 3), 2.4, Color("1d1d1d"))

	if not gun_behind:
		_draw_gun(shoulder, aim)

	_draw_hp_bar()


func _draw_hp_bar() -> void:
	var bar := Rect2(Vector2(-22, 20 if Battle.use_3d else 8), Vector2(44, 6))
	draw_rect(bar, Color(0, 0, 0, 0.5))
	var hp_color := Color("e0202a") if Battle.use_3d else (Color("3fb950") if hp_ratio > 0.35 else Color("e5534b"))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(hp_ratio, 0.0, 1.0), bar.size.y)), hp_color)
	# Magazine: a thin white strip under the health bar; while reloading
	# it refills in grey.
	var mag := Rect2(bar.position + Vector2(0, bar.size.y + 2), Vector2(bar.size.x, 3))
	draw_rect(mag, Color(0, 0, 0, 0.5))
	if reload_ratio > 0.0:
		draw_rect(Rect2(mag.position, Vector2(mag.size.x * reload_ratio, mag.size.y)), Color(0.6, 0.6, 0.62))
	else:
		draw_rect(Rect2(mag.position, Vector2(mag.size.x * clampf(ammo_ratio, 0.0, 1.0), mag.size.y)), Color(0.95, 0.95, 0.95))


func _draw_gun(shoulder: Vector2, aim: Vector2) -> void:
	var n := aim.orthogonal()
	var grip := shoulder + aim * (10.0 - recoil * 7.0)
	var tip := grip + aim * GUN_LENGTH
	draw_line(shoulder + n * 6.0, grip + n * 3.0, SKIN, 5.0)
	draw_line(grip - aim * 6.0, tip, GUN, 7.0)
	draw_line(grip + aim * 4.0 - n * 2.0, grip + aim * 4.0 + n * 7.0, GUN.darkened(0.2), 5.0)
	draw_circle(grip, 4.5, SKIN)
	if flash > 0.01:
		var f := tip + aim * 8.0
		var pts := PackedVector2Array()
		for i in 10:
			var a := aim.angle() + TAU * i / 10.0
			var r := (14.0 if i % 2 == 0 else 6.0) * flash
			pts.append(f + Vector2.from_angle(a) * r)
		draw_colored_polygon(pts, Color(1.0, 0.85, 0.3, flash))
		draw_circle(f, 5.0 * flash, Color(1, 1, 0.85, flash))

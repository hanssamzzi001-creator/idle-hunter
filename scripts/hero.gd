class_name Hero
extends Node2D
## The single hero, seen from above, facing one of four directions.
## Drawn procedurally as placeholder art; every pose value below
## (facing, walk phase, breath, sword swing, hop) is animated by code,
## the same values a skeletal rig would drive once real art arrives.

signal hit_frame

enum Facing { DOWN, UP, LEFT, RIGHT }

const SKIN := Color("f2c9a0")
const CLOTH := Color("3e6fd8")
const CLOTH_DARK := Color("2b4a99")
const HAIR := Color("4a2f1d")
const STEEL := Color("e4eaf3")
const HILT := Color("c9a227")
const SWING_FROM := -1.4
const SWING_TO := 1.4

var facing: Facing = Facing.DOWN
var walking := false
var attacking := false

## Animated pose values.
var walk_phase := 0.0
var breath := 0.0
var swing := 0.0
var slash_alpha := 0.0
var hop := 0.0
var lunge := Vector2.ZERO

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	breath = sin(_time * TAU / 1.8)
	if walking:
		walk_phase += delta * 13.0
	else:
		walk_phase = move_toward(walk_phase, roundf(walk_phase / PI) * PI, delta * 10.0)
	queue_redraw()


func face_towards(v: Vector2) -> void:
	if v.length_squared() < 0.01:
		return
	if absf(v.x) > absf(v.y):
		facing = Facing.RIGHT if v.x > 0.0 else Facing.LEFT
	else:
		facing = Facing.DOWN if v.y > 0.0 else Facing.UP


func facing_vector() -> Vector2:
	match facing:
		Facing.UP:
			return Vector2.UP
		Facing.LEFT:
			return Vector2.LEFT
		Facing.RIGHT:
			return Vector2.RIGHT
	return Vector2.DOWN


## Wind up, slash across the facing direction with a step forward,
## emit hit_frame mid-swing, then recover. About 0.45 s in total.
func attack() -> void:
	if attacking:
		return
	attacking = true
	var dir := facing_vector()
	swing = SWING_FROM
	var t := create_tween()
	t.tween_property(self, "swing", SWING_FROM - 0.35, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "lunge", -dir * 6.0, 0.12)
	t.tween_property(self, "swing", SWING_TO, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "lunge", dir * 16.0, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "slash_alpha", 0.85, 0.05)
	t.tween_callback(func() -> void: hit_frame.emit())
	t.tween_property(self, "slash_alpha", 0.0, 0.16)
	t.parallel().tween_property(self, "lunge", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(self, "swing", 0.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void: attacking = false)


func hurt() -> void:
	var t := create_tween()
	t.tween_property(self, "modulate", Color(1.0, 0.45, 0.45), 0.05)
	t.tween_property(self, "modulate", Color.WHITE, 0.2)


func level_up_hop() -> void:
	var t := create_tween()
	t.tween_property(self, "hop", 34.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate", Color(1.6, 1.5, 0.8), 0.18)
	t.tween_property(self, "hop", 0.0, 0.26).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate", Color.WHITE, 0.3)


# --- Drawing ---------------------------------------------------------------

func _ellipse(c: Vector2, r: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, color)


func _draw() -> void:
	var shadow_scale := 1.0 - hop / 120.0
	_ellipse(Vector2(0, 0), Vector2(24, 8) * shadow_scale, Color(0, 0, 0, 0.25))

	var o := lunge + Vector2(0, -hop)
	var step := sin(walk_phase)
	var bob := absf(step) * 3.0 if walking else breath * 1.2
	var dir := facing_vector()
	var side := facing == Facing.LEFT or facing == Facing.RIGHT

	# Feet: alternate along the walking axis.
	var foot_off := Vector2(step * 7.0, 0) if side else Vector2(0, step * 5.0)
	var foot_gap := Vector2(0, 4) if side else Vector2(8, 0)
	_ellipse(o + Vector2(0, -4) - foot_gap + foot_off, Vector2(7, 5), CLOTH_DARK)
	_ellipse(o + Vector2(0, -4) + foot_gap - foot_off, Vector2(7, 5), CLOTH_DARK)

	var hand := o + Vector2(0, -26 - bob) + (dir * 12.0 if facing != Facing.UP else dir * 6.0) \
		+ (Vector2(10, 0) if facing == Facing.DOWN else Vector2.ZERO)
	var sword_angle := dir.angle() + swing
	if facing == Facing.UP:
		_draw_sword(hand, sword_angle)

	# Body with breathing squash.
	var body_c := o + Vector2(0, -24 - bob)
	_ellipse(body_c, Vector2(17 - breath * 0.6, 18 + breath * 0.8), CLOTH)
	draw_rect(Rect2(body_c + Vector2(-16, 6), Vector2(32, 5)), Color("8a5a2b"))

	# Head.
	var head_c := o + Vector2(0, -52 - bob * 1.3)
	draw_circle(head_c, 19.0, SKIN)
	match facing:
		Facing.DOWN:
			_ellipse(head_c + Vector2(0, -9), Vector2(19, 11), HAIR)
			draw_circle(head_c + Vector2(-7, 2), 3.0, Color("1d1d1d"))
			draw_circle(head_c + Vector2(7, 2), 3.0, Color("1d1d1d"))
		Facing.UP:
			_ellipse(head_c + Vector2(0, -2), Vector2(19.5, 18), HAIR)
		Facing.LEFT, Facing.RIGHT:
			var s := 1.0 if facing == Facing.RIGHT else -1.0
			_ellipse(head_c + Vector2(-6 * s, -6), Vector2(16, 14), HAIR)
			draw_circle(head_c + Vector2(9 * s, 1), 3.0, Color("1d1d1d"))

	if facing != Facing.UP:
		_draw_sword(hand, sword_angle)

	if slash_alpha > 0.01:
		var base := dir.angle()
		draw_arc(hand, 62.0, base + SWING_FROM, base + swing, 20, Color(1, 1, 1, slash_alpha * 0.8), 7.0)
		draw_arc(hand, 54.0, base + SWING_FROM * 0.7, base + swing, 20, Color(0.7, 0.85, 1.0, slash_alpha * 0.5), 4.0)


func _draw_sword(hand: Vector2, angle: float) -> void:
	var d := Vector2.from_angle(angle)
	var n := d.orthogonal()
	draw_line(hand - d * 6.0, hand + d * 6.0, Color("8a5a2b"), 5.0)
	draw_line(hand + d * 6.0 - n * 9.0, hand + d * 6.0 + n * 9.0, HILT, 5.0)
	draw_colored_polygon(PackedVector2Array([
		hand + d * 8.0 - n * 4.0, hand + d * 52.0 - n * 4.0, hand + d * 62.0, hand + d * 52.0 + n * 4.0, hand + d * 8.0 + n * 4.0,
	]), STEEL)
	draw_circle(hand, 6.0, SKIN)

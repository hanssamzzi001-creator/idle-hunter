class_name Monster
extends Node2D
## Placeholder slime seen from above. Moves in little hops with
## squash and stretch, looks where it is heading, flashes and gets
## knocked back when hit, and flattens out when it dies.
## A boss is bigger, wears a crown and hops after the hero.

signal died

const FIELD := Rect2(48, 190, 624, 490)

var max_hp := 1.0
var hp := 1.0
var is_boss := false
var alive := true
var body_color := Color("6fcf97")
var chase: Node2D = null

## Animated pose values.
var squash := Vector2.ONE
var hop_height := 0.0
var look := Vector2.DOWN
var flash := 0.0

var _size := 1.0
var _busy := false
var _rest := 0.0
var _jelly := 0.0
var _move_tween: Tween


func setup(hp_value: float, boss: bool, hue: float) -> void:
	max_hp = hp_value
	hp = hp_value
	is_boss = boss
	body_color = Color.from_hsv(hue, 0.7 if boss else 0.55, 0.7 if boss else 0.85)
	_size = 1.8 if boss else 1.0


func _ready() -> void:
	scale = Vector2.ONE * 1.25
	_rest = randf_range(0.2, 1.0)
	_jelly = randf() * TAU
	squash = Vector2(0.2, 0.2)
	modulate.a = 0.0
	var t := create_tween()
	t.tween_property(self, "squash", Vector2.ONE, Balance.SPAWN_ANIM_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate:a", 1.0, 0.2)


func _process(delta: float) -> void:
	_jelly += delta * 5.0
	queue_redraw()
	if not alive or _busy:
		return
	_rest -= delta
	if _rest > 0.0:
		return
	var target: Vector2
	if chase != null:
		var to_hero := chase.position - position
		var dist := to_hero.length()
		target = position + to_hero.normalized() * minf(70.0, maxf(dist - 70.0, 0.0))
		_rest = randf_range(0.15, 0.4)
	else:
		target = position + Vector2.from_angle(randf() * TAU) * randf_range(40.0, 90.0)
		_rest = randf_range(0.8, 2.0)
	_hop_to(target.clamp(_field().position, _field().end))


## Bosses stay lower so their crown never covers the boss bars.
func _field() -> Rect2:
	return FIELD.grow_individual(0, -110, 0, 0) if is_boss else FIELD


func _hop_to(target: Vector2) -> void:
	if target.distance_to(position) < 4.0:
		return
	_busy = true
	look = (target - position).normalized()
	var t := create_tween()
	_move_tween = t
	t.tween_property(self, "squash", Vector2(1.2, 0.8), 0.1).set_trans(Tween.TRANS_QUAD)
	t.tween_property(self, "squash", Vector2(0.85, 1.2), 0.08)
	t.parallel().tween_property(self, "position", target, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_method(func(v: float) -> void: hop_height = sin(v * PI) * 16.0 * _size, 0.0, 1.0, 0.32)
	t.tween_property(self, "squash", Vector2(1.25, 0.78), 0.06)
	t.tween_property(self, "squash", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: _busy = false)


## Returns true when this hit kills the monster.
func take_hit(damage: float, from: Vector2) -> bool:
	if not alive:
		return false
	hp = maxf(hp - damage, 0.0)
	if _move_tween and _move_tween.is_valid():
		_move_tween.kill()
	hop_height = 0.0
	_busy = false
	_rest = maxf(_rest, 0.3)
	flash = 1.0
	look = (from - position).normalized()
	var push := (position - from).normalized() * (8.0 if is_boss else 22.0)
	var back := (position + push).clamp(_field().position, _field().end)
	var t := create_tween()
	t.tween_property(self, "flash", 0.0, 0.14)
	t.parallel().tween_property(self, "position", back, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "squash", Vector2(1.25, 0.8), 0.06)
	t.tween_property(self, "squash", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK)
	if hp <= 0.0:
		_die()
		return true
	return false


func lunge_at(target: Vector2) -> void:
	if not alive:
		return
	_busy = true
	var start := position
	var dir := (target - position).normalized()
	look = dir
	var t := create_tween()
	_move_tween = t
	t.tween_property(self, "position", start + dir * 40.0, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(self, "position", start, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: _busy = false)


func _die() -> void:
	alive = false
	_busy = true
	var t := create_tween()
	t.tween_property(self, "squash", Vector2(1.6, 0.15), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate:a", 0.0, 0.3)
	t.tween_callback(func() -> void:
		died.emit()
		queue_free())


## Leaves without dying (boss fight lost, or field cleared for a boss).
func retreat() -> void:
	alive = false
	_busy = true
	var t := create_tween()
	t.tween_property(self, "squash", Vector2(0.3, 1.6), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(self, "modulate:a", 0.0, 0.3)
	t.tween_callback(queue_free)


func _draw() -> void:
	var s := _size
	var shadow := 1.0 - hop_height / (60.0 * s)
	_ellipse(Vector2.ZERO, Vector2(30, 10) * s * shadow, Color(0, 0, 0, 0.25))

	var jelly := Vector2(1.0 + sin(_jelly) * 0.03, 1.0 - sin(_jelly) * 0.03)
	var r := Vector2(30, 24) * s * squash * jelly
	var c := Vector2(0, -r.y - hop_height)
	var col := body_color.lerp(Color.WHITE, flash * 0.8)
	_ellipse(c, r, col)
	_ellipse(c + Vector2(0, r.y * 0.35), Vector2(r.x * 0.9, r.y * 0.55), col.darkened(0.12))
	_ellipse(c + Vector2(-r.x * 0.4, -r.y * 0.45), Vector2(r.x * 0.22, r.y * 0.14), Color(1, 1, 1, 0.5))

	# Eyes look where the slime is heading; hidden when it faces away.
	if look.y > -0.75:
		var n := Vector2(-look.y, look.x)
		if absf(look.x) > 0.75:
			n = Vector2(0, 1)
		var base := c + Vector2(look.x * r.x * 0.45, look.y * r.y * 0.25 - r.y * 0.1)
		for k in [-1.0, 1.0]:
			var e: Vector2 = base + n.normalized() * k * r.x * 0.28 * (0.5 if absf(look.x) > 0.75 else 1.0)
			draw_circle(e, 6.5 * s, Color.WHITE)
			draw_circle(e + look * 2.5 * s, 3.4 * s, Color("1d1d1d"))

	if is_boss:
		var top := c + Vector2(0, -r.y + 4)
		draw_colored_polygon(PackedVector2Array([
			top + Vector2(-20, 0), top + Vector2(-20, -22), top + Vector2(-10, -10), top + Vector2(0, -26),
			top + Vector2(10, -10), top + Vector2(20, -22), top + Vector2(20, 0),
		]), Color("f2c94c"))


func _ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(pts, color)

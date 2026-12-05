class_name Monster
extends Node2D
## Placeholder slime monster with squash-and-stretch motion:
## bouncy spawn, jelly idle, white hit flash with knockback,
## flatten-and-fade death. Bosses are bigger and wear a crown.

signal died

var max_hp := 1.0
var hp := 1.0
var is_boss := false
var alive := true
var home := Vector2.ZERO
var body_color := Color("6fcf97")

var _root: Node2D
var _idle_tween: Tween
var _base_scale := Vector2.ONE


func setup(hp_value: float, boss: bool, hue: float) -> void:
	max_hp = hp_value
	hp = hp_value
	is_boss = boss
	body_color = Color.from_hsv(hue, 0.55 if not boss else 0.7, 0.85 if not boss else 0.7)
	_base_scale = Vector2.ONE * (1.7 if boss else 1.0)


func _ready() -> void:
	var shadow := BodyPart.make_ellipse(Vector2(0, 2), Vector2(56, 11) * _base_scale.x, Color(0, 0, 0, 0.25))
	shadow.outline = Color(0, 0, 0, 0)
	add_child(shadow)

	_root = Node2D.new()
	add_child(_root)
	_root.add_child(BodyPart.make_ellipse(Vector2(0, -44), Vector2(58, 44), body_color))
	var shine := BodyPart.make_ellipse(Vector2(-22, -66), Vector2(12, 7), Color(1, 1, 1, 0.45))
	shine.outline = Color(0, 0, 0, 0)
	_root.add_child(shine)
	for x in [-20.0, 16.0]:
		_root.add_child(BodyPart.make_circle(Vector2(x, -50), 11, Color.WHITE))
		var pupil := BodyPart.make_circle(Vector2(x - 4, -49), 5.5, Color("1d1d1d"))
		pupil.outline = Color(0, 0, 0, 0)
		_root.add_child(pupil)
	if is_boss:
		_root.add_child(BodyPart.make_polygon(PackedVector2Array([
			Vector2(-26, -84), Vector2(-26, -112), Vector2(-13, -96), Vector2(0, -116), Vector2(13, -96), Vector2(26, -112), Vector2(26, -84),
		]), Color("f2c94c")))

	_root.scale = _base_scale * 0.2
	modulate.a = 0.0
	var t := create_tween()
	t.tween_property(_root, "scale", _base_scale, Balance.SPAWN_ANIM_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate:a", 1.0, 0.2)
	t.tween_callback(_start_idle)


func _start_idle() -> void:
	if not alive:
		return
	_idle_tween = create_tween().set_loops()
	_idle_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_idle_tween.tween_property(_root, "scale", _base_scale * Vector2(1.07, 0.93), 0.5)
	_idle_tween.tween_property(_root, "scale", _base_scale * Vector2(0.96, 1.05), 0.5)


## Returns true when this hit kills the monster.
func take_hit(damage: float) -> bool:
	if not alive:
		return false
	hp = maxf(hp - damage, 0.0)
	_root.modulate = Color(2.4, 2.4, 2.4)
	var t := create_tween()
	t.tween_property(_root, "modulate", Color.WHITE, 0.14)
	t.parallel().tween_property(self, "position:x", home.x + 18.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "position:x", home.x, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if hp <= 0.0:
		_die()
		return true
	return false


func lunge() -> void:
	if not alive:
		return
	var t := create_tween()
	t.tween_property(self, "position:x", home.x - 70.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(self, "position:x", home.x, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _die() -> void:
	alive = false
	if _idle_tween:
		_idle_tween.kill()
	var t := create_tween()
	t.tween_property(_root, "scale", _base_scale * Vector2(1.5, 0.12), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate:a", 0.0, 0.28)
	t.tween_callback(func() -> void:
		died.emit()
		queue_free())


## Leaves without dying (boss fight lost): fade out, no rewards.
func retreat() -> void:
	alive = false
	if _idle_tween:
		_idle_tween.kill()
	var t := create_tween()
	t.tween_property(self, "position:x", home.x + 120.0, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(self, "modulate:a", 0.0, 0.4)
	t.tween_callback(queue_free)

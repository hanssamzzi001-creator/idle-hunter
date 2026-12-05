class_name Hero
extends Node2D
## The single hero. Placeholder body parts arranged like a 2D skeleton
## (legs, torso, head, sword arm) and animated with tweens:
## breathing idle, wind-up and swing attack, hurt flinch, level-up hop.

signal hit_frame

const IDLE_ARM_ANGLE := -0.55
const SKIN := Color("f2c9a0")
const CLOTH := Color("3e6fd8")
const CLOTH_DARK := Color("2b4a99")
const HAIR := Color("4a2f1d")
const STEEL := Color("dfe6f0")
const LEATHER := Color("8a5a2b")

var home := Vector2.ZERO
var attacking := false

var _torso: Node2D
var _head: Node2D
var _arm: Node2D
var _idle_tween: Tween


func _ready() -> void:
	_build()
	_start_idle()


func _build() -> void:
	var shadow := BodyPart.make_ellipse(Vector2(0, 2), Vector2(44, 10), Color(0, 0, 0, 0.25))
	shadow.outline = Color(0, 0, 0, 0)
	add_child(shadow)
	add_child(BodyPart.make_rect(Rect2(-20, -42, 15, 42), CLOTH_DARK))
	add_child(BodyPart.make_rect(Rect2(5, -42, 15, 42), CLOTH_DARK))

	_torso = Node2D.new()
	_torso.position = Vector2(0, -40)
	add_child(_torso)
	var back_arm := BodyPart.make_rect(Rect2(-30, -60, 12, 40), SKIN)
	_torso.add_child(back_arm)
	_torso.add_child(BodyPart.make_rect(Rect2(-24, -66, 48, 68), CLOTH))
	_torso.add_child(BodyPart.make_rect(Rect2(-24, -12, 48, 8), LEATHER))

	_head = Node2D.new()
	_head.position = Vector2(0, -66)
	_torso.add_child(_head)
	_head.add_child(BodyPart.make_circle(Vector2(0, -26), 27, SKIN))
	var hair := BodyPart.make_polygon(PackedVector2Array([
		Vector2(-28, -28), Vector2(-22, -50), Vector2(0, -58), Vector2(24, -50), Vector2(30, -32), Vector2(10, -42), Vector2(-10, -40),
	]), HAIR)
	_head.add_child(hair)
	var eye := BodyPart.make_circle(Vector2(12, -26), 4, Color("1d1d1d"))
	eye.outline = Color(0, 0, 0, 0)
	_head.add_child(eye)

	_arm = Node2D.new()
	_arm.position = Vector2(14, -52)
	_arm.rotation = IDLE_ARM_ANGLE
	_torso.add_child(_arm)
	_arm.add_child(BodyPart.make_rect(Rect2(0, -7, 30, 14), SKIN))
	_arm.add_child(BodyPart.make_rect(Rect2(26, -5, 12, 10), LEATHER))
	_arm.add_child(BodyPart.make_rect(Rect2(36, -14, 6, 28), Color("c9a227")))
	_arm.add_child(BodyPart.make_polygon(PackedVector2Array([
		Vector2(42, -6), Vector2(108, -6), Vector2(122, 0), Vector2(108, 6), Vector2(42, 6),
	]), STEEL))


func _start_idle() -> void:
	if _idle_tween:
		_idle_tween.kill()
	_idle_tween = create_tween().set_loops()
	_idle_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_idle_tween.tween_property(_torso, "scale", Vector2(1.015, 0.965), 0.9)
	_idle_tween.parallel().tween_property(_head, "position:y", -64.0, 0.9)
	_idle_tween.tween_property(_torso, "scale", Vector2.ONE, 0.9)
	_idle_tween.parallel().tween_property(_head, "position:y", -66.0, 0.9)


## Wind up, swing with a slight overshoot, emit hit_frame at the swing apex,
## then ease back. Total about 0.45 s, shorter than the attack interval.
func attack() -> void:
	if attacking:
		return
	attacking = true
	var t := create_tween()
	t.tween_property(_arm, "rotation", -2.3, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "position:x", home.x - 10.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_torso, "rotation", -0.08, 0.14)
	t.tween_property(_arm, "rotation", 0.95, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "position:x", home.x + 40.0, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_torso, "rotation", 0.12, 0.09)
	t.tween_callback(func() -> void: hit_frame.emit())
	t.tween_property(_arm, "rotation", IDLE_ARM_ANGLE, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(self, "position:x", home.x, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(_torso, "rotation", 0.0, 0.24)
	t.tween_callback(func() -> void: attacking = false)


func hurt() -> void:
	var t := create_tween()
	t.tween_property(self, "modulate", Color(1.0, 0.45, 0.45), 0.05)
	t.parallel().tween_property(_torso, "rotation", -0.15, 0.05)
	t.tween_property(self, "modulate", Color.WHITE, 0.2)
	t.parallel().tween_property(_torso, "rotation", 0.0, 0.2).set_trans(Tween.TRANS_SINE)


func level_up_hop() -> void:
	var t := create_tween()
	t.tween_property(self, "position:y", home.y - 36.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate", Color(1.6, 1.5, 0.8), 0.18)
	t.tween_property(self, "position:y", home.y, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "modulate", Color.WHITE, 0.3)

class_name Mine
extends Node2D
## A land mine dropped on the road. Blinks while armed; a zombie that
## steps on it sets it off for area damage.

const TRIGGER_RADIUS := 28.0

var armed := false
var _t := 0.0


func _ready() -> void:
	scale = Vector2.ONE * 0.2
	var t := create_tween()
	t.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: armed = true)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if Battle.use_3d:
		return
	draw_circle(Vector2(0, 2), 13.0, Color(0, 0, 0, 0.2))
	draw_circle(Vector2.ZERO, 12.0, Color("556b3a"))
	draw_circle(Vector2.ZERO, 7.0, Color("6f8a4b"))
	var on := armed and fmod(_t, 0.8) < 0.4
	draw_circle(Vector2(0, -1), 3.0, Color("ff4b4b") if on else Color("7a2a2a"))

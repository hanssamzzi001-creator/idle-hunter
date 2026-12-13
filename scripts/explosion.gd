class_name Explosion
extends Node2D
## Quick cartoon blast: a flash, an expanding ring and a few puffs.

var radius := 80.0
var t := 0.0


static func spawn(parent: Node, at: Vector2, r: float) -> void:
	var e := Explosion.new()
	Sfx.play("boom")
	e.position = at
	e.radius = r
	parent.add_child(e)
	var tw := e.create_tween()
	tw.tween_property(e, "t", 1.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(e.queue_free)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var a := 1.0 - t
	draw_circle(Vector2.ZERO, radius * (0.3 + 0.5 * t), Color(1.0, 0.75, 0.25, a * 0.55))
	draw_circle(Vector2.ZERO, radius * 0.35 * (1.0 - t), Color(1.0, 0.97, 0.8, a))
	draw_arc(Vector2.ZERO, radius * t, 0.0, TAU, 40, Color(1, 1, 1, a), 4.0)
	for i in 6:
		var d := Vector2.from_angle(TAU * i / 6.0 + 0.4) * radius * 0.6 * t
		draw_circle(d, 14.0 * (1.0 - t * 0.5), Color(0.35, 0.33, 0.3, a * 0.7))

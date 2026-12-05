class_name Bullet
extends Node2D
## A fast tracer round. Flies from the muzzle to a point, then calls
## on_hit. Damage is applied on arrival, not when the gun fires.

const SPEED := 1500.0

var target := Vector2.ZERO
var on_hit: Callable
var _dir := Vector2.UP
var _trail := 0.0


static func fire(parent: Node, from: Vector2, to: Vector2, hit: Callable) -> void:
	var b := Bullet.new()
	b.position = from
	b.target = to
	b.on_hit = hit
	b._dir = (to - from).normalized()
	parent.add_child(b)


func _process(delta: float) -> void:
	var step := SPEED * delta
	_trail = minf(_trail + step, 46.0)
	if position.distance_to(target) <= step:
		position = target
		if on_hit.is_valid():
			on_hit.call()
		queue_free()
		return
	position += _dir * step
	queue_redraw()


func _draw() -> void:
	draw_line(-_dir * _trail, Vector2.ZERO, Color(0.88, 0.12, 0.16, 0.4), 4.0)
	draw_line(-_dir * minf(_trail, 18.0), Vector2.ZERO, Color(1.0, 0.45, 0.45), 2.5)
	draw_circle(Vector2.ZERO, 2.5, Color(1.0, 0.85, 0.85))

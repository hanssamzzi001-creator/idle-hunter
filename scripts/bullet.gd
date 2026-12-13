class_name Bullet
extends Node2D
## A fast tracer round. Flies from the muzzle to a point, then calls
## on_hit. Damage is applied on arrival, not when the gun fires.

const SPEED := 2600.0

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
	_trail = minf(_trail + step, 34.0)
	if position.distance_to(target) <= step:
		position = target
		if on_hit.is_valid():
			on_hit.call()
		queue_free()
		return
	position += _dir * step
	queue_redraw()


func _draw() -> void:
	# A short hot streak, not a line: the round is only seen for a blink.
	draw_line(-_dir * _trail, Vector2.ZERO, Color(1.0, 0.86, 0.55, 0.35), 2.5)
	draw_line(-_dir * minf(_trail, 12.0), Vector2.ZERO, Color(1.0, 0.97, 0.85, 0.95), 1.6)

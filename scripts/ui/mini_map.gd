class_name MiniMap
extends Control
## Small floor plan at the top right: rooms (lit grey once cleared, dark
## while zombies are still in them), the street outside the front door,
## the camp and the survivor. Zombies are not shown: finding them is the
## game.

var battle: Battle
var _wait := 0.0
var _bounds := Rect2()
var _scale := 1.0
var _key := ""

const PAD := 8.0


func _init(b: Battle) -> void:
	battle = b
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.2
	queue_redraw()


func _fit() -> void:
	var key := "%s|%d|%s" % [FloorMap.SIZE, FloorMap.ROOMS.size(), FloorMap.YARD]
	if key == _key:
		return
	_key = key
	var r := Rect2()
	for i in FloorMap.ROOMS.size():
		r = FloorMap.ROOMS[i] if i == 0 else r.merge(FloorMap.ROOMS[i])
	if FloorMap.YARD.has_area():
		r = r.merge(FloorMap.YARD)
	_bounds = r
	var inner := size - Vector2(PAD, PAD) * 2.0
	_scale = minf(inner.x / maxf(r.size.x, 1.0), inner.y / maxf(r.size.y, 1.0))


func _to_map(p: Vector2) -> Vector2:
	var used := _bounds.size * _scale
	var off := (size - used) / 2.0
	return off + (p - _bounds.position) * _scale


func _rect(r: Rect2) -> Rect2:
	return Rect2(_to_map(r.position), r.size * _scale)


func _draw() -> void:
	if FloorMap.ROOMS.is_empty() or battle == null:
		return
	_fit()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.25), false, 1.5)
	if FloorMap.YARD.has_area():
		draw_rect(_rect(FloorMap.YARD), Color(0.16, 0.16, 0.18, 0.9))
	var here := FloorMap.room_of(battle.hero.position)
	if not RuinMap.spec.is_empty():
		# Ruins: the walls and rubble themselves, not a grid of rooms.
		var o := _rect(Rect2(Vector2.ZERO, Vector2.ONE)).position
		var k := _rect(Rect2(Vector2.ZERO, FloorMap.SIZE)).size / FloorMap.SIZE
		# Drawn at full size and scaled down: shrunk points lie too close together to fill.
		draw_set_transform(o, 0.0, k)
		for f in RuinMap.spec["floors"]:
			draw_colored_polygon(f["pts"], Color(0.42, 0.42, 0.45, 0.9))
		draw_set_transform(Vector2.ZERO)
		for h in RuinMap.spec["heaps"]:
			draw_circle(o + (h["c"] as Vector2) * k, (h["r"] as Vector2).length() * 0.55 * k.x, Color(0.3, 0.29, 0.28, 0.9))
		for w in RuinMap.spec["walls"]:
			draw_polyline(Transform2D(0.0, k, 0.0, o) * (w["pts"] as PackedVector2Array), Color(0.85, 0.85, 0.88), 1.0)
	for i in (FloorMap.ROOMS.size() if RuinMap.spec.is_empty() else 0):
		var rr := _rect(FloorMap.ROOMS[i])
		var lit := battle.room_cleared(i)
		draw_rect(rr, Color(0.62, 0.62, 0.65, 0.9) if lit else Color(0.13, 0.13, 0.15, 0.95))
	for i in (FloorMap.ROOMS.size() if RuinMap.spec.is_empty() else 0):
		draw_rect(_rect(FloorMap.ROOMS[i]), Color(0.45, 0.45, 0.48), false, 1.0)
	if RuinMap.spec.is_empty() and here >= 0 and here < FloorMap.ROOMS.size():
		draw_rect(_rect(FloorMap.ROOMS[here]), Color(1, 1, 1, 0.9), false, 1.5)
	# Camp: small grey square; boss: red dot; survivor: white dot + heading.
	var camp := _to_map(FloorMap.START_SPOT)
	draw_rect(Rect2(camp - Vector2(3, 3), Vector2(6, 6)), Color(0.8, 0.8, 0.82))
	if battle.in_boss and battle.boss != null and is_instance_valid(battle.boss) and battle.boss.alive:
		draw_circle(_to_map(battle.boss.position), 4.0, Color("e0202a"))
	var h := _to_map(battle.hero.position)
	draw_line(h, h + Vector2.from_angle(battle.hero.aim_angle) * 9.0, Color.WHITE, 2.0)
	draw_circle(h, 3.5, Color.WHITE)

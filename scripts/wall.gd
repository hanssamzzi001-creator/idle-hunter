class_name Wall
extends Node2D
## The barricade across the road. While it stands it takes every hit
## meant for the survivor; while it is broken the survivor has no cover. Its look changes
## with level: sandbags, wooden planks, steel plates, concrete.

signal broke
signal rebuilt

const HALF_WIDTH := 62.0

## Half the width of this piece (a 진지 board cell, or a full wall).
var half_width := HALF_WIDTH

var level := 1
var max_hp := 1.0
var hp := 1.0
var broken := false
## Set up in front of the survivor while a fight is on; packed away otherwise.
var deployed := false:
	set(v):
		if v != deployed:
			deployed = v
			queue_redraw()

var _shake := 0.0
var _rebuild_timer := 0.0


## Durability follows the survivor's max health (balance v2).
func setup(lvl: int, hero_max_hp: float, share := 1.0) -> void:
	var ratio := hp / max_hp if max_hp > 0.0 else 1.0
	level = lvl
	max_hp = hero_max_hp * Balance.wall_hp_ratio(level) * share
	hp = max_hp * ratio
	queue_redraw()


func refill() -> void:
	hp = max_hp
	if broken:
		broken = false
		rebuilt.emit()
	queue_redraw()


## True when a zombie at p is on the far side of the deployed cover,
## within its width and close to it: it has to break through the cover
## first. Only close up (BLOCK_DEPTH): a zombie far away in the same strip
## used to switch between "walk to the cover" and "walk to the survivor"
## every frame when the two paths left through different doors, and stood
## there forever (idle soft-lock, 2026-12-21).
func blocks(p: Vector2) -> bool:
	if not deployed or broken:
		return false
	return Balance.cover_blocks((p - position).rotated(-rotation), half_width)


## Spot on the cover's front a zombie at p walks up to.
func front_point(p: Vector2) -> Vector2:
	var local := (p - position).rotated(-rotation)
	return position + Vector2(clampf(local.x, -half_width + 6.0, half_width - 6.0), -26.0).rotated(rotation)


func take_damage(amount: float) -> void:
	if broken:
		return
	hp = maxf(hp - amount, 0.0)
	_shake = 1.0
	if hp > 0.0:
		var sfx := get_node_or_null("/root/Sfx")
		if sfx:
			sfx.play("shield_hit")
	if hp <= 0.0:
		broken = true
		_rebuild_timer = Balance.WALL_REBUILD_SEC
		broke.emit()
	queue_redraw()


## Patched up between fights (Balance.WALL_REPAIR_PER_SEC).
func repair(delta: float) -> void:
	if not broken and hp < max_hp:
		hp = minf(hp + max_hp * Balance.WALL_REPAIR_PER_SEC * delta, max_hp)
		queue_redraw()


func _process(delta: float) -> void:
	if broken:
		_rebuild_timer -= delta
		if _rebuild_timer <= 0.0:
			broken = false
			hp = max_hp * Balance.WALL_REBUILD_RATIO
			rebuilt.emit()
	if _shake > 0.0:
		_shake = move_toward(_shake, 0.0, delta * 5.0)
	queue_redraw()


func tier() -> int:
	if level >= 20:
		return 3
	if level >= 10:
		return 2
	if level >= 5:
		return 1
	return 0


func _draw() -> void:
	var o := Vector2(randf_range(-3.0, 3.0), randf_range(-1.5, 1.5)) * _shake
	var w := half_width
	if Battle.use_3d:
		if not deployed:
			return  # folded while the survivor walks
		if broken:
			_draw_bar(Color("e5534b"), 1.0 - _rebuild_timer / Balance.WALL_REBUILD_SEC, "재건 중")
		elif hp < max_hp * 0.999:
			# 에너지 실드: a bar only while it is worn down, in the shield's colour
			# (a full bar floating over an invisible shield read as clutter).
			_draw_bar(Color("ffa02e") if level < 20 else Color("4fd8ff"), hp / max_hp, "")
		return
	if broken:
		for i in 9:
			var x := -w * 0.7 + i * (1.4 * w) / 8.0
			draw_circle(o + Vector2(x, 8.0 + (i % 3) * 3.0), 9.0 + (i % 2) * 4.0, Color("8a8378"))
		_draw_bar(Color("e5534b"), 1.0 - _rebuild_timer / Balance.WALL_REBUILD_SEC, "재건 중")
		return
	draw_rect(Rect2(o + Vector2(-w, 10), Vector2(2 * w, 12)), Color(0, 0, 0, 0.18))
	match tier():
		0:
			var bags := maxi(int(2.0 * w / 37.5), 1)
			for i in bags:
				_bag(o + Vector2(-w + 19 + i * 37.5, 6), 40, 22)
			for i in bags - 1:
				_bag(o + Vector2(-w + 38 + i * 37.5, -10), 40, 22)
		1:
			draw_rect(Rect2(o + Vector2(-w, -22), Vector2(2 * w, 40)), Color("a5713d"))
			for i in 8:
				var x := -w + 6 + i * (2 * w - 12) / 8.0
				draw_rect(Rect2(o + Vector2(x, -20), Vector2((2 * w - 12) / 8.0 - 4, 36)), Color("c18a4f"))
			draw_line(o + Vector2(-w, -4), o + Vector2(w, -4), Color("7a5220"), 4.0)
		2:
			draw_rect(Rect2(o + Vector2(-w, -24), Vector2(2 * w, 42)), Color("7d8794"))
			for i in 6:
				var x := -w + i * (2 * w) / 6.0
				draw_rect(Rect2(o + Vector2(x + 3, -21), Vector2(2 * w / 6.0 - 6, 36)), Color("a3adb9"))
				draw_circle(o + Vector2(x + 10, -15), 2.5, Color("5d6672"))
				draw_circle(o + Vector2(x + 2 * w / 6.0 - 10, -15), 2.5, Color("5d6672"))
		3:
			draw_rect(Rect2(o + Vector2(-w, -28), Vector2(2 * w, 46)), Color("9c9a94"))
			draw_rect(Rect2(o + Vector2(-w, -28), Vector2(2 * w, 10)), Color("bdbab3"))
			for i in int(2.0 * w / 70.0):
				draw_line(o + Vector2(-w + 30 + i * 70, -18), o + Vector2(-w + 30 + i * 70, 18), Color("7f7d77"), 2.0)
	_draw_bar(Color("c8c8cc") if Battle.use_3d else Color("4f8cff"), hp / max_hp, "")


func _draw_bar(color: Color, ratio: float, _label: String) -> void:
	# Kept level on screen, just above the cover, however the cover turns.
	draw_set_transform(Vector2.ZERO, -rotation)
	var bw := minf(half_width * 1.3, 80.0)
	var r := Rect2(Vector2(-bw / 2.0, -46), Vector2(bw, 6))
	draw_rect(r, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(ratio, 0.0, 1.0), r.size.y)), color)
	draw_set_transform(Vector2.ZERO)


func _bag(c: Vector2, w: float, h: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("d9c08a")
	sb.set_corner_radius_all(int(h / 2.0))
	sb.border_color = Color("a68a56")
	sb.set_border_width_all(2)
	draw_style_box(sb, Rect2(c - Vector2(w, h) / 2.0, Vector2(w, h)))

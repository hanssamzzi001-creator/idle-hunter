class_name MapPlans
extends RefCounted
## Floor plans with different skeletons, so buildings don't all share
## the "big hall up the middle, rooms left and right" shape. Common
## building layouts (references: double-loaded corridor, racetrack around
## a core, L/Z-shaped and zigzag corridors, branching wings, open
## warehouse floor with racks, two blocks joined by a link corridor):
##  0 SPINE    hall up the middle (MapGen.generate, the old shape)
##  1 LOOP     a corridor ring around a block of core rooms
##  2 ZIGZAG   one corridor that turns left/right as it climbs
##  3 BRANCH   short hall with corridors branching off, and branches of
##             branches (a tree of dead ends)
##  4 RACKS    one wide floor filled with rows of racks (aisles), offices
##             along the edges
##  5 TWIN     two blocks joined by a narrow link corridor
## Each returns a layout dict like MapGen.generate, plus "links": wide
## openings between corridor pieces ([centre, vertical, width, true]).

const NAMES: Array[String] = ["중앙 홀형", "순환 복도형", "꺾인 복도형", "가지형", "선반 미로형", "두 동 연결형", "실제 건물", "지하주차장", "단지", "방 연결형", "도면"]
## Skeleton plans; plan REAL (6) and RealPlans.PARKING (7) follow real
## building types (RealPlans).
const COUNT := 6
const REAL := 6
const C := 200.0  # corridor width

## Debug: "-- plan N" forces a plan.
static var force := -1


## The plan for a stage: never the same as the stage before.
static func plan_for(theme: int, stage: int) -> int:
	if force >= 0:
		return force
	# Basement floors are car parks on every other floor.
	var b := FloorMap.basement(stage)
	if b > 0:
		if b % 2 == 1:
			return RealPlans.PARKING
		return RealPlans.MAZE
	# 2026-12-13: room-to-room floors everywhere (no big hall); every
	# third stage a complex whose main building is one of them.
	if posmod(stage, 3) == 1 and stage > FloorMap.HANDMADE_UNTIL + 2:
		return RealPlans.COMPLEX
	return RealPlans.MAZE


static func generate(theme: int, growth: float, seed_value: int, plan: int, id := "") -> Dictionary:
	if plan == Blueprints.PLAN:
		return RealPlans.blueprint(id, growth, seed_value)
	if MapDeck.VARIANT.has(id):
		return RealPlans.generate(theme, growth, seed_value, false, false, false, MapDeck.VARIANT[id])
	if plan in [REAL, RealPlans.PARKING, RealPlans.COMPLEX, RealPlans.MAZE]:
		return RealPlans.generate(theme, growth, seed_value, plan == RealPlans.PARKING, plan == RealPlans.COMPLEX, plan == RealPlans.MAZE)
	if plan == 0:
		var l := MapGen.generate(theme, growth, seed_value)
		l["plan"] = 0
		return l
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var t: Dictionary = MapGen.THEMES[theme]
	var b := {
		"rooms": [], "kinds": [], "links": [], "rng": rng, "t": t,
		"counts": {"_i": rng.randi() % (t["rooms"] as Array).size()},
		"depth": MapGen._snap(rng.randf_range(t["depth"][0], t["depth"][1]) * 0.85),
	}
	growth = clampf(growth, 0.0, 1.0)
	match plan:
		1: _loop(b, growth)
		2: _zigzag(b, growth, false)
		3: _branch(b, growth)
		4: _racks(b, growth)
		5: _zigzag(b, growth, true)
	return _finish(b, growth, plan)


# --- Builder helpers ------------------------------------------------------------

static func _name(b: Dictionary) -> String:
	var names: Array = b["t"]["rooms"]
	var counts: Dictionary = b["counts"]
	var n: String = names[int(counts["_i"]) % names.size()]
	counts["_i"] = int(counts["_i"]) + 1
	counts[n] = int(counts.get(n, 0)) + 1
	return n if counts[n] == 1 else "%s %d" % [n, counts[n]]


static func _floor(b: Dictionary) -> String:
	var f: Array = b["t"]["floors"]
	return f[(b["rng"] as RandomNumberGenerator).randi() % f.size()]


static func _free(b: Dictionary, r: Rect2) -> bool:
	for o in b["rooms"]:
		if (o[0] as Rect2).intersection(r).get_area() > 1.0:
			return false
	return true


static func _add(b: Dictionary, r: Rect2, name: String, floor: String, door: Vector2, parent: int, kind: String) -> int:
	b["rooms"].append([r, name, floor, door, parent])
	b["kinds"].append(kind)
	return b["rooms"].size() - 1


## Shared wall of two touching rects: [vertical, coord, lo, hi] or [].
static func _shared(a: Rect2, c: Rect2) -> Array:
	for xs in [[a.end.x, c.position.x], [c.end.x, a.position.x]]:
		if is_equal_approx(xs[0], xs[1]):
			var lo := maxf(a.position.y, c.position.y)
			var hi := minf(a.end.y, c.end.y)
			if hi - lo > 1.0:
				return [true, xs[0], lo, hi]
	for ys in [[a.end.y, c.position.y], [c.end.y, a.position.y]]:
		if is_equal_approx(ys[0], ys[1]):
			var lo := maxf(a.position.x, c.position.x)
			var hi := minf(a.end.x, c.end.x)
			if hi - lo > 1.0:
				return [false, ys[0], lo, hi]
	return []


## A corridor piece joined wide open to its parent corridor.
static func _corridor(b: Dictionary, r: Rect2, parent: int, name := "") -> int:
	var t: Dictionary = b["t"]
	var pr: Rect2 = b["rooms"][parent][0]
	var s := _shared(r, pr)
	var mid := MapGen._snap((s[2] + s[3]) / 2.0)
	var door := Vector2(s[1], mid) if s[0] else Vector2(mid, s[1])
	var i := _add(b, r, name if name != "" else t["wing"], t["wing_floor"], door, parent, "wing")
	var w := MapGen._snap(s[3] - s[2] - 30.0)
	if w > 100.0:
		b["links"].append([door, s[0], w, true])
	return i


## Rooms in a row along one side of room ci (0 left, 1 right, 2 above,
## 3 below), each with a door into it. Returns the new room indices.
static func _row(b: Dictionary, ci: int, side: int, depth: float, chance := 0.95, kind := "side") -> Array[int]:
	var rng: RandomNumberGenerator = b["rng"]
	var c: Rect2 = b["rooms"][ci][0]
	var along_x := side >= 2
	var lo := c.position.x if along_x else c.position.y
	var hi := c.end.x if along_x else c.end.y
	var out: Array[int] = []
	var pos := lo
	while hi - pos >= 200.0:
		var placed := false
		for w0 in [MapGen._snap(rng.randf_range(250, 380)), 240.0, 200.0]:
			var w: float = w0
			if hi - pos - w < 200.0:
				w = hi - pos
			if w < 200.0:
				continue
			var r: Rect2
			match side:
				0: r = Rect2(c.position.x - depth, pos, depth, w)
				1: r = Rect2(c.end.x, pos, depth, w)
				2: r = Rect2(pos, c.position.y - depth, w, depth)
				_: r = Rect2(pos, c.end.y, w, depth)
			if _free(b, r):
				if rng.randf() < chance:
					var tt := MapGen._snap(pos + w / 2.0 + rng.randf_range(-1, 1) * maxf(w / 2.0 - 70.0, 0.0))
					var door: Vector2
					match side:
						0: door = Vector2(c.position.x, tt)
						1: door = Vector2(c.end.x, tt)
						2: door = Vector2(tt, c.position.y)
						_: door = Vector2(tt, c.end.y)
					out.append(_add(b, r, _name(b), _floor(b), door, ci, kind))
				pos += w
				placed = true
				break
		if not placed:
			pos += 40.0
	return out


## A room behind room i, on the side away from its door.
static func _behind(b: Dictionary, i: int, size: float) -> int:
	var rng: RandomNumberGenerator = b["rng"]
	var r: Rect2 = b["rooms"][i][0]
	var d: Vector2 = b["rooms"][i][3]
	var cand: Rect2
	var door: Vector2
	if is_equal_approx(d.x, r.position.x) or is_equal_approx(d.x, r.end.x):
		var far_x := r.end.x if is_equal_approx(d.x, r.position.x) else r.position.x
		cand = Rect2(far_x if far_x == r.end.x else far_x - size, r.position.y, size, r.size.y)
		door = Vector2(far_x, MapGen._snap(r.get_center().y + rng.randf_range(-1, 1) * maxf(r.size.y / 2.0 - 70.0, 0)))
	else:
		var far_y := r.end.y if is_equal_approx(d.y, r.position.y) else r.position.y
		cand = Rect2(r.position.x, far_y if far_y == r.end.y else far_y - size, r.size.x, size)
		door = Vector2(MapGen._snap(r.get_center().x + rng.randf_range(-1, 1) * maxf(r.size.x / 2.0 - 70.0, 0)), far_y)
	if not _free(b, cand):
		return -1
	return _add(b, cand, _name(b), _floor(b), door, i, "behind")


## Entrance room under the bottom edge of the hall, around x.
static func _entrance(b: Dictionary, x: float) -> void:
	var h: Rect2 = b["rooms"][0][0]
	var m := minf(150.0, h.size.x / 2.0)
	var ex := MapGen._snap(clampf(x, h.position.x + m, h.end.x - m))
	b["rooms"].push_front([Rect2(ex - 150.0, h.end.y, 300, 250), "입구", "tile", Vector2(ex, h.end.y), 1])
	b["kinds"].push_front("entrance")
	# The hall moved to index 1: shift every parent index.
	for k in range(1, b["rooms"].size()):
		if int(b["rooms"][k][4]) >= 0:
			b["rooms"][k][4] = int(b["rooms"][k][4]) + 1


# --- Plans ------------------------------------------------------------------------
# Every plan first adds the hall as index 0; _entrance() then puts the
# entrance in front of it (index 0) at the end of the skeleton.

static func _loop(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var t: Dictionary = b["t"]
	var depth: float = b["depth"]
	var w := MapGen._snap(900.0 + 500.0 * g + rng.randf_range(0, 120))
	var h := MapGen._snap(800.0 + 500.0 * g + rng.randf_range(0, 120))
	var bottom := _add(b, Rect2(0, -C, w, C), t["hall"], t["hall_floor"], Vector2(-1, -1), -1, "hall")
	var left := _corridor(b, Rect2(0, -h + C, C, h - 2.0 * C), bottom)
	var right := _corridor(b, Rect2(w - C, -h + C, C, h - 2.0 * C), bottom)
	var top := _corridor(b, Rect2(0, -h, w, C), left)
	# Close the ring: the top corridor also opens onto the right one.
	var s := _shared(b["rooms"][top][0], b["rooms"][right][0])
	b["links"].append([Vector2(MapGen._snap((s[2] + s[3]) / 2.0), s[1]), false, s[3] - s[2] - 30.0, true])
	# Core rooms inside the ring.
	var core := Rect2(C, -h + C, w - 2.0 * C, h - 2.0 * C)
	var halves := 2 if core.size.y < 700.0 else 4
	var cw := core.size.x / 2.0
	var ch := core.size.y / float(halves / 2)
	for k in halves:
		var col := k % 2
		var rowi := k / 2
		var r := Rect2(core.position.x + cw * col, core.position.y + ch * rowi, cw, ch)
		var par := left if col == 0 else right
		var dx := r.position.x if col == 0 else r.end.x
		_add(b, r, _name(b), _floor(b), Vector2(dx, MapGen._snap(r.get_center().y + rng.randf_range(-1, 1) * maxf(ch / 2.0 - 80.0, 0))), par, "core")
	# Rooms around the outside.
	_row(b, left, 0, depth)
	_row(b, right, 1, depth)
	_row(b, top, 2, depth)
	_entrance(b, w / 2.0 + rng.randf_range(-1, 1) * w * 0.25)


static func _zigzag(b: Dictionary, g: float, twin: bool) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var t: Dictionary = b["t"]
	var depth: float = b["depth"]
	var segs: Array[int] = []
	var len0 := MapGen._snap(rng.randf_range(600, 850) + 200.0 * g)
	var hall := _add(b, Rect2(0, -len0, C, len0), t["hall"], t["hall_floor"], Vector2(-1, -1), -1, "hall")
	segs.append(hall)
	var turns := 1 if twin else 2 + int(roundf(2.0 * g))
	var dir := 1.0 if rng.randf() < 0.5 else -1.0
	var stair := rng.randf() < 0.4  # keep turning the same way (staircase) or zigzag
	var bridge := -1
	for k in turns:
		var last: Rect2 = b["rooms"][segs.back()][0]
		var vertical_last := last.size.y > last.size.x or segs.size() == 1
		if vertical_last:
			# Turn sideways at the top.
			var ln := MapGen._snap(rng.randf_range(2.0 * depth + 120.0, 2.0 * depth + 420.0)) if not twin else MapGen._snap(2.0 * depth + rng.randf_range(160, 300))
			var cw := 140.0 if twin else C
			var r := Rect2(last.end.x, last.position.y, ln, cw) if dir > 0 else Rect2(last.position.x - ln, last.position.y, ln, cw)
			var i := _corridor(b, r, segs.back(), "연결 통로" if twin else "")
			segs.append(i)
			if twin:
				bridge = i
		else:
			var ln := MapGen._snap(rng.randf_range(600, 900) + 250.0 * g)
			var x := last.end.x - C if dir > 0 else last.position.x
			var r := Rect2(x, last.position.y - ln + (last.size.y if twin else 0.0), C, ln) if not twin \
					else Rect2(last.end.x if dir > 0 else last.position.x - C, last.position.y - ln + 300.0, C, ln)
			var i := _corridor(b, r, segs.back())
			segs.append(i)
			if not stair:
				dir = -dir
	if twin:
		# Second block: a vertical corridor past the bridge.
		var last: Rect2 = b["rooms"][segs.back()][0]
		var ln := MapGen._snap(rng.randf_range(800, 1050) + 250.0 * g)
		var r := Rect2(last.end.x if dir > 0 else last.position.x - C, last.position.y - ln + 380.0, C, ln)
		segs.append(_corridor(b, r, segs.back(), t["hall"] + " 2"))
	# Rooms on both sides of every piece (not along the bridge).
	for si in segs:
		if si == bridge:
			continue
		var r: Rect2 = b["rooms"][si][0]
		if r.size.y > r.size.x:
			_row(b, si, 0, depth)
			_row(b, si, 1, depth)
		else:
			_row(b, si, 2, depth)
			_row(b, si, 3, depth)
	_entrance(b, C / 2.0)


static func _branch(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var t: Dictionary = b["t"]
	var depth: float = b["depth"]
	var len0 := MapGen._snap(rng.randf_range(550, 800) + 300.0 * g)
	_add(b, Rect2(0, -len0, C, len0), t["hall"], t["hall_floor"], Vector2(-1, -1), -1, "hall")
	var corridors: Array[int] = [0]
	var want := 3 + int(roundf(4.0 * g))
	var cw := 170.0
	for attempt in 80:
		if corridors.size() > want:
			break
		var pi: int = corridors[rng.randi() % corridors.size()]
		var p: Rect2 = b["rooms"][pi][0]
		var ln := MapGen._snap(rng.randf_range(2.0 * depth + 60.0, 2.0 * depth + 360.0))
		var r: Rect2
		if p.size.y >= p.size.x:
			var y := MapGen._snap(rng.randf_range(p.position.y, p.end.y - cw - 260.0))
			if y < p.position.y - 1.0:
				continue
			r = Rect2(p.end.x, y, ln, cw) if rng.randf() < 0.5 else Rect2(p.position.x - ln, y, ln, cw)
		else:
			if p.size.x < cw + 120.0:
				continue
			var x := MapGen._snap(rng.randf_range(p.position.x + 60.0, p.end.x - cw - 60.0))
			r = Rect2(x, p.position.y - ln, cw, ln)
			if rng.randf() < 0.3 and p.end.y < -len0 * 0.5:
				r = Rect2(x, p.end.y, cw, ln * 0.6)
		# Room for rows on both sides, clear of other corridors.
		var zone := r.grow(depth + 10.0)
		var ok := true
		for k in corridors:
			if k != pi and (b["rooms"][k][0] as Rect2).intersection(zone).get_area() > 1.0:
				ok = false
		if r.end.y > 0.0 or not ok:
			continue
		corridors.append(_corridor(b, r, pi))
	for si in corridors:
		var r: Rect2 = b["rooms"][si][0]
		var sides := [0, 1] if r.size.y > r.size.x else [2, 3]
		for sd in sides:
			_row(b, si, sd, depth, 0.85)
	# Rooms at the dead ends.
	for si in corridors.slice(1):
		var r: Rect2 = b["rooms"][si][0]
		var d: Vector2 = b["rooms"][si][3]
		var cap: Rect2
		var door: Vector2
		var sz := MapGen._snap(rng.randf_range(260, 340))
		if r.size.x > r.size.y:
			var far_right := d.x <= r.position.x + 1.0
			cap = Rect2(r.end.x, r.get_center().y - sz / 2.0, sz, sz) if far_right else Rect2(r.position.x - sz, r.get_center().y - sz / 2.0, sz, sz)
			door = Vector2(r.end.x if far_right else r.position.x, MapGen._snap(r.get_center().y))
		else:
			var up := d.y >= r.end.y - 1.0
			cap = Rect2(r.get_center().x - sz / 2.0, r.position.y - sz, sz, sz) if up else Rect2(r.get_center().x - sz / 2.0, r.end.y, sz, sz)
			door = Vector2(MapGen._snap(r.get_center().x), r.position.y if up else r.end.y)
		if _free(b, cap) and cap.end.y <= 0.0:
			_add(b, cap, _name(b), _floor(b), door, si, "end")
	_entrance(b, C / 2.0)


static func _racks(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var t: Dictionary = b["t"]
	var depth: float = b["depth"]
	var w := MapGen._snap(900.0 + 450.0 * g + rng.randf_range(0, 150))
	var h := MapGen._snap(850.0 + 450.0 * g + rng.randf_range(0, 150))
	var hall := _add(b, Rect2(0, -h, w, h), t["hall"], t["hall_floor"], Vector2(-1, -1), -1, "racks")
	_row(b, hall, 2, depth * 0.9)
	_row(b, hall, 0 if rng.randf() < 0.5 else 1, depth * 0.9, 0.9)
	if g > 0.5:
		_row(b, hall, 1 if b["rooms"].size() % 2 == 0 else 0, depth * 0.9, 0.7)
	_entrance(b, w * rng.randf_range(0.3, 0.7))


## Rows of racks on an open floor: aisles every ~170 px, cross aisles,
## a clear band in front of the way in and every door.
static func _rack_rows(b: Dictionary, hall_i: int, furniture: Array) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var h: Rect2 = b["rooms"][hall_i][0]
	var doors := MapGen._doors_of(b["rooms"], hall_i)
	var horizontal := rng.randf() < 0.5
	var x := h.position.x + 150.0
	var inner := Rect2(h.position.x + 130.0, h.position.y + 130.0, h.size.x - 260.0, h.size.y - 360.0)
	if horizontal:
		var y := inner.position.y
		while y < inner.end.y - 40.0:
			var xx := inner.position.x
			while xx < inner.end.x - 120.0:
				var ln := minf(MapGen._snap(rng.randf_range(260, 480)), inner.end.x - xx)
				var r := Rect2(xx, y, ln, 44.0)
				if ln >= 120.0 and MapGen._fits(r, h, doors, furniture, 30.0):
					furniture.append([hall_i, r, 0.9, "shelf"])
				xx += ln + MapGen._snap(rng.randf_range(110, 170))
			y += 170.0
	else:
		while x < inner.end.x - 40.0:
			var yy := inner.position.y
			while yy < inner.end.y - 120.0:
				var ln := minf(MapGen._snap(rng.randf_range(260, 480)), inner.end.y - yy)
				var r := Rect2(x, yy, 44.0, ln)
				if ln >= 120.0 and MapGen._fits(r, h, doors, furniture, 30.0):
					furniture.append([hall_i, r, 0.9, "shelf"])
				yy += ln + MapGen._snap(rng.randf_range(110, 170))
			x += 170.0


# --- Finish ---------------------------------------------------------------------

static func _finish(b: Dictionary, g: float, plan: int) -> Dictionary:
	var rng: RandomNumberGenerator = b["rng"]
	var t: Dictionary = b["t"]
	var rooms: Array = b["rooms"]
	var kinds: Array = b["kinds"]
	# Rooms tucked behind others, more as floors grow.
	var base := rooms.size()
	for i in base:
		if kinds[i] in ["side", "core"] and rng.randf() < 0.15 + 0.25 * g:
			_behind(b, i, MapGen._snap(rng.randf_range(200, 280)))
	# Boss: the room farthest along the way from the entrance, with a deep
	# room behind it when there is space.
	var far := {}
	var boss := 1
	for i in rooms.size():
		var dist := 0.0
		var k := i
		while k > 0 and int(rooms[k][4]) >= 0:
			var p := int(rooms[k][4])
			dist += (rooms[k][0] as Rect2).get_center().distance_to((rooms[p][0] as Rect2).get_center())
			k = p
		far[i] = dist
		if kinds[i] in ["side", "core", "end", "behind"] and dist > float(far.get(boss, -1.0)):
			boss = i
	var deep := _behind(b, boss, 280.0)
	if deep >= 0:
		boss = deep
		rooms[boss][1] = t["deep"]
		rooms[boss][2] = "concrete"
	else:
		rooms[boss][1] = t["top"]
	# Furniture.
	var furniture: Array = []
	for i in rooms.size():
		if kinds[i] == "racks":
			_rack_rows(b, i, furniture)
		elif kinds[i] in ["hall", "wing"]:
			_corridor_props(b, i, furniture)
		else:
			MapGen._furnish(rooms, i, furniture, rng, t, kinds[i])
	# Move everything so the map starts at (0, 0).
	var bounds: Rect2 = rooms[0][0]
	for r in rooms:
		bounds = bounds.merge(r[0])
	var shift := -bounds.position + Vector2(20, 20)
	for r in rooms:
		r[0] = Rect2((r[0] as Rect2).position + shift, (r[0] as Rect2).size)
		if r[3] != Vector2(-1, -1):
			r[3] = r[3] + shift
	for f in furniture:
		f[1] = Rect2((f[1] as Rect2).position + shift, (f[1] as Rect2).size)
	var links: Array = []
	for l in b["links"]:
		links.append([l[0] + shift, l[1], l[2], true])
	var weights: Array = []
	for i in rooms.size():
		weights.append(0 if i == 0 or i == boss else (2 if kinds[i] in ["hall", "racks"] else 1))
	var br: Rect2 = rooms[boss][0]
	return {
		"name": t["name"],
		"size": bounds.size + Vector2(40, 40),
		"rooms": rooms,
		"weights": weights,
		"boss": br.get_center(),
		"boss_room": boss,
		"furniture": furniture,
		"links": links,
		"plan": plan,
	}


## A few benches/carts against corridor walls, away from doors and joins.
static func _corridor_props(b: Dictionary, i: int, furniture: Array) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var r: Rect2 = b["rooms"][i][0]
	var doors := MapGen._doors_of(b["rooms"], i)
	for l in b["links"]:
		doors.append(l[0])
	var p: Array = (b["t"]["islands"] as Array)[0]
	var vertical := r.size.y > r.size.x
	var n := int(maxf(r.size.x, r.size.y) / 330.0)
	for k in n:
		var sz := Vector2(minf(p[0], 40.0), minf(p[1], 140.0)) if vertical else Vector2(minf(p[1], 140.0), minf(p[0], 40.0))
		var pos: Vector2
		if vertical:
			pos = Vector2(r.position.x + 16.0 if rng.randf() < 0.5 else r.end.x - 16.0 - sz.x, rng.randf_range(r.position.y + 40.0, r.end.y - 40.0 - sz.y))
		else:
			pos = Vector2(rng.randf_range(r.position.x + 40.0, r.end.x - 40.0 - sz.x), r.position.y + 16.0 if rng.randf() < 0.5 else r.end.y - 16.0 - sz.y)
		var fr := Rect2(pos.snapped(Vector2(10, 10)), sz)
		var ok := true
		for d in doors:
			if fr.grow(120.0).has_point(d):
				ok = false
		if ok and MapGen._fits(fr, r, [], furniture, 80.0):
			furniture.append([i, fr, p[2]])

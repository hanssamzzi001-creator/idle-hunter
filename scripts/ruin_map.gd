class_name RuinMap
extends RefCounted
## Bombed-out buildings (이드 2026-12-23: 네모 방이 다닥다닥 붙은 느낌 대신
## 무너져 뚫린 건물). A floor here is not a set of rectangles that share
## walls: it is a few torn pieces of a building, each turned its own way,
## with the collapse between them open to walk through.
##
## Three choices make a floor, dealt so that none comes round soon
## (MapDeck):
##  - SHAPES: how the building came down (where the pieces and the gaps are);
##  - KINDS: what it was (floors, walls, furniture);
##  - SITES: what it stands on (road, park, car park, square, works yard).
## The salt then draws sizes, angles, breaks and mirror anew.
##
## The layout is plain data in `spec`; RuinView draws it, apply() hands it to
## FloorMap: walls as free lines, and one walk grid flood-filled from the
## start, so whatever is shown as reachable is reachable. FloorMap.ROOMS are
## only invisible zones for spawning.

const PLAN := 20

const SHAPES := ["breach", "pancake", "crater", "split", "corner", "houses", "arc", "toppled", "zigzag", "hall"]
## name, [floor texture, tint] x2, wall [texture, tint], furniture along the
## walls, things lying about.
const KINDS := {
	"home": ["무너진 주택", [["wood_planks_dirt", "a89a8c"], ["dirty_tiles", "948c84"]], ["brick", "e0d0c4"], ["bed", "drawer", "sofa", "bookshelf", "desk"], ["trashbag", "pcrate"]],
	"apart": ["무너진 아파트", [["laminate_floor", "8c847a"], ["floor_tiles_09", "a8a8a4"]], ["plaster", "d8cdb4"], ["sofa", "bed", "bookshelf", "drawer"], ["trashbag", "pcrate"]],
	"school": ["무너진 학교", [["laminate_floor", "a08c70"], ["dirty_concrete", "98a48e"]], ["plaster", "b4c49c"], ["schooldesk", "schooldesk", "bookshelf", "drawer"], ["schooldesk", "pcrate"]],
	"clinic": ["무너진 병원", [["floor_tiles_09", "a0b6b0"], ["floor_tiles_06", "a8b8b4"]], ["plaster", "bcd4cc"], ["bed", "bed", "drawer", "desk"], ["bed", "trashbag"]],
	"office": ["무너진 사무실", [["dirty_concrete", "9caab8"], ["concrete_pavers_02", "a8b0b8"]], ["plaster", "a8b4c0"], ["desk", "desk", "shelves", "sofa"], ["desk", "pcrate"]],
	"shop": ["무너진 상가", [["floor_tiles_06", "b8a890"], ["floor_tiles_09", "aca084"]], ["plaster", "dca86c"], ["shelves", "shelves", "drawer", "crate"], ["shelves", "pcrate"]],
	"works": ["무너진 공장", [["dirty_concrete", "b4aa9c"], ["cracked_concrete", "a09c94"]], ["brick", "c0aca0"], ["shelves", "tank", "crate", "desk"], ["tyre", "crate"]],
	"library": ["무너진 도서관", [["wood_planks_dirt", "a89484"], ["concrete_pavers_02", "c0b49c"]], ["stone", "ccc4b4"], ["bookshelf", "bookshelf", "desk", "bookshelf"], ["bookshelf", "desk"]],
	"police": ["무너진 경찰서", [["floor_tiles_06", "a4b4cc"], ["dirty_concrete", "a4a8ac"]], ["plaster", "8ca4c4"], ["desk", "drawer", "shelves", "sofa"], ["desk", "pcrate"]],
	"hotel": ["무너진 호텔", [["dirty_tiles", "98847c"], ["laminate_floor", "847468"]], ["stone", "d8c4a4"], ["sofa", "bed", "drawer", "sofa"], ["sofa", "trashbag"]],
}
const SITES := ["road", "park", "lot", "square", "yard"]
## Names underground: the same collapse, seen from the basement.
const BELOW := "%s 지하 %d층"

static var spec := {}
static var rng := RandomNumberGenerator.new()

## Working data while a floor is laid out.
static var W := 1700.0
static var H := 2500.0
static var S := Vector2.ZERO
static var _kind: Array = []
static var _pieces: Array[PackedVector2Array] = []
static var _under := false


static func active() -> bool:
	return not spec.is_empty()


static func clear() -> void:
	spec = {}


## Lays the floor out. `card` has shape, kind, site and salt.
static func use(card: Dictionary, stage: int) -> void:
	_under = FloorMap.basement(stage) > 0
	var g := FloorMap.growth(stage)
	var best := {}
	var best_open := 0.0
	# A draw that leaves too little to walk on is drawn again.
	for attempt in 8:
		rng.seed = hash([card["shape"], card["kind"], card["site"], int(card["salt"]), attempt])
		_lay(card, g)
		var open := _apply(stage)
		if open > best_open:
			best_open = open
			best = spec
		if open >= 0.42:
			return
	spec = best
	_apply(stage)


static func _lay(card: Dictionary, g: float) -> void:
	W = lerpf(1360.0, 1700.0, g)
	H = lerpf(1950.0, 2480.0, g)
	_kind = KINDS[card["kind"]]
	_pieces = []
	spec = {
		"card": card, "size": Vector2(W, H), "walls": [], "heaps": [], "slabs": [], "floors": [], "props": [], "paint": [],
		"cars": [], "trees": [], "beams": [], "lines": [], "blocks": [], "drums": [], "spills": [], "site": "under" if _under else card["site"],
	}
	S = Vector2(W * rng.randf_range(0.42, 0.58), H - 430.0)
	spec["start"] = S
	_threshold()
	match str(card["shape"]):
		"breach": _shape_breach()
		"pancake": _shape_pancake()
		"crater": _shape_crater()
		"split": _shape_split()
		"corner": _shape_corner()
		"houses": _shape_houses()
		"arc": _shape_arc()
		"toppled": _shape_toppled()
		"zigzag": _shape_zigzag()
		"hall": _shape_hall()
	_site(spec["site"])
	_rim()
	_clutter()
	# A wall that came later may run through something put down before it.
	spec["props"] = spec["props"].filter(func(q: Dictionary) -> bool:
		return q["b"] < 20.0 or not spec["walls"].any(func(w: Dictionary) -> bool:
			for i in w["pts"].size() - 1:
				if q["p"].distance_to(Geometry2D.get_closest_point_to_segment(q["p"], w["pts"][i], w["pts"][i + 1])) < q["b"] * 0.7 + 8.0:
					return true
			return false))
	spec["trees"] = spec["trees"].filter(func(q: Dictionary) -> bool:
		return not spec["blocks"].any(func(b: Dictionary) -> bool: return q["p"].distance_to(b["c"]) < b["r"] + 105.0 * q["s"]))
	if rng.randf() < 0.5:
		_mirror()
	for f in spec["floors"]:
		f["pts"] = fillable(f["pts"])


## The outline, tidied until it can be cut into triangles. Clipping one piece
## by another now and then leaves a loop or a hair-thin spur.
static func fillable(pts: PackedVector2Array) -> PackedVector2Array:
	for d in [0.0, 2.0, 5.0, 10.0]:
		var best := pts
		if d > 0.0:
			# In and out again: spurs thinner than this do not come back.
			var area := 0.0
			for q in Geometry2D.offset_polygon(pts, -d):
				for r in Geometry2D.offset_polygon(q, d):
					var b := RuinMap._area(r)
					if b > area:
						area = b
						best = r
		if not Geometry2D.triangulate_polygon(best).is_empty():
			return best
	return Geometry2D.convex_hull(pts)


static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return absf(s) * 0.5


# --- Small tools -----------------------------------------------------------------

static func rr(a: float, b: float) -> float:
	return rng.randf_range(a, b)


static func at(o: Vector2, a: float, u: float, v: float) -> Vector2:
	return o + Vector2(u, v).rotated(a)


static func wall(pts: Array, h := 1.0, outer := true) -> void:
	spec["walls"].append({"pts": PackedVector2Array(pts), "h": h, "outer": outer})


static func heap(c: Vector2, r: Vector2, ang: float, h: float, block := true) -> void:
	if block and c.distance_to(S) < 250.0 + r.x:
		return
	spec["heaps"].append({"c": c, "r": r, "a": ang, "h": h, "block": block})


static func slab(c: Vector2, sz: Vector2, ang: float, tex := 0, up := 0.0) -> void:
	if c.distance_to(S) < 260.0 + sz.length() / 2.0:
		return
	spec["slabs"].append({"c": c, "sz": sz, "a": ang, "tilt": Vector2(rr(0.1, 0.26) * _sg(), rr(0.06, 0.2) * _sg()), "lift": rr(0.2, 0.32) + up, "tex": tex})


static func _sg() -> float:
	return 1.0 if rng.randf() < 0.5 else -1.0


static func blob(ch: int, c: Vector2, r: Vector2, ang := 0.0, k := 1.0) -> void:
	spec["paint"].append([ch, c, r, ang, k])


static func trail(ch: int, pts: Array, half: float, k := 1.0) -> void:
	spec["paint"].append([ch, curve(pts), half, 0.0, k])


## A smooth line through the points.
static func curve(pts: Array, step := 60.0) -> PackedVector2Array:
	var c := Curve2D.new()
	c.bake_interval = step
	for i in pts.size():
		var t: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]) / 6.0
		c.add_point(pts[i], -t, t)
	return c.get_baked_points()


## True when a circle is clear of what is laid out so far.
static func clear_at(p: Vector2, r: float, floors_too := false) -> bool:
	if p.distance_to(S) < 150.0 + r:
		return false
	for h in spec["heaps"]:
		if h["block"] and p.distance_to(h["c"]) < maxf(h["r"].x, h["r"].y) * 0.95 + r:
			return false
	for s in spec["slabs"]:
		if p.distance_to(s["c"]) < s["sz"].length() * 0.5 + r:
			return false
	for w in spec["walls"]:
		var pts: PackedVector2Array = w["pts"]
		for i in pts.size() - 1:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])) < r + 8.0:
				return false
	for q in spec["props"]:
		if p.distance_to(q["p"]) < q["b"] + r:
			return false
	for q in spec["cars"]:
		if p.distance_to(q["p"]) < q["box"].x * 0.5 + r:
			return false
	for q in spec["trees"]:
		if p.distance_to(q["p"]) < 100.0 * q["s"] + r:
			return false
	for q in spec["drums"]:
		if p.distance_to(q["c"]) < 30.0 + r:
			return false
	for q in spec["blocks"]:
		if p.distance_to(q["c"]) < q["r"] + r:
			return false
	if floors_too:
		for f in _pieces:
			if Geometry2D.is_point_in_polygon(p, f):
				return false
	return true


# --- A piece of a building ----------------------------------------------------------

## What is left of one part of the building: a torn floor, walls on the
## sides that still stand, a stump of a partition, and its furniture.
## `torn`: sides that fell (0 top, 1 right, 2 bottom, 3 left).
static func piece(c: Vector2, sz: Vector2, a: float, torn: Array, floor_i := -1, by_start := false) -> void:
	var fi := floor_i if floor_i >= 0 else rng.randi() % 2
	# Pieces never lie over each other: one that would is made smaller and
	# moved off.
	var out := PackedVector2Array()
	for attempt in 14:
		out = _outline(c, sz, a, torn)
		var bad := false
		for q in out:
			if q.x < 90.0 or q.x > W - 90.0 or q.y < 110.0 or (q.y > S.y + 60.0 and not by_start):
				bad = true
		for f in _pieces:
			if not Geometry2D.intersect_polygons(Geometry2D.offset_polygon(out, 34.0)[0] if not Geometry2D.offset_polygon(out, 34.0).is_empty() else out, f).is_empty():
				bad = true
				c += (c - _mid(f)).normalized() * 16.0
		if Geometry2D.is_point_in_polygon(S, out) or S.distance_to(_near(out, S)) < (118.0 if by_start else 210.0):
			bad = true
			c += Vector2(signf(c.x - S.x) * 14.0, 0) if by_start else Vector2(0, -24)
		if not bad:
			break
		c.x = clampf(c.x, 240.0, W - 240.0)
		c.y = maxf(c.y, 240.0)
		sz *= 0.93
		out = PackedVector2Array()
	if out.is_empty() or minf(sz.x, sz.y) < 200.0:
		return
	_pieces.append(out)
	var fl: Array = _kind[1][fi]
	spec["floors"].append({"pts": out, "tex": fl[0], "col": fl[1], "a": a + (PI / 2.0 if rng.randf() < 0.4 else 0.0)})
	var hx := sz.x / 2.0
	var hy := sz.y / 2.0
	var cs := [Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)]
	# Walls: neighbouring standing sides join at their corner; each long
	# side has a hole to walk through.
	var run: Array = []
	var first := 0
	for k in 4:
		if (k + 3) % 4 in torn and not k in torn:
			first = k
	for j in 4:
		var k := (first + j) % 4
		if k in torn:
			_wall_run(c, a, run)
			run = []
			continue
		var p0: Vector2 = cs[k]
		var p1: Vector2 = cs[(k + 1) % 4]
		var l := p0.distance_to(p1)
		if run.is_empty():
			run.append(p0.lerp(p1, rr(0.0, 0.12)) if (k + 3) % 4 in torn else p0)
		if l > 330.0 and rng.randf() < 0.75:
			var hole := rr(130.0, 190.0)
			var m := rr(0.3, 0.7) * l
			run.append(p0.move_toward(p1, m - hole / 2.0))
			_wall_run(c, a, run)
			run = [p0.move_toward(p1, m + hole / 2.0)]
		run.append(p1 if not (k + 1) % 4 in torn else p1.lerp(p0, rr(0.02, 0.25)))
	_wall_run(c, a, run)
	# Rubble under it, and spilt over the edges that tore.
	blob(2, c, sz * rr(0.6, 0.7), a, 0.9)
	for k in torn:
		var p0: Vector2 = cs[k]
		var p1: Vector2 = cs[(k + 1) % 4]
		var l := p0.distance_to(p1)
		for i in maxi(2, int(l / 150.0)):
			var q := p0.lerp(p1, (i + rr(0.2, 0.8)) / maxi(2, int(l / 150.0))) * rr(0.82, 0.98)
			var w := at(c, a, q.x, q.y)
			spill(w, Vector2(rr(90, 150), rr(60, 100)), rr(0, PI))
			if rng.randf() < 0.4:
				heap(w, Vector2(rr(60, 95), rr(34, 50)), a + (0.0 if k % 2 == 0 else PI / 2.0) + rr(-0.5, 0.5), rr(0.25, 0.5), rng.randf() < 0.6)
	# A stump of a partition, from a standing side inwards.
	if minf(sz.x, sz.y) > 340.0:
		for k in 4:
			if k in torn or rng.randf() < 0.35:
				continue
			var p0: Vector2 = cs[k]
			var p1: Vector2 = cs[(k + 1) % 4]
			var root := p0.lerp(p1, rr(0.35, 0.65))
			var inw := (p1 - p0).normalized().orthogonal() * -1.0
			if (root + inw * 10.0).length() > root.length():
				inw = -inw
			var tip := root + inw * rr(0.22, 0.4) * minf(sz.x, sz.y)
			var pts := [at(c, a, root.x, root.y), at(c, a, tip.x, tip.y)]
			if rng.randf() < 0.45:
				var turn: Vector2 = tip + (p1 - p0).normalized() * rr(50, 110) * _sg()
				pts.append(at(c, a, turn.x, turn.y))
			wall(pts, 0.85, false)
			break
	# Furniture with its back to the walls that stand.
	for k in 4:
		if k in torn:
			continue
		var p0: Vector2 = cs[k]
		var p1: Vector2 = cs[(k + 1) % 4]
		var l := p0.distance_to(p1)
		var inw := (p1 - p0).normalized().orthogonal() * -1.0
		if ((p0 + p1) / 2.0 + inw * 10.0).length() > ((p0 + p1) / 2.0).length():
			inw = -inw
		var u := rr(80.0, 130.0)
		while u < l - 70.0:
			if rng.randf() < 0.72:
				var m: String = _kind[3][rng.randi() % (_kind[3] as Array).size()]
				var q := p0.move_toward(p1, u) + inw * 50.0
				var w := at(c, a, q.x, q.y)
				put(m, w, inw.rotated(a).angle() - PI / 2.0 + (rr(-0.1, 0.1) if rng.randf() < 0.7 else rr(-0.7, 0.7)))
			u += rr(110.0, 190.0)
	# Desks and benches out in the room, knocked about.
	for i in int(sz.x * sz.y / 90000.0):
		var q := Vector2(rr(-0.25, 0.25) * sz.x, rr(-0.25, 0.25) * sz.y)
		put(str(_kind[3][0]) if rng.randf() < 0.5 else str(_kind[4][rng.randi() % 2]), at(c, a, q.x, q.y), a + rr(-0.6, 0.6))


## Radius that people keep off, by model.
const BULK := {"barrier": 46.0, "trashcan": 24.0, "trashbag": 0.0, "tyre": 0.0, "crate": 34.0, "pcrate": 0.0, "sofa": 46.0, "schooldesk": 28.0, "desk": 50.0, "shelves": 38.0, "bed": 52.0, "drawer": 38.0, "bookshelf": 42.0, "tank": 0.0, "planter": 34.0, "rim": 0.0, "covered_car": 100.0, "lamp": 10.0, "pot": 0.0}


static func put(m: String, p: Vector2, yaw: float, sc := 1.0) -> bool:
	var b: float = BULK[m]
	if p.x < 60.0 or p.y < 60.0 or p.x > W - 60.0 or p.y > H - 60.0 or not clear_at(p, maxf(b, 14.0) * 0.8 + 6.0):
		return false
	spec["props"].append({"m": m, "p": p, "yaw": yaw, "s": sc, "b": b})
	return true


static func _wall_run(c: Vector2, a: float, run: Array) -> void:
	if run.size() < 2:
		return
	var pts: Array = []
	for q in run:
		pts.append(at(c, a, q.x, q.y))
	wall(pts, 1.2)


static func _mid(p: PackedVector2Array) -> Vector2:
	var m := Vector2.ZERO
	for q in p:
		m += q
	return m / p.size()


static func _near(poly: PackedVector2Array, p: Vector2) -> Vector2:
	var best := poly[0]
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		if q.distance_squared_to(p) < best.distance_squared_to(p):
			best = q
	return best


## The floor's outline: straight where a wall stands, bitten off where it
## fell.
static func _outline(c: Vector2, sz: Vector2, a: float, torn: Array) -> PackedVector2Array:
	var hx := sz.x / 2.0
	var hy := sz.y / 2.0
	var cs := [Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)]
	var out := PackedVector2Array()
	for k in 4:
		var p0: Vector2 = cs[k]
		var p1: Vector2 = cs[(k + 1) % 4]
		var prev := (k + 3) % 4 in torn
		if not (k in torn and prev):
			out.append(at(c, a, p0.x, p0.y))
		else:
			var cut := p0 * rr(0.68, 0.85)
			out.append(at(c, a, cut.x, cut.y))
		if k in torn:
			var n := (p1 - p0).normalized().orthogonal()
			if ((p0 + p1) / 2.0 + n).length() > ((p0 + p1) / 2.0).length():
				n = -n
			var deep := minf(sz.x, sz.y)
			for t in [0.22, 0.4, 0.58, 0.78]:
				var q := p0.lerp(p1, t + rr(-0.05, 0.05)) + n * deep * rr(0.02, 0.2)
				out.append(at(c, a, q.x, q.y))
	return out


## Grit and small stones thrown over whatever lies there.
static func spill(c: Vector2, r: Vector2, ang: float) -> void:
	spec["spills"].append({"c": c, "r": r, "a": ang})


## The slope of rubble where a piece broke off, with plates on it.
static func fall(c: Vector2, r: float, ang: float, plates := 1) -> void:
	blob(2, c, Vector2(r * 1.7, r * 1.25), ang)
	for i in 5:
		spill(c + Vector2.from_angle(ang + TAU * i / 5.0) * r * rr(0.7, 1.2), Vector2(r, r * 0.7) * rr(0.6, 0.9), rr(0, PI))
	heap(c + Vector2.from_angle(ang) * r * 0.45, Vector2(r * rr(0.7, 0.95), r * rr(0.4, 0.55)), ang + rr(-0.5, 0.5), rr(0.5, 0.8))
	for i in plates:
		var p := c - Vector2.from_angle(ang + rr(-0.8, 0.8)) * r * rr(0.5, 0.95)
		slab(p, Vector2(rr(190, 310), rr(140, 210)), rr(-PI, PI), rng.randi() % 2)


# --- Where the survivor starts ---------------------------------------------------------

## The start is what is looked at most, so it lies in the ruin as well, not
## on the open ground before it. Open: a ring round the survivor and the way
## ahead.
static func _threshold() -> void:
	var s := _sg()
	match rng.randi() % 5:
		0:
			# In what was the entrance hall: its floor, back wall and one side.
			var a := rr(-0.2, 0.2)
			var c := S + Vector2(rr(-40, 40), rr(-20, 20))
			_lobby(c, Vector2(rr(500, 580), rr(450, 520)), a, s)
		1:
			# Between two corners that still stand.
			_flank(s, rr(-60, 20), rr(0.1, 0.4))
			_flank(-s, rr(-190, -120), rr(-0.4, -0.1))
		2:
			# Beside a gutted room, a fallen floor on the other side.
			_flank(s, rr(-80, 0), rr(-0.3, 0.3))
			_plate(S + Vector2(-s * rr(255, 290), rr(-130, 0)))
			_mound(S + Vector2(-s * rr(200, 260), rr(-330, -260)), 0.6)
		3:
			# In a gap torn through a long wall.
			var a := rr(-0.3, 0.3)
			for d in [-1.0, 1.0]:
				var o := S + Vector2(d * 150.0, rr(-190, -150)).rotated(a * 0.5)
				var e := o + Vector2(d * rr(280, 380), 0).rotated(a)
				wall([o, e, e + Vector2(d * rr(20, 60), rr(170, 300))], 1.25)
				_mound(o + Vector2(d * 20, rr(30, 60)), 0.45)
				put(str(_kind[3][0]), e + Vector2(-d * 70, 80), rr(-0.4, 0.4))
			blob(2, S + Vector2(0, -160), Vector2(520, 200), a)
			spec["floors"].append({"pts": PackedVector2Array([S + Vector2(-520, -130), S + Vector2(-120, -140), S + Vector2(-150, -20), S + Vector2(-190, 110), S + Vector2(-330, 190), S + Vector2(-500, 130)]), "tex": _kind[1][1][0], "col": _kind[1][1][1], "a": a})
		4:
			# Among plates and beams that slid off the building.
			_plate(S + Vector2(s * rr(250, 285), rr(-160, -90)))
			_plate(S + Vector2(-s * rr(255, 290), rr(30, 120)))
			_flank(-s, rr(-330, -270), rr(-0.5, 0.5))
			spec["beams"].append({"c": S + Vector2(s * rr(200, 260), rr(90, 170)), "l": rr(240, 340), "a": rr(-0.8, 0.8)})
			_mound(S + Vector2(s * rr(240, 290), rr(60, 140)), 0.55)
	for i in 6:
		var d := Vector2.from_angle(rr(0, TAU)) * rr(150, 300)
		spill(S + d, Vector2(rr(90, 140), rr(60, 90)), rr(0, PI))


static func _mound(c: Vector2, h: float) -> void:
	spec["heaps"].append({"c": c, "r": Vector2(rr(85, 120), rr(50, 70)), "a": rr(-0.6, 0.6), "h": h, "block": true})
	spill(c, Vector2(190, 130), 0.0)


static func _plate(c: Vector2) -> void:
	_mound(c + Vector2(rr(-40, 40), rr(-40, 40)), 0.45)
	spec["slabs"].append({"c": c, "sz": Vector2(rr(230, 300), rr(170, 210)), "a": rr(-PI, PI), "tilt": Vector2(rr(0.1, 0.24) * _sg(), rr(0.06, 0.2) * _sg()), "lift": rr(0.24, 0.34), "tex": rng.randi() % 2})


## A room on one side of the start, open towards it.
static func _flank(s: float, dy: float, a: float) -> void:
	var w := rr(330.0, 400.0)
	piece(S + Vector2(s * (w * 0.5 + 135.0), dy), Vector2(w, rr(380, 480)), a, [3, 0] if s > 0.0 else [1, 0], -1, true)


static func _lobby(c: Vector2, sz: Vector2, a: float, s: float) -> void:
	var out := _outline(c, sz, a, [0, 1 if s > 0.0 else 3])
	_pieces.append(out)
	var fl: Array = _kind[1][0]
	spec["floors"].append({"pts": out, "tex": fl[0], "col": fl[1], "a": a})
	var h := sz / 2.0
	var x := -s * h.x
	wall([at(c, a, x, -h.y * rr(0.5, 0.9)), at(c, a, x, h.y), at(c, a, x + s * sz.x * rr(0.25, 0.35), h.y)], 1.25)
	wall([at(c, a, x + s * sz.x * rr(0.55, 0.62), h.y), at(c, a, -x * rr(0.8, 1.0), h.y)], 1.2)
	wall([at(c, a, -x, h.y * 0.7), at(c, a, -x, h.y * rr(-0.2, 0.1))], 1.1)
	for u in [0.2, 0.45, 0.72]:
		put(str(_kind[3][rng.randi() % (_kind[3] as Array).size()]), at(c, a, x + s * 56.0, lerpf(-h.y, h.y, u)), a + (PI / 2.0 if s < 0.0 else -PI / 2.0))
	put(str(_kind[3][0]), at(c, a, -x * 0.4, h.y - 56.0), a + PI)
	_mound(at(c, a, -x * 0.86, -h.y * 0.62), 0.6)
	for i in 4:
		spill(at(c, a, lerpf(-h.x, h.x, (i + 0.5) / 4.0), -h.y * rr(0.7, 0.95)), Vector2(150, 90), rr(0, PI))


# --- How it came down ------------------------------------------------------------------

static func _top() -> float:
	return S.y - 190.0


## One big building with a scar torn through it from the front to the back.
static func _shape_breach() -> void:
	var a := rr(0.12, 0.34) * _sg()
	var o := Vector2(W / 2.0, _top() * 0.53)
	var bx := W * 0.76
	var by := _top() * 0.86
	var sx := rr(0.4, 0.6)
	var sy := rr(0.42, 0.58)
	var gap := rr(150.0, 210.0)
	for q in [[0, 0, [1, 2]], [1, 0, [2, 3]], [1, 1, [0, 3]], [0, 1, [0, 1]]]:
		var w0 := bx * (sx if q[0] == 0 else 1.0 - sx) - gap * 0.5
		var h0 := by * (sy if q[1] == 0 else 1.0 - sy) - gap * 0.5
		var u := -bx / 2.0 + w0 / 2.0 if q[0] == 0 else bx / 2.0 - w0 / 2.0
		var v := -by / 2.0 + h0 / 2.0 if q[1] == 0 else by / 2.0 - h0 / 2.0
		piece(at(o, a, u, v), Vector2(w0, h0), a + rr(-0.13, 0.13), q[2])
	var c := at(o, a, bx * (sx - 0.5), by * (sy - 0.5))
	fall(c, rr(170, 220), a + PI / 2.0 + rr(-0.6, 0.6), 2)
	fall(c.lerp(Vector2(S.x, _top()), 0.62), rr(110, 140), a, 1)
	blob(2, Vector2(S.x, _top() + 60.0), Vector2(300, 220), a)


## The middle went down floor on floor; only the outer parts stand.
static func _shape_pancake() -> void:
	var o := Vector2(W / 2.0, _top() * 0.52)
	var rx := W * 0.3
	var ry := _top() * 0.34
	var n := 5
	var a0 := rr(0.0, TAU)
	for i in n:
		var t := a0 + TAU * i / n + rr(-0.12, 0.12)
		var p := o + Vector2(cos(t) * rx, sin(t) * ry)
		# Its back to the outside, whichever way that is.
		piece(p, Vector2(rr(400, 520), rr(330, 420)), t + PI / 2.0 + rr(-0.2, 0.2), [2] if rng.randf() < 0.6 else [2, 1])
	blob(2, o, Vector2(rx * 1.1, ry * 0.8), 0.0)
	var st := rr(0.0, TAU)
	for i in 5:
		var d := Vector2.from_angle(st + TAU * i / 5.0) * rr(20.0, 80.0)
		slab(o + d, Vector2(rr(260, 340), rr(200, 260)) * (1.0 - i * 0.08), st + i * rr(0.5, 0.8), i % 2, 0.16 * i)
	heap(o + Vector2(rr(-90, 90), 130), Vector2(190, 90), rr(-0.3, 0.3), 0.6)
	heap(o + Vector2(rr(-60, 60), -140), Vector2(170, 80), rr(-0.4, 0.4), 0.6)


## A bomb came down in the middle: a burnt hollow with the pieces thrown
## round it.
static func _shape_crater() -> void:
	var o := Vector2(W * rr(0.42, 0.58), _top() * rr(0.46, 0.58))
	var r := rr(240.0, 290.0)
	blob(3, o, Vector2(r, r) * 1.15)
	blob(2, o, Vector2(r, r) * 1.7)
	var n := 8
	var a0 := rr(0, TAU)
	for i in n:
		if i % 3 == 1:
			continue  # ways down into it
		var t := a0 + TAU * i / n
		heap(o + Vector2.from_angle(t) * r * 1.08, Vector2(rr(80, 125), rr(38, 56)), t + PI / 2.0, rr(0.35, 0.6))
	for i in 6:
		var t := a0 + TAU * (i + rr(-0.12, 0.12)) / 6.0
		var p := o + Vector2(cos(t) * W * 0.34, sin(t) * _top() * 0.37)
		piece(p, Vector2(rr(330, 470), rr(300, 400)), t + PI / 2.0 + rr(-0.45, 0.45), [[2], [2, 3], [1, 2]][rng.randi() % 3])
	spec["drums"].append({"c": o + Vector2(rr(-60, 60), rr(-60, 60))})


## One long block broken in two, the halves leaning apart.
static func _shape_split() -> void:
	var lean := rr(0.16, 0.34)
	for s in [-1.0, 1.0]:
		var a: float = s * lean + rr(-0.05, 0.05)
		var o := Vector2(W / 2.0 + s * W * 0.25, _top() * rr(0.48, 0.58))
		var w := W * rr(0.27, 0.32)
		var hs := [_top() * rr(0.24, 0.3), _top() * rr(0.24, 0.3), _top() * rr(0.2, 0.26)]
		var v: float = -(hs[0] + hs[1] + hs[2]) / 2.0 - 60.0
		for i in 3:
			var side := 3 if s > 0.0 else 1
			piece(at(o, a, rr(-14, 14), v + hs[i] / 2.0), Vector2(w * rr(0.86, 1.04), hs[i]), a + rr(-0.07, 0.07), [side] if i != 1 else [side, 0 if rng.randf() < 0.5 else 2])
			v += hs[i] + 60.0
	for i in 4:
		var c := Vector2(W / 2.0 + rr(-90, 90), _top() * (0.16 + 0.24 * i))
		if i % 2 == 0:
			fall(c, rr(90, 130), rr(0, PI), 1)
		else:
			blob(2, c, Vector2(220, 180), rr(0, PI))
			heap(c, Vector2(rr(70, 110), rr(40, 60)), rr(0, PI), 0.4)


## Only the corner of the building still stands, round its open yard.
static func _shape_corner() -> void:
	var a := rr(-0.2, 0.2)
	var o := Vector2(W * 0.5, _top() * 0.5)
	var x := W * 0.29
	var y := _top() * 0.33
	piece(at(o, a, -x, -y), Vector2(rr(420, 500), rr(420, 500)), a, [2] if rng.randf() < 0.5 else [1])
	piece(at(o, a, -x * 1.02, _top() * 0.02), Vector2(rr(340, 400), rr(400, 480)), a + rr(-0.06, 0.1), [1])
	piece(at(o, a, x * 0.25, -y * 1.12), Vector2(rr(430, 520), rr(330, 390)), a + rr(-0.1, 0.06), [2])
	piece(at(o, a, x * 1.12, -y * 0.9), Vector2(rr(300, 360), rr(330, 400)), a + rr(0.1, 0.35), [2, 3])
	piece(at(o, a, -x, y * 1.1), Vector2(rr(360, 430), rr(300, 360)), a - rr(0.15, 0.45), [0, 1])
	piece(at(o, a, x * 0.95, y * 0.95), Vector2(rr(360, 440), rr(340, 420)), a + rr(0.5, 0.95), [0, 3])
	blob(1, at(o, a, x * 0.35, 0), Vector2(300, 260), a, 1.0)
	fall(at(o, a, -x * 0.15, -y * 0.22), rr(120, 150), a + 0.8, 2)
	fall(at(o, a, x * 0.9, y * 0.12), rr(100, 130), a - 0.6, 1)
	for i in 3:
		tree(at(o, a, x * rr(0.1, 0.8), y * rr(-0.15, 0.5)), rr(0.8, 1.2))


## A lane of small houses, every one turned its own way.
static func _shape_houses() -> void:
	var sway := rr(130.0, 210.0) * _sg()
	var lane := [Vector2(S.x, H + 200.0), S, Vector2(W / 2.0 + sway, _top() * 0.78), Vector2(W / 2.0 - sway, _top() * 0.42), Vector2(W / 2.0 + sway * 0.6, -200.0)]
	trail(4 if not _under else 2, lane, 95.0)
	var line := curve(lane)
	for i in 7:
		var t := 0.27 + 0.105 * i
		var k := clampi(int(line.size() * t), 1, line.size() - 2)
		var d := (line[k + 1] - line[k - 1]).normalized()
		var s := 1.0 if i % 2 == 0 else -1.0
		var sz := Vector2(rr(330, 430), rr(300, 400))
		var p := line[k] + d.orthogonal() * s * (110.0 + sz.y * 0.62)
		# Local top faces away from the lane.
		var a := (d.orthogonal() * s).angle() + PI / 2.0 + rr(-0.35, 0.35)
		piece(p, sz, a, [[2], [2, 1], [2, 3], [2]][rng.randi() % 4])
		if rng.randf() < 0.6:
			var q := line[k] + d.orthogonal() * s * 95.0 + d * rr(-110, 110)
			blob(2, q, Vector2(190, 120), d.angle())
			heap(q, Vector2(rr(70, 110), rr(38, 52)), d.angle(), rr(0.3, 0.5))
	slab(line[int(line.size() * 0.5)] + Vector2(60, 40), Vector2(230, 170), rr(0, PI), 0)


## A round building round a court, broken into segments.
static func _shape_arc() -> void:
	var o := Vector2(W / 2.0, _top() * 0.53)
	var r0 := minf(W * 0.24, 400.0)
	var r1 := minf(W * 0.45, 740.0)
	var a0 := rr(0.0, TAU)
	var t := a0
	var fi := 0
	while t < a0 + TAU - 0.5:
		var w := minf(rr(0.75, 1.15), a0 + TAU - 0.25 - t)
		if w < 0.4:
			break
		var push := Vector2.from_angle(t + w / 2.0) * rr(0.0, 34.0)
		_sector(o + push, r0 * rr(0.95, 1.1), r1 * rr(0.92, 1.0), t, t + w, rng.randf() < 0.7, fi % 2)
		t += w + rr(0.22, 0.38)
		fi += 1
	blob(2, o + Vector2(rr(-120, 120), rr(-120, 120)), Vector2(240, 170), rr(0, PI))
	fall(o + Vector2.from_angle(rr(0, TAU)) * 110.0, rr(110, 140), rr(0, TAU), 2)


static func _sector(o: Vector2, r0: float, r1: float, t0: float, t1: float, walled: bool, fi: int) -> void:
	var sq := Vector2(1.0, clampf(_top() * 0.45 / r1, 0.9, 1.25))
	var n := maxi(3, int((t1 - t0) / 0.16))
	var out := PackedVector2Array()
	var arc: Array = []
	for i in n + 1:
		var q := o + Vector2.from_angle(lerpf(t0, t1, float(i) / n)) * r1 * sq
		q = Vector2(clampf(q.x, 70.0, W - 70.0), maxf(q.y, 90.0))
		arc.append(q)
		out.append(q)
	for i in range(n, -1, -1):
		out.append(o + Vector2.from_angle(lerpf(t0, t1, float(i) / n)) * r0 * sq * rr(0.92, 1.1))
	if Geometry2D.is_point_in_polygon(S, out) or S.distance_to(_near(out, S)) < 200.0:
		return
	for f in _pieces:
		if not Geometry2D.intersect_polygons(out, f).is_empty():
			return
	_pieces.append(out)
	var fl: Array = _kind[1][fi]
	spec["floors"].append({"pts": out, "tex": fl[0], "col": fl[1], "a": (t0 + t1) / 2.0})
	var mid := (t0 + t1) / 2.0
	if walled:
		var cut := 1 + rng.randi() % maxi(n - 1, 1)
		if n > 5:
			if cut > 1:
				wall(arc.slice(0, cut), 1.05)
			wall(arc.slice(mini(cut + 1, n - 1), n + 1), 1.05)
		else:
			wall(arc, 1.05)
	# One spoke still up, on one side of the segment.
	var ts := t0 if rng.randf() < 0.5 else t1
	wall([o + Vector2.from_angle(ts) * r1 * sq, o + Vector2.from_angle(ts) * lerpf(r1, r0, rr(0.4, 0.75)) * sq], 0.95)
	for i in range(1, n):
		if rng.randf() < 0.6:
			var ta := lerpf(t0, t1, (i + rr(-0.2, 0.2)) / n)
			put(str(_kind[3][rng.randi() % (_kind[3] as Array).size()]), o + Vector2.from_angle(ta) * (r1 - 62.0) * sq, ta + PI / 2.0 + rr(-0.15, 0.15))
	if rng.randf() < 0.6:
		put(str(_kind[4][0]), o + Vector2.from_angle(mid) * (r0 + r1) * 0.5 * sq, rr(0, TAU))


## A tower fell across the block and broke along its length.
static func _shape_toppled() -> void:
	var s := _sg()
	var a := rr(0.42, 0.7) * s
	var o := Vector2(W / 2.0, _top() * rr(0.5, 0.58))
	var w := rr(250.0, 300.0)
	var u := -W * 0.52
	var i := 0
	while u < W * 0.5:
		var l := rr(260.0, 360.0)
		var c := at(o, a, u + l / 2.0, rr(-22, 22))
		if i != 2 and c.x > 40.0 and c.x < W - 40.0:
			spec["slabs"].append({"c": c, "sz": Vector2(l, w * rr(0.86, 1.0)), "a": a + rr(-0.1, 0.1), "tilt": Vector2(rr(-0.12, 0.12), rr(-0.14, 0.14)), "lift": rr(0.3, 0.42), "tex": 0, "frame": true})
			heap(at(o, a, u + l / 2.0, w * 0.55 * _sg()), Vector2(rr(90, 130), rr(36, 50)), a + rr(-0.2, 0.2), 0.45)
		u += l + (rr(120.0, 150.0) if i in [1, 2, 3] else 26.0)
		i += 1
	trail(2, [at(o, a, -W * 0.6, 0), o, at(o, a, W * 0.6, 0)], 200.0)
	# What it hit, and what it came from.
	piece(Vector2(W * (0.5 - 0.24 * s), _top() * 0.86), Vector2(rr(380, 460), rr(330, 400)), a * 0.4 + rr(-0.15, 0.15), [0])
	piece(Vector2(W * (0.5 + 0.27 * s), _top() * 0.2), Vector2(rr(430, 520), rr(360, 430)), a * 0.3 + rr(-0.15, 0.15), [2])
	piece(Vector2(W * (0.5 - 0.25 * s), _top() * 0.17), Vector2(rr(380, 460), rr(330, 420)), rr(-0.4, 0.4), [2, 1])
	piece(Vector2(W * (0.5 + 0.28 * s), _top() * 0.56), Vector2(rr(280, 340), rr(280, 330)), a + rr(-0.2, 0.2), [2, 3])
	piece(Vector2(W * (0.5 + 0.28 * s), _top() * 0.93), Vector2(rr(320, 380), rr(280, 340)), rr(-0.5, 0.5), [0, 3])


## Wings stepped down a slope, each slipped a little further.
static func _shape_zigzag() -> void:
	var s := _sg()
	var n := 5
	for i in n:
		var side := s if i % 2 == 0 else -s
		var p := Vector2(W / 2.0 + side * W * 0.17, _top() * (0.12 + 0.2 * i))
		var a: float = side * rr(0.25, 0.5)
		piece(p, Vector2(W * rr(0.4, 0.5), _top() * rr(0.15, 0.18)), a, [[2], [0], [2, 1 if side < 0 else 3]][rng.randi() % 3])
		var e := p + Vector2(-side * W * 0.34, rr(-30, 60))
		blob(2, e, Vector2(200, 170), a)
		if i % 2 == 0:
			fall(e, rr(80, 110), a, 1)
		else:
			heap(e, Vector2(rr(80, 120), rr(45, 60)), a + PI / 2.0, 0.5)


## A great hall: the shell is up, the roof is on the floor.
static func _shape_hall() -> void:
	var o := Vector2(W / 2.0, _top() * 0.48)
	var n := [6, 7, 8][rng.randi() % 3] as int
	var a0 := rr(0, TAU)
	var rad := Vector2(W * 0.42, _top() * 0.41)
	var cs: Array = []
	for i in n:
		cs.append(o + Vector2.from_angle(a0 + TAU * i / n) * rad * rr(0.9, 1.04))
	var out := PackedVector2Array()
	for i in n:
		out.append(cs[i])
		out.append((cs[i] as Vector2).lerp(cs[(i + 1) % n], 0.5) + (o - cs[i]).normalized() * (rr(20, 90) if i % 3 == 1 else 0.0))
	# Whatever stands at the start was there first.
	for f in _pieces:
		var cut := Geometry2D.clip_polygons(out, Geometry2D.offset_polygon(f, 40.0)[0])
		for q in cut:
			if q.size() > 2 and Geometry2D.is_point_in_polygon(o, q):
				out = q
	_pieces.append(out)
	var fl: Array = _kind[1][0]
	spec["floors"].append({"pts": out, "tex": fl[0], "col": fl[1], "a": a0})
	for i in n:
		if i % 3 == 1:
			continue
		var p: Vector2 = cs[i]
		var q: Vector2 = cs[(i + 1) % n]
		var m := rr(0.35, 0.65)
		var h := 80.0 / p.distance_to(q)
		wall([p.lerp(q, 0.03), p.lerp(q, m - h)], 1.15)
		wall([p.lerp(q, m + h), p.lerp(q, 0.97)], 1.15)
		for t in [0.2, 0.8]:
			var c := p.lerp(q, t)
			var inw := (o - c).normalized()
			put(str(_kind[3][rng.randi() % (_kind[3] as Array).size()]), c + inw * 62.0, inw.angle() - PI / 2.0)
	# Columns in a ring, some snapped; roof beams across them.
	for i in 9:
		var c := o + Vector2.from_angle(a0 + TAU * i / 9.0) * rad * 0.62
		if clear_at(c, 40.0):
			spec["blocks"].append({"c": c, "r": 26.0, "h": rr(0.35, 1.5)})
	for i in 5:
		var c := o + Vector2(rr(-0.5, 0.5) * rad.x, rr(-0.55, 0.55) * rad.y)
		var b := rr(0, PI)
		spec["beams"].append({"c": c, "l": rr(260, 420), "a": b})
	fall(o + Vector2(rr(-90, 90), -rad.y * 0.3), rr(150, 190), rr(0, PI), 2)
	fall(o + Vector2(rr(-110, 110), rad.y * 0.3), rr(110, 150), rr(0, PI), 2)
	for i in 12:
		spill(o + Vector2(rr(-0.9, 0.9) * rad.x, rr(-0.9, 0.9) * rad.y), Vector2(rr(120, 200), rr(80, 130)), rr(0, PI))


# --- What it stands on ------------------------------------------------------------------

static func tree(p: Vector2, sc: float) -> void:
	if not _under and clear_at(p, 70.0 * sc, false) and not _on_floor(p):
		spec["trees"].append({"p": p, "s": sc})


static func _on_floor(p: Vector2) -> bool:
	for f in _pieces:
		if Geometry2D.is_point_in_polygon(p, f):
			return true
	return false


const PAINTS := ["6e3a32", "8d9296", "3f5870", "a08c5a", "57524a", "9a9c98", "4c5a48", "2e3438"]


static func car(p: Vector2, yaw: float, kind := "car") -> void:
	var box := Vector2(255, 106) if kind == "car" else Vector2(420, 112)
	if not clear_at(p, box.x * 0.5 - 20.0, true):
		return
	spec["cars"].append({"p": p, "yaw": yaw, "kind": kind, "box": box, "col": PAINTS[rng.randi() % PAINTS.size()] if kind == "car" else ["b08a34", "4e7484", "8c4038"][rng.randi() % 3], "burnt": rng.randf() < 0.3})


static func _site(id: String) -> void:
	match id:
		"road":
			# A road in front that bends up one side.
			var s := _sg()
			var y := S.y + rr(40, 110)
			var road := [Vector2(W / 2.0 - s * (W / 2.0 + 700), y + rr(-120, 180)), Vector2(W / 2.0 - s * 200, y + rr(-20, 40)), Vector2(W / 2.0 + s * W * 0.36, y - 160), Vector2(W / 2.0 + s * (W * 0.52), y - 700), Vector2(W / 2.0 + s * (W * 0.6), -700)]
			trail(0, road, 170.0)
			spec["lines"].append({"pts": curve(road), "dash": true})
			var l := curve(road)
			for t in [0.3, 0.42, 0.56, 0.66, 0.78]:
				var k := clampi(int(l.size() * t), 1, l.size() - 2)
				var d := (l[k + 1] - l[k - 1]).normalized()
				car(l[k] + d.orthogonal() * rr(50, 110) * _sg(), d.angle() + rr(-0.35, 0.35), "bus" if rng.randf() < 0.2 else "car")
			for t in [0.36, 0.5, 0.62]:
				var k := clampi(int(l.size() * t), 1, l.size() - 2)
				var d := (l[k + 1] - l[k - 1]).normalized()
				put("lamp", l[k] - d.orthogonal() * 200.0, 0.0)
		"park":
			for i in 16:
				blob(1, Vector2(rr(-300, W + 300), rr(-300, H + 300)), Vector2(rr(380, 560), rr(300, 420)), rr(0, PI), 1.0)
			var path := [Vector2(S.x + rr(-300, 300), H + 300), S + Vector2(0, 60), Vector2(W * rr(0.3, 0.7), _top() * 0.7), Vector2(W * rr(0.25, 0.75), _top() * 0.3), Vector2(W * rr(0.3, 0.7), -300)]
			trail(4, path, 80.0)
			for i in 26:
				tree(Vector2(rr(40, W - 40), rr(40, H - 60)), rr(0.8, 1.4))
			for i in 6:
				put("planter", Vector2(rr(120, W - 120), rr(200, H - 150)), rr(0, PI))
		"lot":
			for i in 7:
				blob(0, Vector2(rr(0, W), rr(0, H)), Vector2(620, 480), rr(0, PI), 1.0)
			blob(0, S, Vector2(800, 460))
			# Rows of bays at an angle, some still parked in.
			var a := rr(0.15, 0.5) * _sg()
			for row in [S + Vector2(0, 250), S + Vector2(-W * 0.36, -330), S + Vector2(W * 0.36, -330), Vector2(W / 2.0, 170), Vector2(W * rr(0.3, 0.7), _top() * 0.5)]:
				for i in range(-5, 6):
					var p := at(row, a, i * 128.0, 0)
					if p.x < 20.0 or p.x > W - 20.0 or _on_floor(p) or _on_floor(at(p, a, 0, -130)) or _on_floor(at(p, a, 0, 130)):
						continue
					spec["lines"].append({"pts": PackedVector2Array([at(p, a, 0, -125), at(p, a, 0, 125)]), "dash": false})
					if rng.randf() < 0.34:
						car(at(p, a, 64, 0), a + PI / 2.0 + rr(-0.12, 0.12))
			for i in 4:
				blob(1, Vector2(rr(0, W), rr(0, H)), Vector2(130, 90), rr(0, PI), 0.8)
		"square":
			for i in 7:
				blob(4, Vector2(rr(0, W), rr(0, H)), Vector2(640, 520), rr(0, PI), 1.0)
			blob(4, S, Vector2(900, 520))
			for i in 5:
				blob(1, Vector2(rr(0, W), rr(0, H)), Vector2(rr(110, 190), rr(90, 150)), rr(0, PI), 0.9)
			for t in 12:
				var th := TAU * t / 12.0
				tree(Vector2(W / 2.0 + cos(th) * W * 0.46, H * 0.5 + sin(th) * H * 0.47), rr(0.8, 1.1))
			# Beside the start if there is room, or else anywhere clear.
			for i in 14:
				var fp := S + Vector2(rr(330, 420) * _sg(), rr(90, 170)) if i < 4 else Vector2(rr(160, W - 160), rr(200, H - 200))
				if clear_at(fp, 96.0, true):
					spec["blocks"].append({"c": fp, "r": 92.0, "h": 0.3, "fountain": true})
					break
			for i in 8:
				put("planter", Vector2(rr(120, W - 120), rr(150, H - 130)), rr(0, PI))
			for i in 4:
				put("lamp", Vector2(rr(120, W - 120), rr(150, H - 130)), 0.0)
		"yard":
			for i in 6:
				blob(2, Vector2(rr(0, W), rr(0, H)), Vector2(rr(200, 330), rr(140, 240)), rr(0, PI), 0.8)
			trail(0, [Vector2(-300, S.y + rr(60, 220)), S + Vector2(0, 90), Vector2(W + 300, S.y + rr(-200, 160))], 120.0, 0.62)
			for i in 3:
				car(Vector2(rr(180, W - 180), rr(300, H - 160)), rr(0, PI), "box")
			for i in 14:
				put(["tyre", "tank", "crate", "rim", "barrier"][rng.randi() % 5], Vector2(rr(100, W - 100), rr(150, H - 100)), rr(0, TAU))
			for i in 5:
				spec["beams"].append({"c": Vector2(rr(150, W - 150), rr(200, S.y - 330)), "l": rr(160, 260), "a": rr(0, PI)})
		"under":
			for i in 8:
				blob(2, Vector2(rr(0, W), rr(0, H)), Vector2(rr(200, 330), rr(140, 240)), rr(0, PI), 0.7)
			for i in 10:
				var c := Vector2(rr(150, W - 150), rr(180, S.y - 260))
				if clear_at(c, 60.0):
					spec["blocks"].append({"c": c, "r": 30.0, "h": rr(0.9, 1.5)})
			for i in 8:
				put(["tank", "crate", "trashcan", "pcrate"][rng.randi() % 4], Vector2(rr(100, W - 100), rr(150, H - 100)), rr(0, TAU))


## The edge of the block: ruins, trees and bits of wall, never a straight
## line. Below ground the rock closes in instead.
static func _rim() -> void:
	var rim: Array = []
	var y := -40.0
	while y < H + 60.0:
		rim.append([Vector2(-20, y), PI / 2.0])
		rim.append([Vector2(W + 20, y + 70), PI / 2.0])
		y += rr(150, 230) if not _under else rr(105, 140)
	var x := 0.0
	while x < W:
		rim.append([Vector2(x, -20), 0.0])
		if _under:
			rim.append([Vector2(x, H + 10), 0.0])
		x += rr(150, 230) if not _under else rr(105, 140)
	for r in rim:
		var p: Vector2 = r[0] + Vector2(rr(-40, 40), rr(-40, 40))
		var k := rng.randf()
		if _under:
			spec["heaps"].append({"c": p, "r": Vector2(rr(120, 190), rr(80, 130)), "a": float(r[1]) + rr(-0.4, 0.4), "h": rr(0.8, 1.3), "block": true})
		elif k < 0.45:
			var sc := rr(0.9, 1.5)
			if clear_at(p, 75.0 * sc):
				spec["trees"].append({"p": p, "s": sc})
		elif k < 0.8:
			if not _on_road(p):
				heap(p, Vector2(rr(70, 150), rr(40, 80)), float(r[1]) + rr(-0.6, 0.6), rr(0.25, 0.6))
		elif not _on_road(p):
			var d := Vector2.from_angle(float(r[1]) + rr(-0.4, 0.4)) * 80.0
			if clear_at(p, 90.0):
				wall([p - d, p, p + d], 0.8)


static func _on_road(p: Vector2) -> bool:
	for q in spec["paint"]:
		if q[0] == 0 and q[1] is PackedVector2Array:
			for k in (q[1] as PackedVector2Array):
				if k.distance_to(p) < float(q[2]) + 60.0:
					return true
	return false


## Jersey barriers beside the camp, and small things lying in corners.
static func _clutter() -> void:
	for s in [-1.0, 1.0]:
		put("barrier", S + Vector2(s * rr(200, 240), rr(-90, 160)), PI / 2.0 + rr(-0.5, 0.5))
	# Oil drums people burned things in: by the camp and at the turns inside.
	# They are lit at night.
	spec["drums"].append({"c": S + Vector2(rr(150, 190) * _sg(), rr(-150, -110))})
	for i in 160:
		if spec["drums"].size() >= 6:
			break
		var p := Vector2(rr(160, W - 160), rr(170, S.y - 330))
		var near := false
		for d in spec["drums"]:
			near = near or p.distance_to(d["c"]) < 430.0
		if not near and clear_at(p, 34.0):
			spec["drums"].append({"c": p})
	var put_n := 0
	for i in 200:
		if put_n >= 34:
			break
		var p := Vector2(rr(70, W - 70), rr(70, H - 70))
		var m: String = str(_kind[4][rng.randi() % (_kind[4] as Array).size()]) if rng.randf() < 0.6 else ["trashbag", "tyre", "pcrate"][rng.randi() % 3]
		# Beside something, not out in the open.
		if clear_at(p, 90.0):
			continue
		if put(m, p, rr(0, TAU)):
			put_n += 1


static func _mx(p: Vector2) -> Vector2:
	return Vector2(W - p.x, p.y)


static func _mirror() -> void:
	S = _mx(S)
	spec["start"] = S
	for k in ["walls", "floors", "lines"]:
		for d in spec[k]:
			var pts := PackedVector2Array()
			for q in (d["pts"] as PackedVector2Array):
				pts.append(_mx(q))
			d["pts"] = pts
			if d.has("a"):
				d["a"] = -d["a"]
	for k in ["heaps", "slabs", "beams", "blocks", "drums", "spills"]:
		for d in spec[k]:
			d["c"] = _mx(d["c"])
			if d.has("a"):
				d["a"] = -d["a"]
	for k in ["props", "cars", "trees"]:
		for d in spec[k]:
			d["p"] = _mx(d["p"])
			if d.has("yaw"):
				# Backs stay to the wall: turning about the up axis mirrors as PI - yaw.
				d["yaw"] = -d["yaw"] if k == "props" else PI - d["yaw"]
	for q in spec["paint"]:
		if q[1] is PackedVector2Array:
			var pts := PackedVector2Array()
			for p in (q[1] as PackedVector2Array):
				pts.append(_mx(p))
			q[1] = pts
		else:
			q[1] = _mx(q[1])
			q[3] = -q[3]


# --- Into FloorMap ---------------------------------------------------------------------

## Fills FloorMap in and returns how much of the floor can be walked on.
static func _apply(stage: int) -> float:
	var F := FloorMap
	S = spec["start"]
	F.current = 0
	F.SIZE = spec["size"]
	F.CARD = str(spec["card"]["kind"])
	F.LOOK = ""
	F.REAL = false
	F.NAME = _kind_name(stage)
	F.FRONT = "under" if _under else "works"
	F.ROOMS.clear()
	F.ROOM_NAMES.clear()
	F.FLOORS.clear()
	F.DOORS.clear()
	F.PARENTS.clear()
	F.ROOM_WEIGHTS.clear()
	F.FURNITURE = []
	F.SOLIDS.clear()
	F.POLYS = []
	F._poly_grown.clear()
	F.DECALS = []
	F.RUBBLE.clear()
	F.BREACHES = []
	F.OUTDOOR = []
	F.YARD = Rect2()
	F._clear_hazard()
	F.START_SPOT = S
	F.ENTRANCE = S + Vector2(0, -170)
	var sz: Vector2 = spec["size"]
	# Zones: the start, then a coarse grid of the rest.
	var top := S.y - 240.0
	var zones: Array[Rect2] = [Rect2(0, top, sz.x, sz.y - top)]
	for y in 5:
		for x in 3:
			zones.append(Rect2(x * sz.x / 3.0, y * top / 5.0, sz.x / 3.0, top / 5.0))
	for i in zones.size():
		F.ROOMS.append(zones[i])
		F.ROOM_NAMES.append(F.NAME)
		F.FLOORS.append("concrete")
		F.DOORS.append(Vector2(-1, -1))
		F.PARENTS.append(-1)
		F.ROOM_WEIGHTS.append(0 if i == 0 else 3)
	var segs: Array[PackedVector2Array] = []
	for w in spec["walls"]:
		var p: PackedVector2Array = w["pts"]
		for i in p.size() - 1:
			segs.append(PackedVector2Array([p[i], p[i + 1]]))
	for c in spec["cars"]:
		if c["kind"] != "car":
			var q := _box(c["p"], c["box"], c["yaw"])
			for i in 4:
				segs.append(PackedVector2Array([q[i], q[(i + 1) % 4]]))
	F._wall_cache = segs
	F._path_cache.clear()
	var open := _build_grid(segs)
	# The boss waits at the far end, where there is room for it.
	var best := -1e9
	for y in range(3, F._rows - 3):
		for x in range(3, F._cols - 3):
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) * F.CELL
			if p.y > sz.y * 0.4:
				break
			var room := true
			for d in [Vector2i(0, 0), Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]:
				if not F._cell_free(Vector2i(x, y) + d):
					room = false
					break
			var score := -absf(p.y - sz.y * 0.16) - absf(p.x - sz.x / 2.0) * 0.4
			if room and score > best:
				best = score
				F.BOSS_SPAWN = p
	if best < -1e8:
		F.BOSS_SPAWN = F._nearest_free(Vector2(sz.x / 2.0, sz.y * 0.2))
		open *= 0.5
	F.BOSS_ROOM = F.room_of(F.BOSS_SPAWN)
	for i in range(1, F.ROOMS.size()):
		if not F._room_reachable(i):
			F.ROOM_WEIGHTS[i] = 0
			open -= 0.03
	return open


static func _kind_name(stage: int) -> String:
	var n: String = KINDS[spec["card"]["kind"]][0]
	return BELOW % [n, FloorMap.basement(stage)] if _under else n


static func _box(c: Vector2, sz: Vector2, a: float) -> Array:
	return [c + Vector2(-sz.x, -sz.y).rotated(a) / 2, c + Vector2(sz.x, -sz.y).rotated(a) / 2, c + Vector2(sz.x, sz.y).rotated(a) / 2, c + Vector2(-sz.x, sz.y).rotated(a) / 2]


## Marks the cells whose centre satisfies `hit` within a box round c.
static func _stamp(buf: PackedByteArray, c: Vector2, reach: float, hit: Callable) -> void:
	var F := FloorMap
	var x0 := maxi(int((c.x - reach) / F.CELL), 0)
	var x1 := mini(int((c.x + reach) / F.CELL) + 1, F._cols)
	var y0 := maxi(int((c.y - reach) / F.CELL), 0)
	var y1 := mini(int((c.y + reach) / F.CELL) + 1, F._rows)
	for y in range(y0, y1):
		for x in range(x0, x1):
			var i := y * F._cols + x
			if buf[i] == 1 and hit.call((Vector2(x, y) + Vector2(0.5, 0.5)) * F.CELL):
				buf[i] = 0


static func _build_grid(segs: Array[PackedVector2Array]) -> float:
	var F := FloorMap
	var sz: Vector2 = spec["size"]
	F._cols = ceili(sz.x / F.CELL)
	F._rows = ceili(sz.y / F.CELL)
	F._grid = AStarGrid2D.new()
	F._grid.region = Rect2i(0, 0, F._cols, F._rows)
	F._grid.cell_size = Vector2(F.CELL, F.CELL)
	F._grid.offset = Vector2(F.CELL / 2.0, F.CELL / 2.0)
	F._grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	F._grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	F._grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	F._grid.update()
	var free := PackedByteArray()
	free.resize(F._cols * F._rows)
	for y in range(3, F._rows - 3):
		for x in range(3, F._cols - 3):
			free[y * F._cols + x] = 1
	for s in segs:
		_stamp(free, (s[0] + s[1]) / 2.0, s[0].distance_to(s[1]) / 2.0 + 30.0, func(p: Vector2) -> bool: return p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) < 28.0 * 28.0)
	for h in spec["heaps"]:
		if h["block"]:
			var r: Vector2 = h["r"] * 0.8 + Vector2(16, 16)
			_stamp(free, h["c"], maxf(r.x, r.y), func(p: Vector2) -> bool: return ((p - h["c"]).rotated(-h["a"]) / r).length_squared() < 1.0)
	for h in spec["slabs"]:
		_stamp_box(free, h["c"], h["sz"], h["a"], 14.0)
	for h in spec["cars"]:
		_stamp_box(free, h["p"], h["box"], h["yaw"], 15.0)
	for h in spec["blocks"]:
		_stamp(free, h["c"], h["r"] + 16.0, func(p: Vector2) -> bool: return p.distance_to(h["c"]) < h["r"] + 16.0)
	for h in spec["drums"]:
		_stamp(free, h["c"], 34.0, func(p: Vector2) -> bool: return p.distance_to(h["c"]) < 34.0)
	for h in spec["props"]:
		if h["b"] > 0.0:
			_stamp(free, h["p"], h["b"] + 13.0, func(p: Vector2) -> bool: return p.distance_to(h["p"]) < h["b"] + 13.0)
	for h in spec["trees"]:
		# Nobody walks under the leaves, where they could not be seen.
		var r: float = 100.0 * h["s"]
		_stamp(free, h["p"], r, func(p: Vector2) -> bool: return p.distance_to(h["p"]) < r)
	F._free = free
	# Keep only what can be reached from the start.
	var seen := PackedByteArray()
	seen.resize(free.size())
	var s0 := F._cell(S)
	var todo: Array[Vector2i] = [s0]
	seen[s0.y * F._cols + s0.x] = 1
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if F._cell_free(n) and seen[n.y * F._cols + n.x] == 0:
				seen[n.y * F._cols + n.x] = 1
				todo.append(n)
	F.pocket_cells = 0
	var open := 0
	for i in free.size():
		if free[i] == 1 and seen[i] == 0:
			F.pocket_cells += 1
		if seen[i] == 0:
			free[i] = 0
			F._grid.set_point_solid(Vector2i(i % F._cols, i / F._cols), true)
		else:
			open += 1
	F._free = free
	return float(open) / free.size()


static func _stamp_box(buf: PackedByteArray, c: Vector2, sz: Vector2, a: float, pad: float) -> void:
	var half := sz / 2.0 + Vector2(pad, pad)
	_stamp(buf, c, half.length(), func(p: Vector2) -> bool:
		var q := (p - c).rotated(-a).abs()
		return q.x < half.x and q.y < half.y)


# --- Zone themes ----------------------------------------------------------------------------

## Puddles and burning patches on open ground (both round here).
static func place_hazard(name: String, r: RandomNumberGenerator, growth: float) -> void:
	var F := FloorMap
	if name == "flood":
		for i in 40:
			if F.WATER.size() >= 7:
				break
			var p := Vector2(r.randf_range(150, F.SIZE.x - 150), r.randf_range(150, S.y - 420.0))
			var h := Vector2(r.randf_range(130, 230), r.randf_range(100, 180))
			if p.distance_to(S) < 500.0 or p.distance_to(F.BOSS_SPAWN) < h.length() + 20.0:
				continue
			F.WATER.append(Rect2(p - h, h * 2.0))
	elif name == "fire":
		var want := 4 + int(6.0 * growth)
		for i in want * 12:
			if F.FIRES.size() >= want:
				break
			var p := Vector2(r.randf_range(120, F.SIZE.x - 120), r.randf_range(150, S.y - 330.0))
			var k := r.randf_range(40, 65)
			var ok := F._cell_free(F._cell(p)) and p.distance_to(F.BOSS_SPAWN) > 260.0 and p.distance_to(S) > 360.0
			for f in F.FIRES:
				if f.get_center().distance_to(p) < 240.0:
					ok = false
			if ok:
				F.FIRES.append(Rect2(p - Vector2(k, k), Vector2(k, k) * 2.0))


static func in_round(r: Rect2, p: Vector2) -> bool:
	return ((p - r.get_center()) / (r.size / 2.0)).length_squared() < 1.0

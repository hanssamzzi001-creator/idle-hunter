class_name MapDecor
extends RefCounted
## Breaks up the boxy floors so buildings don't all look the same.
## Three parts, each can be switched on or off (style letters):
##  A  shape: L-shaped rooms (a corner filled in with wall), pillars in
##     big rooms, half walls that split a room into nooks.
##  B  ruin: collapsed walls between neighbouring rooms (loops and short
##     cuts), rubble heaps, knocked-over furniture, stains and blood.
##  C  landmark: each building gets its own centre piece and floor
##     markings (sofa corner, reception desk, painted aisles and
##     containers, nurse station and guide lines, lockers and desk rows).
## Runs inside FloorMap._apply before the walls are built. The entrance
## room (camp) and the yard are never touched; doors, the start and the
## boss spot keep a clear margin; anything that cuts a room off is taken
## back out.

static var style := "ABC"
static var _before: Array[int] = []
## Openings that belong to the floor plan (kept when decor is undone).
static var _links := 0
static var _base := [0, 0]
static var _boss_before := true

const DOOR_CLEAR := 95.0


static func decorate(theme: int, seed_value: int) -> void:
	# FloorMap._apply set the layout's own pieces; decor comes on top.
	_base = [FloorMap.SOLIDS.size(), FloorMap.POLYS.size()]
	_links = FloorMap.BREACHES.size()
	# Hand-made layouts share their furniture list with the layout table.
	FloorMap.FURNITURE = FloorMap.FURNITURE.duplicate(true)
	if style == "":
		return
	# Rooms already cut off by furniture (generated floors fix those
	# afterwards) don't count against the decor.
	_before.clear()
	for i in FloorMap.ROOMS.size():
		if not FloorMap._room_reachable(i):
			_before.append(i)
	_boss_before = FloorMap.is_free(FloorMap.BOSS_SPAWN)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if FloorMap.REAL:
		# A real plan keeps its rooms: only a few collapsed walls and debris.
		if "B" in style:
			_breaches(rng, false, 0.5)
			_ruin(rng)
		_settle()
		return
	if "B" in style:
		_breaches(rng)
	if "A" in style:
		_breaches(rng, true)
		_shapes(rng)
	if "C" in style:
		_landmarks(theme, rng)
	if "B" in style:
		_ruin(rng)
	_settle()


# --- Shared helpers -------------------------------------------------------------

## Points in or around a room that must stay clear: its doors, its
## children's doors, breaches, the start and the boss.
static func _keep(room: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if room != FloorMap.HALL:
		out.append(FloorMap.DOORS[room])
	for j in FloorMap.ROOMS.size():
		if j != FloorMap.HALL and FloorMap.PARENTS[j] == room:
			out.append(FloorMap.DOORS[j])
	for b in FloorMap.BREACHES:
		var along := Vector2(0, 1) if b[1] else Vector2(1, 0)
		var n := int(float(b[2]) / 60.0)
		for k in range(-n / 2, n / 2 + 1):
			out.append(b[0] + along * 60.0 * k)
	out.append(FloorMap.START_SPOT)
	out.append(FloorMap.BOSS_SPAWN)
	if FloorMap.ENTRANCE != Vector2.INF:
		out.append(FloorMap.ENTRANCE)
	# The way in stays open: a lane up the hall from the entrance room's door.
	if room == FloorMap.HALL:
		var d: Vector2 = FloorMap.DOORS[FloorMap.START]
		for k in 5:
			out.append(d + Vector2(0, -60.0 - 80.0 * k))
	return out


static func _clear_of(r: Rect2, keep: Array[Vector2], margin: float) -> bool:
	for p in keep:
		if r.grow(margin).has_point(p):
			return false
	return true


static func _hits_furniture(r: Rect2, margin: float) -> bool:
	for f in FloorMap.FURNITURE:
		if float(f[2]) >= 0.05 and (f[1] as Rect2).grow(margin).intersects(r):
			return true
	return false


static func _hits_solid(r: Rect2, margin: float) -> bool:
	for s in FloorMap.SOLIDS:
		if s.grow(margin).intersects(r):
			return true
	for pl in FloorMap.POLYS:
		if _poly_box(pl[0]).grow(margin).intersects(r):
			return true
	return false


## A free spot for a w x h piece in a room (or Rect2() if none).
static func _find_spot(room: int, size: Vector2, rng: RandomNumberGenerator, margin := 40.0, area := Rect2()) -> Rect2:
	var r: Rect2 = FloorMap.ROOMS[room].grow(-30.0)
	if area.has_area():
		r = r.intersection(area)
	if r.size.x < size.x or r.size.y < size.y:
		return Rect2()
	var keep := _keep(room)
	for i in 30:
		var p := Vector2(rng.randf_range(r.position.x, r.end.x - size.x), rng.randf_range(r.position.y, r.end.y - size.y))
		var c := Rect2(p.snapped(Vector2(10, 10)), size)
		if r.encloses(c) and _clear_of(c, keep, DOOR_CLEAR) and not _hits_furniture(c, margin) and not _hits_solid(c, margin):
			return c
	return Rect2()


static func _shuffled(a: Array, rng: RandomNumberGenerator) -> Array:
	var out := a.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


static func _decor_rooms() -> Array[int]:
	var out: Array[int] = []
	for i in FloorMap.ROOMS.size():
		if i != FloorMap.START:
			out.append(i)
	return out


# --- A: room shapes -------------------------------------------------------------

static func _shapes(rng: RandomNumberGenerator) -> void:
	for i in _decor_rooms():
		var r: Rect2 = FloorMap.ROOMS[i]
		var keep := _keep(i)
		# Room outline: rounded corners, a round end, cut corners or an L.
		if r.size.x >= 240.0 and r.size.y >= 240.0 and rng.randf() < (0.6 if i == FloorMap.HALL else 0.9):
			match rng.randi() % 5:
				0, 1:
					_round_corners(i, r, keep, rng)
				2:
					if not _apse(i, r, keep, rng):
						_round_corners(i, r, keep, rng)
				3:
					_cut_corners(i, r, keep, rng)
				_:
					_notch(r, keep, rng)
		# Half wall from a long side: splits the room into two nooks.
		var long_x := r.size.x >= r.size.y
		var longside := maxf(r.size.x, r.size.y)
		var shortside := minf(r.size.x, r.size.y)
		if longside >= 400.0 and shortside >= 220.0 and rng.randf() < 0.55:
			for attempt in 4:
				var along := snappedf(rng.randf_range(0.33, 0.67) * longside, 10.0)
				var reach := snappedf(shortside * rng.randf_range(0.32, 0.5), 10.0)
				var from_far := rng.randf() < 0.5
				var s: Rect2
				if long_x:
					s = Rect2(r.position.x + along - 8.0, (r.end.y - reach) if from_far else r.position.y, 16.0, reach)
				else:
					s = Rect2((r.end.x - reach) if from_far else r.position.x, r.position.y + along - 8.0, reach, 16.0)
				if _clear_of(s, keep, DOOR_CLEAR + 20.0) and not _hits_furniture(s, 40.0) and not _hits_solid(s, 120.0):
					FloorMap.SOLIDS.append(s)
					break
		# Pillars in big open rooms.
		if r.size.x >= 520.0 and r.size.y >= 520.0:
			var step := 250.0
			var y := r.position.y + 170.0
			while y < r.end.y - 150.0:
				var x := r.position.x + 170.0
				while x < r.end.x - 150.0:
					var p := Rect2(x - 18.0, y - 18.0, 36.0, 36.0)
					if rng.randf() < 0.75 and _clear_of(p, keep, 110.0) and not _hits_furniture(p, 45.0) and not _hits_solid(p, 70.0):
						FloorMap.POLYS.append([_circle(Vector2(x, y), 20.0, 14), 3.0, i])
					x += step
				y += step


## Corner shapes. Each is a wall block filling a room corner: the
## quarter between the corner and an arc (rounded), a triangle (cut), or
## a rectangle (L-shaped room).
static func _corner_box(r: Rect2, k: int, size: Vector2) -> Rect2:
	var x := r.position.x if k % 2 == 0 else r.end.x - size.x
	var y := r.position.y if k < 2 else r.end.y - size.y
	return Rect2(x, y, size.x, size.y)


static func _corner_of(r: Rect2, k: int) -> Vector2:
	return Vector2(r.position.x if k % 2 == 0 else r.end.x, r.position.y if k < 2 else r.end.y)


## Quarter-round filler: corner c, radius rad, pointing into the room
## along (sx, sy).
static func _fillet(c: Vector2, rad: float, sx: float, sy: float) -> PackedVector2Array:
	var pts := PackedVector2Array([c, c + Vector2(sx * rad, 0)])
	var centre := c + Vector2(sx * rad, sy * rad)
	var a0 := atan2(-sy, 0.0)
	var a1 := atan2(0.0, -sx)
	var d := wrapf(a1 - a0, -PI, PI)
	for j in range(1, 8):
		var a := a0 + d * j / 8.0
		pts.append(centre + Vector2(cos(a), sin(a)) * rad)
	pts.append(c + Vector2(0, sy * rad))
	return pts


static func _round_corners(i: int, r: Rect2, keep: Array[Vector2], rng: RandomNumberGenerator) -> void:
	var rad0 := snappedf(clampf(minf(r.size.x, r.size.y) * rng.randf_range(0.22, 0.38), 70.0, 220.0), 10.0)
	for k in 4:
		# Smaller where furniture stands in the corner.
		for rad in [rad0, snappedf(rad0 * 0.6, 10.0), 50.0]:
			if not _clear_of(_corner_box(r, k, Vector2(rad, rad)), keep, DOOR_CLEAR):
				continue
			var pts := _fillet(_corner_of(r, k), rad, 1.0 if k % 2 == 0 else -1.0, 1.0 if k < 2 else -1.0)
			if not _poly_hits_furniture(pts):
				FloorMap.POLYS.append([pts, 3.0, i])
				break


static func _cut_corners(i: int, r: Rect2, keep: Array[Vector2], rng: RandomNumberGenerator) -> void:
	var cut := snappedf(clampf(minf(r.size.x, r.size.y) * rng.randf_range(0.2, 0.32), 60.0, 180.0), 10.0)
	for k in 4:
		if rng.randf() < 0.3 or not _clear_of(_corner_box(r, k, Vector2(cut, cut)), keep, DOOR_CLEAR):
			continue
		var c := _corner_of(r, k)
		var sx := 1.0 if k % 2 == 0 else -1.0
		var sy := 1.0 if k < 2 else -1.0
		var tri := PackedVector2Array([c, c + Vector2(sx * cut, 0), c + Vector2(0, sy * cut)])
		if not _poly_hits_furniture(tri):
			FloorMap.POLYS.append([tri, 3.0, i])


## One end of the room becomes a half circle (two big rounded corners).
static func _apse(i: int, r: Rect2, keep: Array[Vector2], rng: RandomNumberGenerator) -> bool:
	var ends := _shuffled([0, 1, 2, 3], rng)  # 0 top, 1 bottom, 2 left, 3 right
	for e in ends:
		var across := r.size.x if e < 2 else r.size.y
		var along := r.size.y if e < 2 else r.size.x
		if across > 520.0 or along < across * 0.75:
			continue
		var rad := across / 2.0
		var ks: Array = [[0, 1], [2, 3], [0, 2], [1, 3]][e]
		var ok := true
		for k in ks:
			if not _clear_of(_corner_box(r, k, Vector2(rad, rad)), keep, DOOR_CLEAR - 20.0):
				ok = false
			elif _poly_hits_furniture(_fillet(_corner_of(r, k), rad, 1.0 if k % 2 == 0 else -1.0, 1.0 if k < 2 else -1.0)):
				ok = false
		if not ok:
			continue
		for k in ks:
			FloorMap.POLYS.append([_fillet(_corner_of(r, k), rad, 1.0 if k % 2 == 0 else -1.0, 1.0 if k < 2 else -1.0), 3.0, i])
		return true
	return false


static func _notch(r: Rect2, keep: Array[Vector2], rng: RandomNumberGenerator) -> void:
	for k in _shuffled([0, 1, 2, 3], rng):
		var w := snappedf(clampf(r.size.x * rng.randf_range(0.3, 0.48), 90.0, 300.0), 10.0)
		var h := snappedf(clampf(r.size.y * rng.randf_range(0.3, 0.48), 90.0, 300.0), 10.0)
		var n := _corner_box(r, k, Vector2(w, h))
		if _clear_of(n, keep, DOOR_CLEAR + 10.0) and not _hits_furniture(n, 10.0):
			FloorMap.SOLIDS.append(n)
			return


## True when a shaped block would overlap any furniture (exact shape).
static func _poly_hits_furniture(pts: PackedVector2Array, pad := 8.0) -> bool:
	var bb := _poly_box(pts).grow(pad)
	for f in FloorMap.FURNITURE:
		var fr: Rect2 = (f[1] as Rect2).grow(pad)
		if not fr.intersects(bb):
			continue
		var rp := PackedVector2Array([fr.position, Vector2(fr.end.x, fr.position.y), fr.end, Vector2(fr.position.x, fr.end.y)])
		if not Geometry2D.intersect_polygons(pts, rp).is_empty():
			return true
	return false


static func _circle(c: Vector2, rad: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for j in n:
		var a := TAU * j / n
		pts.append(c + Vector2(cos(a), sin(a)) * rad)
	return pts


static func _poly_box(pts: PackedVector2Array) -> Rect2:
	var bb := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		bb = bb.expand(q)
	return bb


# --- B: ruins ---------------------------------------------------------------------

## Collapsed stretches of wall between rooms that share a wall but no door.
static func _breaches(rng: RandomNumberGenerator, wide := false, share := 1.0) -> void:
	var rooms := FloorMap.ROOMS
	var want := FloorMap.BREACHES.size() + maxi(1, int(rooms.size() / (5 if wide else 4) * share))
	var pairs: Array = []
	for i in rooms.size():
		for j in range(i + 1, rooms.size()):
			if i == FloorMap.START or j == FloorMap.START:
				continue
			if FloorMap.PARENTS[i] == j or FloorMap.PARENTS[j] == i:
				continue
			var a: Rect2 = rooms[i]
			var b: Rect2 = rooms[j]
			# Vertical shared wall.
			for xs in [[a.end.x, b.position.x], [b.end.x, a.position.x]]:
				if is_equal_approx(xs[0], xs[1]):
					var y0 := maxf(a.position.y, b.position.y)
					var y1 := minf(a.end.y, b.end.y)
					if y1 - y0 >= 200.0:
						pairs.append([true, xs[0], y0, y1])
			for ys in [[a.end.y, b.position.y], [b.end.y, a.position.y]]:
				if is_equal_approx(ys[0], ys[1]):
					var x0 := maxf(a.position.x, b.position.x)
					var x1 := minf(a.end.x, b.end.x)
					if x1 - x0 >= 200.0:
						pairs.append([false, ys[0], x0, x1])
	pairs = _shuffled(pairs, rng)
	for pr in pairs:
		if FloorMap.BREACHES.size() >= want:
			break
		if rng.randf() < 0.3:
			continue
		var vertical: bool = pr[0]
		var width := snappedf(rng.randf_range(80.0, 120.0), 10.0)
		if wide:
			# Most of the shared wall taken out: two rooms become one open,
			# irregular space.
			width = snappedf((pr[3] - pr[2]) * rng.randf_range(0.5, 0.75), 10.0)
			if pr[3] - pr[2] < 220.0:
				continue
		if pr[3] - pr[2] < width + 140.0 and not wide:
			continue
		var lo: float = pr[2] + 40.0 + width / 2.0
		var hi: float = pr[3] - 40.0 - width / 2.0
		var t := rng.randf_range(lo, maxf(lo, hi))
		var c := Vector2(pr[1], t) if vertical else Vector2(t, pr[1])
		var ok := true
		for d in FloorMap.DOORS:
			if d != Vector2(-1, -1) and d.distance_to(c) < width / 2.0 + 110.0:
				ok = false
		for b in FloorMap.BREACHES:
			if (b[0] as Vector2).distance_to(c) < 300.0 + width / 2.0 + float(b[2]) / 2.0:
				ok = false
		if c.distance_to(FloorMap.START_SPOT) < 250.0:
			ok = false
		var span := Rect2(c - Vector2(30, width / 2.0), Vector2(60, width)) if vertical else Rect2(c - Vector2(width / 2.0, 30), Vector2(width, 60))
		if _hits_furniture(span, 10.0):
			ok = false
		if ok:
			FloorMap.BREACHES.append([c, vertical, width, wide])


static func _ruin(rng: RandomNumberGenerator) -> void:
	# Broken wall chunks spilling out of each breach.
	for b in FloorMap.BREACHES:
		if b[3]:
			continue
		var c: Vector2 = b[0]
		var along := Vector2(0, 1) if b[1] else Vector2(1, 0)
		var across := Vector2(1, 0) if b[1] else Vector2(0, 1)
		for k in 14:
			var side := -1.0 if k % 2 == 0 else 1.0
			var at := c + along * side * rng.randf_range(b[2] * 0.35, b[2] * 0.75) + across * rng.randf_range(-70.0, 70.0)
			if k < 4:
				# Jagged stubs of the wall itself at the edges of the gap.
				at = c + along * side * (b[2] / 2.0 + rng.randf_range(-6.0, 4.0)) + across * rng.randf_range(-10.0, 10.0)
			var sz := Vector2(rng.randf_range(10, 26), rng.randf_range(8, 20))
			FloorMap.RUBBLE.append([FloorMap.room_of(at), at, sz, rng.randf_range(0.05, 0.3) if k >= 4 else rng.randf_range(0.25, 0.45), rng.randf_range(-0.8, 0.8)])
		FloorMap.DECALS.append([FloorMap.room_of(c), Rect2(c - Vector2(90, 90), Vector2(180, 180)), "dust", rng.randf_range(0, TAU)])
	for i in _decor_rooms():
		var r: Rect2 = FloorMap.ROOMS[i]
		var area := r.size.x * r.size.y
		# A heap of fallen ceiling (blocks walking, gives cover).
		if rng.randf() < 0.45 and area > 90000.0:
			var heap := _find_spot(i, Vector2(snappedf(rng.randf_range(80, 130), 10.0), snappedf(rng.randf_range(60, 100), 10.0)), rng, 50.0)
			if heap.has_area():
				_furn([i, heap, 0.3, "rubble"])
				FloorMap.DECALS.append([i, heap.grow(40.0), "dust", rng.randf_range(0, TAU)])
		# Stains and blood.
		for k in rng.randi_range(1, 2 + int(area / 250000.0)):
			var sz := Vector2(rng.randf_range(60, 170), rng.randf_range(50, 140))
			var p := Vector2(rng.randf_range(r.position.x, r.end.x - sz.x), rng.randf_range(r.position.y, r.end.y - sz.y))
			FloorMap.DECALS.append([i, Rect2(p, sz), "blood" if rng.randf() < 0.3 else "stain", rng.randf_range(0, TAU)])
		# Loose debris.
		for k in int(area / 40000.0):
			var at := Vector2(rng.randf_range(r.position.x + 20, r.end.x - 20), rng.randf_range(r.position.y + 20, r.end.y - 20))
			if not _hits_solid(Rect2(at, Vector2.ONE), 10.0):
				FloorMap.RUBBLE.append([i, at, Vector2(rng.randf_range(6, 16), rng.randf_range(5, 12)), rng.randf_range(0.03, 0.1), rng.randf_range(-1.5, 1.5)])
	# Knocked-over furniture: some pieces drawn turned (view only).
	for f in FloorMap.FURNITURE:
		if (f.size() < 4 or f[3] == "") and f.size() < 5 and int(f[0]) != FloorMap.START and float(f[2]) >= 0.05 and rng.randf() < 0.35:
			if f.size() < 4:
				f.append("tilt")
			else:
				f[3] = "tilt"


# --- C: landmarks per building --------------------------------------------------

static func _landmarks(theme: int, rng: RandomNumberGenerator) -> void:
	var hall := FloorMap.HALL
	var h: Rect2 = FloorMap.ROOMS[hall]
	match theme:
		0:  # Apartment: a sofa corner on a big rug in the living room.
			var spot := _find_spot(hall, Vector2(300, 240), rng, 30.0)
			if spot.has_area():
				var p := spot.position
				FloorMap.DECALS.append([hall, Rect2(p + Vector2(20, 20), Vector2(260, 200)), "rug", 0.0])
				_furn([hall, Rect2(p + Vector2(10, 10), Vector2(200, 50)), 0.42, "sofa"])
				_furn([hall, Rect2(p + Vector2(10, 60), Vector2(50, 120)), 0.42, "sofa"])
				_furn([hall, Rect2(p + Vector2(110, 100), Vector2(90, 50)), 0.3])
				_furn([hall, Rect2(p + Vector2(250, 60), Vector2(30, 140)), 0.55])
			for i in _decor_rooms():
				if i != hall and FloorMap.FLOORS[i] == "wood" and rng.randf() < 0.6:
					var rr: Rect2 = FloorMap.ROOMS[i].grow(-70.0)
					if rr.size.x > 100 and rr.size.y > 100:
						FloorMap.DECALS.append([i, Rect2(rr.get_center() - rr.size * 0.3, rr.size * 0.6), "rug", 0.0])
		1:  # Office: reception desk by the way in, carpet zones.
			var lobby := Rect2(h.position.x, h.end.y - 380.0, h.size.x, 380.0)
			var spot := _find_spot(hall, Vector2(220, 110), rng, 40.0, lobby)
			if spot.has_area():
				var p := spot.position
				_furn([hall, Rect2(p + Vector2(0, 0), Vector2(220, 40)), 0.55, "counter"])
				_furn([hall, Rect2(p + Vector2(0, 40), Vector2(40, 70)), 0.55, "counter"])
				FloorMap.DECALS.append([hall, Rect2(p + Vector2(-30, -60), Vector2(280, 50)), "carpet", 0.0])
			for i in _decor_rooms():
				var rr: Rect2 = FloorMap.ROOMS[i].grow(-24.0)
				if i != hall and rng.randf() < 0.4:
					FloorMap.DECALS.append([i, Rect2(rr.position + rr.size * 0.15, rr.size * 0.7), "carpet", 0.0])
		2:  # Warehouse: painted aisles, a hatched loading bay, containers.
			var lines := maxi(2, int(h.size.x / 260.0))
			for k in lines:
				var x := h.position.x + h.size.x * float(k + 1) / float(lines + 1)
				FloorMap.DECALS.append([hall, Rect2(x - 4.0, h.position.y + 40.0, 8.0, h.size.y - 80.0), "paint", 0.0])
			var bay := Rect2(h.position.x + 40.0, h.position.y + 40.0, minf(300.0, h.size.x * 0.35), 160.0)
			if _clear_of(bay, _keep(hall), 60.0):
				FloorMap.DECALS.append([hall, bay, "hatch", 0.0])
			for k in 2 + int(h.size.y / 900.0):
				var c := _find_spot(hall, Vector2(240, 90) if rng.randf() < 0.5 else Vector2(90, 240), rng, 60.0)
				if c.has_area():
					_furn([hall, c, 1.3, "container"])
			for i in _decor_rooms():
				for k in rng.randi_range(1, 3):
					var pl := _find_spot(i, Vector2(60, 60), rng, 30.0)
					if pl.has_area():
						_furn([i, pl, 0.15, "pallet"])
		3:  # Hospital: guide lines down the corridor, a nurse station, gurneys.
			var cx := h.get_center().x
			FloorMap.DECALS.append([hall, Rect2(cx - 30.0, h.position.y + 30.0, 6.0, h.size.y - 60.0), "paint", 0.0])
			FloorMap.DECALS.append([hall, Rect2(cx + 24.0, h.position.y + 30.0, 6.0, h.size.y - 60.0), "redline", 0.0])
			var st := _find_spot(hall, Vector2(170, 130), rng, 40.0)
			if st.has_area():
				var p := st.position
				_furn([hall, Rect2(p, Vector2(170, 34)), 0.6, "counter"])
				_furn([hall, Rect2(p + Vector2(0, 34), Vector2(34, 96)), 0.6, "counter"])
				_furn([hall, Rect2(p + Vector2(136, 34), Vector2(34, 96)), 0.6, "counter"])
				FloorMap.DECALS.append([hall, Rect2(p + Vector2(50, 60), Vector2(70, 70)), "cross", 0.0])
			for k in 2 + int(h.size.y / 700.0):
				var g := _find_spot(hall, Vector2(50, 110), rng, 35.0)
				if g.has_area():
					_furn([hall, g, 0.5, "gurney"])
			for i in _decor_rooms():
				var nm: String = FloorMap.ROOM_NAMES[i]
				if i != hall and ("병실" in nm or "회복" in nm or "중환자" in nm):
					var rr: Rect2 = FloorMap.ROOMS[i]
					var c := _find_spot(i, Vector2(10, 130), rng, 30.0)
					if c.has_area():
						_furn([i, c, 1.0, "curtain"])
					if rr.size.x > 200:
						FloorMap.DECALS.append([i, Rect2(rr.position + Vector2(20, 20), Vector2(rr.size.x - 40, 6)), "paint", 0.0])
		4:  # School: lockers along the corridor, desk rows, a court in the hall.
			var keep := _keep(hall)
			for side in [h.position.x + 4.0, h.end.x - 30.0]:
				var y := h.position.y + 40.0
				while y < h.end.y - 100.0:
					var l := Rect2(side, y, 26.0, 70.0)
					if _clear_of(l, keep, DOOR_CLEAR) and not _hits_furniture(l, 20.0) and not _hits_solid(l, 20.0):
						_furn([hall, l, 0.95, "locker"])
					y += 74.0
			for i in _decor_rooms():
				var nm: String = FloorMap.ROOM_NAMES[i]
				var rr: Rect2 = FloorMap.ROOMS[i].grow(-60.0)
				if i == hall or rr.size.x < 160 or rr.size.y < 160:
					continue
				if "교실" in nm or "과학" in nm or "컴퓨터" in nm or "미술" in nm:
					var y := rr.position.y + 30.0
					while y < rr.end.y - 40.0:
						var x := rr.position.x + 10.0
						while x < rr.end.x - 50.0:
							var d := Rect2(x, y, 50.0, 30.0)
							if _clear_of(d, _keep(i), DOOR_CLEAR) and not _hits_furniture(d, 24.0) and not _hits_solid(d, 30.0):
								_furn([i, d, 0.42, "desk"])
							x += 95.0
						y += 85.0
				elif "강당" in nm or "체육" in nm:
					_court(i, FloorMap.ROOMS[i].grow(-50.0))
			if h.size.x >= 300 and h.size.y >= 600:
				FloorMap.DECALS.append([hall, Rect2(h.position.x + 50.0, h.position.y + 40.0, h.size.x - 100.0, 8.0), "paint", 0.0])


## Court lines: an outline, a middle line and a centre circle mark.
static func _court(room: int, r: Rect2) -> void:
	var t := 6.0
	FloorMap.DECALS.append([room, Rect2(r.position, Vector2(r.size.x, t)), "paint", 0.0])
	FloorMap.DECALS.append([room, Rect2(Vector2(r.position.x, r.end.y - t), Vector2(r.size.x, t)), "paint", 0.0])
	FloorMap.DECALS.append([room, Rect2(r.position, Vector2(t, r.size.y)), "paint", 0.0])
	FloorMap.DECALS.append([room, Rect2(Vector2(r.end.x - t, r.position.y), Vector2(t, r.size.y)), "paint", 0.0])
	FloorMap.DECALS.append([room, Rect2(Vector2(r.position.x, r.get_center().y - t / 2.0), Vector2(r.size.x, t)), "paint", 0.0])
	var c := minf(r.size.x, r.size.y) * 0.3
	FloorMap.DECALS.append([room, Rect2(r.get_center() - Vector2(c, c) / 2.0, Vector2(c, c)), "ring", 0.0])


# --- Keep the floor playable ----------------------------------------------------

## Furniture buried in new walls goes; anything that cuts a room off from
## the start is taken back out (decor first, then everything new).
static func _settle() -> void:
	_drop_buried()
	FloorMap._build_grid()
	for pass_i in 5:
		var bad: Array[int] = []
		for i in FloorMap.ROOMS.size():
			if not i in _before and not FloorMap._room_reachable(i):
				bad.append(i)
		var boss_ok := FloorMap.is_free(FloorMap.BOSS_SPAWN) or not _boss_before
		if bad.is_empty() and boss_ok:
			return
		# The cut-off rooms and every room on the way to them.
		var way: Array[int] = []
		for k in bad:
			var j := k
			while j >= 0 and not j in way:
				way.append(j)
				j = FloorMap.PARENTS[j]
		if pass_i == 3:
			push_warning("MapDecor: decor removed on %s" % FloorMap.NAME)
			_strip_tagged(func(_f: Array) -> bool: return true)
		elif pass_i == 2:
			FloorMap.SOLIDS = FloorMap.SOLIDS.slice(0, _base[0])
			FloorMap.POLYS = FloorMap.POLYS.slice(0, _base[1])
			FloorMap.BREACHES = FloorMap.BREACHES.slice(0, _links)
		else:
			var keep_solids: Array[Rect2] = []
			for s in FloorMap.SOLIDS:
				var room := FloorMap.room_of(s.get_center())
				var near_bad := room in way or (not boss_ok and s.grow(150.0).has_point(FloorMap.BOSS_SPAWN))
				if pass_i == 1 and room == FloorMap.HALL:
					near_bad = true
				for k in bad:
					if FloorMap.PARENTS[k] == room or s.grow(160.0).has_point(FloorMap.DOORS[k]):
						near_bad = true
				if not near_bad:
					keep_solids.append(s)
			FloorMap.SOLIDS = keep_solids
			var keep_polys: Array = []
			for pl in FloorMap.POLYS:
				var room: int = pl[2]
				var bb := _poly_box(pl[0])
				var drop := room in way or (pass_i == 1 and room == FloorMap.HALL) or (not boss_ok and bb.grow(150.0).has_point(FloorMap.BOSS_SPAWN))
				for k in bad:
					if bb.grow(160.0).has_point(FloorMap.DOORS[k]):
						drop = true
				if not drop:
					keep_polys.append(pl)
			FloorMap.POLYS = keep_polys
			_strip_tagged(func(f: Array) -> bool: return int(f[0]) in way or (pass_i == 1 and int(f[0]) == FloorMap.HALL))
		FloorMap._build_grid()


## Furniture added by the decor carries a fifth "decor" field.
static func _furn(f: Array) -> void:
	if f.size() < 4:
		f.append("")
	f.append("decor")
	FloorMap.FURNITURE.append(f)


static func _strip_tagged(drop: Callable) -> void:
	var kept: Array = []
	for f in FloorMap.FURNITURE:
		if f.size() >= 5 and drop.call(f):
			continue
		kept.append(f)
	FloorMap.FURNITURE = kept


static func _drop_buried() -> void:
	var kept: Array = []
	for f in FloorMap.FURNITURE:
		var fr: Rect2 = f[1]
		var buried := false
		for sr in FloorMap.SOLIDS:
			if sr.grow(12.0).intersects(fr):
				buried = true
		if not buried:
			var rp := PackedVector2Array([fr.position, Vector2(fr.end.x, fr.position.y), fr.end, Vector2(fr.position.x, fr.end.y)])
			for pl in FloorMap.POLYS:
				if _poly_box(pl[0]).grow(12.0).intersects(fr):
					var g := Geometry2D.offset_polygon(pl[0], 8.0)
					if not Geometry2D.intersect_polygons(g[0] if not g.is_empty() else pl[0], rp).is_empty():
						buried = true
		if not buried:
			kept.append(f)
	FloorMap.FURNITURE = kept

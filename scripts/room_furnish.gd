class_name RoomFurnish
extends RefCounted
## Furniture laid out the way real rooms are used, by room name: stalls
## and sinks in restrooms, a table ringed by chairs in meeting rooms, desk
## clusters in offices, a counter and a round table in kitchens, beds with
## curtains in wards, server rows, shelves along storage walls, a bed with
## nightstands in bedrooms. Pieces never block a door (MapGen._fits keeps
## a margin), and a piece that doesn't fit is just left out.
## Furniture entries: [room, rect, height m, look].

const INSET := 20.0


static func furnish(rooms: Array, i: int, furniture: Array, rng: RandomNumberGenerator) -> bool:
	var name: String = rooms[i][1]
	var r: Rect2 = rooms[i][0]
	if r.size.x < 200.0 or r.size.y < 200.0:
		return false
	var before := furniture.size()
	var ctx := {"rooms": rooms, "i": i, "r": r, "furn": furniture, "rng": rng, "doors": MapGen._doors_of(rooms, i), "back": _back_wall(rooms, i)}
	if _has(name, ["화장실", "욕실"]):
		_restroom(ctx)
	elif _has(name, ["탈의실", "드레스룸"]):
		_lockers(ctx)
	elif _has(name, ["회의실", "상담실"]):
		_meeting(ctx)
	elif _has(name, ["사장실", "임원실"]):
		_boss_office(ctx)
	elif _has(name, ["업무", "사무", "교무실", "경비실", "인쇄실", "사무소"]):
		_desks(ctx)
	elif _has(name, ["탕비실", "주방", "휴게실"]):
		_kitchen(ctx)
	elif _has(name, ["세탁실", "다용도실"]):
		_laundry(ctx)
	elif _has(name, ["침실", "아이방", "손님방", "작은방"]):
		_bedroom(ctx)
	elif _has(name, ["병실", "회복실", "중환자실", "격리실"]):
		_ward(ctx)
	elif _has(name, ["수술실"]):
		_surgery(ctx)
	elif _has(name, ["진료실", "상담"]):
		_clinic(ctx)
	elif _has(name, ["처치실", "검사실", "약제실", "소독실", "과학실", "간호사실", "보건실"]):
		_lab(ctx)
	elif _has(name, ["서버실"]):
		_server(ctx)
	elif _has(name, ["기계실", "발전기실", "보일러실"]):
		_machines(ctx)
	elif _has(name, ["도서실", "서재"]):
		_library(ctx)
	elif _has(name, ["창고", "비품", "부품", "공구", "반품", "냉장", "냉동", "자료실", "기록실", "포장실", "검수실", "금고", "영안실"]):
		_storage(ctx)
	else:
		return false
	# Nothing fitted: let the plain furnishing have a go.
	return furniture.size() - before >= 2


static func _has(name: String, keys: Array) -> bool:
	for k in keys:
		if name.contains(k):
			return true
	return false


## The wall to furnish against: the one facing the room's own door, or
## if another door (a room behind) is on it, a side wall without doors.
static func _back_wall(rooms: Array, i: int) -> int:
	var r: Rect2 = rooms[i][0]
	var d: Vector2 = rooms[i][3]
	var own := 3
	if is_equal_approx(d.x, r.position.x):
		own = 0
	elif is_equal_approx(d.x, r.end.x):
		own = 1
	elif is_equal_approx(d.y, r.position.y):
		own = 2
	var busy := [false, false, false, false]
	for q in MapGen._doors_of(rooms, i):
		if is_equal_approx(q.x, r.position.x):
			busy[0] = true
		elif is_equal_approx(q.x, r.end.x):
			busy[1] = true
		elif is_equal_approx(q.y, r.position.y):
			busy[2] = true
		elif is_equal_approx(q.y, r.end.y):
			busy[3] = true
	var opp: int = [1, 0, 3, 2][own]
	if not busy[opp]:
		return opp
	for w in _side_walls(opp):
		if not busy[w]:
			return w
	return opp


static func _opposite(w: int) -> int:
	return [1, 0, 3, 2][w]


static func _side_walls(w: int) -> Array:
	return [2, 3] if w < 2 else [0, 1]


static func _wall_len(r: Rect2, w: int) -> float:
	return r.size.y if w < 2 else r.size.x


## A strip of depth d against wall w, from a to a+l along it.
static func _strip(r: Rect2, w: int, d: float, a: float, l: float, inset := INSET) -> Rect2:
	match w:
		0: return Rect2(r.position.x + inset, r.position.y + a, d, l)
		1: return Rect2(r.end.x - inset - d, r.position.y + a, d, l)
		2: return Rect2(r.position.x + a, r.position.y + inset, l, d)
		_: return Rect2(r.position.x + a, r.end.y - inset - d, l, d)


## Inside the room, a doorway's width clear in front of each door, and
## gap away from other pieces.
static func _fits(ctx: Dictionary, rect: Rect2, gap: float) -> bool:
	if not (ctx["r"] as Rect2).grow(-18.0).encloses(rect):
		return false
	for d in ctx["doors"]:
		if rect.grow(68.0).has_point(d):
			return false
	for f in ctx["furn"]:
		if (f[1] as Rect2).grow(gap).intersects(rect):
			return false
	return true


static func _put(ctx: Dictionary, rect: Rect2, h: float, look := "", gap := 30.0) -> bool:
	var rr := Rect2(rect.position.snapped(Vector2(2, 2)), rect.size)
	if _fits(ctx, rr, gap):
		ctx["furn"].append([ctx["i"], rr, h, look])
		return true
	return false


## Units of size `unit` (along x depth) in a row against wall w.
static func _run(ctx: Dictionary, w: int, depth: float, unit: float, h: float, look: String, gap_between := 0.0, from := 30.0, to := -30.0) -> int:
	var r: Rect2 = ctx["r"]
	var l := _wall_len(r, w)
	var end := l + to if to < 0 else to
	var a := from
	var n := 0
	while a + unit <= end:
		if _put(ctx, _strip(r, w, depth, a, unit), h, look, 4.0):
			n += 1
		a += unit + gap_between
	return n


static func _chairs_around(ctx: Dictionary, table: Rect2, spacing := 60.0) -> void:
	var c := 26.0
	var x := table.position.x + spacing / 2.0
	while x + c <= table.end.x:
		_put(ctx, Rect2(x - c / 2.0, table.position.y - c - 8.0, c, c), 0.35, "chair", 4.0)
		_put(ctx, Rect2(x - c / 2.0, table.end.y + 8.0, c, c), 0.35, "chair", 4.0)
		x += spacing
	if table.size.y >= 60.0:
		_put(ctx, Rect2(table.position.x - c - 8.0, table.get_center().y - c / 2.0, c, c), 0.35, "chair", 4.0)
		_put(ctx, Rect2(table.end.x + 8.0, table.get_center().y - c / 2.0, c, c), 0.35, "chair", 4.0)


# --- Room types -------------------------------------------------------------------

static func _restroom(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	# Stalls along the back wall: a toilet in each, thin partitions between.
	var l := _wall_len(r, back)
	var stall := 86.0
	var a := 40.0
	while a + stall <= l - 40.0:
		var cell := _strip(r, back, 110.0, a, stall)
		var c := cell.get_center()
		var toilet := _strip(r, back, 40.0, a + stall / 2.0 - 16.0, 32.0, INSET + 4.0)
		_put(ctx, toilet, 0.4, "fixture", 4.0)
		_put(ctx, _strip(r, back, 110.0, a + stall - 3.0, 6.0), 1.0, "partition", 4.0)
		a += stall
	# Sinks on a side wall.
	var side: int = _side_walls(back)[ctx["rng"].randi() % 2]
	var sl := _wall_len(r, side)
	_put(ctx, _strip(r, side, 44.0, sl * 0.25, sl * 0.45), 0.5, "counter")


static func _lockers(ctx: Dictionary) -> void:
	var back: int = ctx["back"]
	_run(ctx, back, 34.0, 50.0, 1.0, "locker", 2.0)
	for w in _side_walls(back):
		_run(ctx, w, 34.0, 50.0, 1.0, "locker", 2.0, 60.0, -60.0)
	var r: Rect2 = ctx["r"]
	var c := r.get_center()
	_put(ctx, Rect2(c - Vector2(70, 18), Vector2(140, 36)) if back >= 2 else Rect2(c - Vector2(18, 70), Vector2(36, 140)), 0.35, "bench")


static func _meeting(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var wide := r.size.x >= r.size.y
	var tw := clampf((r.size.x if wide else r.size.y) * 0.5, 140.0, 360.0)
	var table := Rect2(r.get_center() - Vector2(tw / 2.0, 45.0), Vector2(tw, 90.0)) if wide \
			else Rect2(r.get_center() - Vector2(45.0, tw / 2.0), Vector2(90.0, tw))
	if _put(ctx, table, 0.45, "table", 50.0):
		if wide:
			_chairs_around(ctx, table)
		else:
			_chairs_around_v(ctx, table)
	# A screen on the back wall.
	_put(ctx, _strip(ctx["r"], ctx["back"], 10.0, _wall_len(r, ctx["back"]) / 2.0 - 70.0, 140.0), 1.1, "screen", 10.0)


static func _chairs_around_v(ctx: Dictionary, table: Rect2) -> void:
	var c := 26.0
	var y := table.position.y + 30.0
	while y + c <= table.end.y:
		_put(ctx, Rect2(table.position.x - c - 8.0, y - c / 2.0, c, c), 0.35, "chair", 4.0)
		_put(ctx, Rect2(table.end.x + 8.0, y - c / 2.0, c, c), 0.35, "chair", 4.0)
		y += 60.0


static func _boss_office(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	var l := _wall_len(r, back)
	var desk := _strip(r, back, 70.0, l / 2.0 - 85.0, 170.0, 70.0)
	if _put(ctx, desk, 0.5, "desk"):
		var c := desk.get_center()
		var toward: Vector2 = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)][back]
		_put(ctx, Rect2(c + toward * 70.0 - Vector2(16, 16), Vector2(32, 32)), 0.45, "chair", 4.0)
	_put(ctx, _strip(r, back, 40.0, 30.0, minf(160.0, l * 0.3)), 1.0, "shelf", 10.0)
	# Sofas facing each other over a low table, nearer the door.
	var front: Vector2 = r.get_center() - [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)][back] * (minf(r.size.x, r.size.y) * 0.18)
	var t := Rect2(front - Vector2(45, 30), Vector2(90, 60))
	if _put(ctx, t, 0.3, "table", 70.0):
		_put(ctx, Rect2(t.position.x - 70.0, t.position.y - 30.0, 46.0, 120.0), 0.42, "sofa", 10.0)
		_put(ctx, Rect2(t.end.x + 24.0, t.position.y - 30.0, 46.0, 120.0), 0.42, "sofa", 10.0)


static func _desks(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var rng: RandomNumberGenerator = ctx["rng"]
	# Clusters of four desks facing each other, a partition between.
	var dw := 76.0
	var dd := 52.0
	var block := Vector2(dw * 2.0, dd * 2.0)
	var inner := r.grow(-70.0)
	var y := inner.position.y + 20.0
	while y + block.y <= inner.end.y:
		var x := inner.position.x + 10.0
		while x + block.x <= inner.end.x:
			var b := Rect2(Vector2(x, y), block)
			if _fits(ctx, b.grow(36.0), 20.0):
				for k in 4:
					var dpos := Vector2(x + dw * (k % 2), y + dd * (k / 2))
					ctx["furn"].append([ctx["i"], Rect2(dpos + Vector2(2, 2), Vector2(dw - 4.0, dd - 6.0)), 0.45, "desk"])
				ctx["furn"].append([ctx["i"], Rect2(x, y + dd - 3.0, block.x, 6.0), 0.75, "partition"])
				# Chairs on the outer sides.
				for k in 2:
					ctx["furn"].append([ctx["i"], Rect2(x + dw * k + dw / 2.0 - 13.0, y - 34.0, 26.0, 26.0), 0.35, "chair"])
					ctx["furn"].append([ctx["i"], Rect2(x + dw * k + dw / 2.0 - 13.0, y + block.y + 8.0, 26.0, 26.0), 0.35, "chair"])
			x += block.x + 110.0
		y += block.y + 120.0
	# File cabinets on the back wall.
	_run(ctx, ctx["back"], 40.0, 50.0, 0.9, "shelf", 4.0, 40.0, minf(_wall_len(r, ctx["back"]) * 0.5, 260.0))
	if rng.randf() < 0.5:
		_put(ctx, Rect2(r.end.x - 70.0, r.position.y + 30.0, 40.0, 40.0), 0.9, "plant", 10.0)


static func _kitchen(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	var l := _wall_len(r, back)
	_put(ctx, _strip(r, back, 50.0, 20.0, l * 0.7), 0.5, "counter", 10.0)
	var side: int = _side_walls(back)[ctx["rng"].randi() % 2]
	var sl := _wall_len(r, side)
	_put(ctx, _strip(r, side, 50.0, sl * 0.12 if side % 2 == 0 else sl * 0.4, sl * 0.45), 0.5, "counter", 10.0)
	_put(ctx, _strip(r, side, 55.0, sl * 0.62, 55.0), 1.2, "fridge", 10.0)
	# A round table with four chairs.
	var c := r.get_center() + Vector2(ctx["rng"].randf_range(-20, 20), ctx["rng"].randf_range(-20, 20))
	var t := Rect2(c - Vector2(42, 42), Vector2(84, 84))
	if _put(ctx, t, 0.45, "round", 40.0):
		for d in [Vector2(0, -62), Vector2(0, 62), Vector2(-62, 0), Vector2(62, 0)]:
			_put(ctx, Rect2(c + d - Vector2(13, 13), Vector2(26, 26)), 0.35, "chair", 2.0)


static func _laundry(ctx: Dictionary) -> void:
	_run(ctx, ctx["back"], 56.0, 58.0, 0.8, "machine", 6.0)
	var side: int = _side_walls(ctx["back"])[0]
	_run(ctx, side, 40.0, 70.0, 0.9, "shelf", 6.0, 40.0, -60.0)


static func _bedroom(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	var l := _wall_len(r, back)
	var a: float = l / 2.0 - 55.0 + ctx["rng"].randf_range(-1, 1) * maxf(l / 2.0 - 160.0, 0.0)
	var bed := _strip(r, back, 170.0, a, 110.0)
	if _put(ctx, bed, 0.4, "bed", 30.0):
		_put(ctx, _strip(r, back, 36.0, a - 46.0, 36.0), 0.5, "", 4.0)
		_put(ctx, _strip(r, back, 36.0, a + 120.0, 36.0), 0.5, "", 4.0)
	var side: int = _side_walls(back)[ctx["rng"].randi() % 2]
	var sl := _wall_len(r, side)
	_put(ctx, _strip(r, side, 52.0, sl * 0.5, minf(150.0, sl * 0.4)), 1.0, "shelf", 20.0) or _put(ctx, _strip(r, _opposite(side), 52.0, sl * 0.5, minf(150.0, sl * 0.4)), 1.0, "shelf", 20.0)
	_put(ctx, Rect2(r.get_center() + Vector2(-60, -45), Vector2(120, 90)), 0.01, "rug", 0.0)


static func _ward(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	# Beds with heads to the side walls, curtains between; both walls only
	# when the walk between the rows stays wide.
	var sides: Array = _side_walls(back)
	var across := r.size.x if back >= 2 else r.size.y
	if across < 440.0:
		sides = [sides[ctx["rng"].randi() % 2]]
	for w in sides:
		var l := _wall_len(r, w)
		var a := 50.0
		while a + 70.0 <= l - 60.0:
			if _put(ctx, _strip(r, w, 110.0, a, 64.0), 0.45, "bed", 8.0):
				_put(ctx, _strip(r, w, 30.0, a + 70.0, 28.0), 0.5, "", 2.0)
				_put(ctx, _strip(r, w, 115.0, a + 104.0, 5.0), 1.0, "curtain", 2.0)
			a += 116.0


static func _surgery(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var c := r.get_center()
	var wide := r.size.x >= r.size.y
	if _put(ctx, Rect2(c - Vector2(78, 32), Vector2(156, 64)) if wide else Rect2(c - Vector2(32, 78), Vector2(64, 156)), 0.55, "bed", 60.0):
		_put(ctx, Rect2(c + Vector2(-110, -40), Vector2(42, 64)), 0.7, "machine", 20.0)
		_put(ctx, Rect2(c + Vector2(70, -60), Vector2(50, 40)), 0.6, "", 20.0)
		_put(ctx, Rect2(c + Vector2(70, 30), Vector2(30, 30)), 1.3, "round", 10.0)
	_run(ctx, ctx["back"], 46.0, 90.0, 0.9, "shelf", 10.0)


static func _lab(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	_put(ctx, _strip(r, back, 50.0, 30.0, _wall_len(r, back) - 60.0), 0.55, "counter", 10.0)
	for side in _side_walls(back):
		_run(ctx, side, 42.0, 70.0, 1.0, "shelf", 6.0, 90.0, -60.0)
	var c := r.get_center()
	var wide := r.size.x >= r.size.y
	var isl := Rect2(c - Vector2(85, 35), Vector2(170, 70)) if wide else Rect2(c - Vector2(35, 85), Vector2(70, 170))
	if _put(ctx, isl, 0.55, "counter", 60.0):
		if wide:
			_chairs_around(ctx, isl, 70.0)


static func _clinic(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	var l := _wall_len(r, back)
	var desk := _strip(r, back, 60.0, 30.0, 120.0, 40.0)
	_put(ctx, desk, 0.5, "desk")
	_put(ctx, Rect2(desk.get_center() - Vector2(13, 13) + (Vector2(0, 50) if back == 2 else Vector2(0, -50) if back == 3 else Vector2(50, 0) if back == 0 else Vector2(-50, 0)), Vector2(26, 26)), 0.35, "chair", 4.0)
	_put(ctx, _strip(r, back, 130.0, l - 110.0, 64.0), 0.5, "bed", 10.0)
	var side: int = _side_walls(back)[ctx["rng"].randi() % 2]
	_run(ctx, side, 40.0, 70.0, 1.0, "shelf", 6.0, 60.0, -80.0)
	_put(ctx, _strip(r, _opposite(back), 6.0, 30.0, minf(140.0, l * 0.4), 90.0), 1.0, "curtain", 10.0)


static func _server(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	var along_x := back >= 2
	var inner := r.grow(-50.0)
	var span := inner.size.y if along_x else inner.size.x
	var lines := maxi(1, int(span / 150.0))
	for k in lines:
		var o := 30.0 + k * 150.0
		var rr := Rect2(inner.position.x + 30.0, inner.position.y + o, inner.size.x - 60.0, 46.0) if along_x \
				else Rect2(inner.position.x + o, inner.position.y + 30.0, 46.0, inner.size.y - 60.0)
		_put(ctx, rr, 1.15, "machine", 40.0)


static func _machines(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var rng: RandomNumberGenerator = ctx["rng"]
	for k in 4:
		var sz := Vector2(rng.randf_range(90, 140), rng.randf_range(80, 120)).snapped(Vector2(10, 10))
		var p := Vector2(rng.randf_range(r.position.x + 30, r.end.x - 30 - sz.x), rng.randf_range(r.position.y + 30, r.end.y - 30 - sz.y))
		if k == 0:
			_put(ctx, Rect2(r.get_center() - Vector2(55, 55), Vector2(110, 110)), 1.1, "tank", 60.0)
		else:
			_put(ctx, Rect2(p, sz), 1.0, "machine", 60.0)
	_run(ctx, ctx["back"], 30.0, 80.0, 0.7, "", 30.0)


static func _library(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	_run(ctx, back, 40.0, 100.0, 1.0, "shelf", 4.0)
	var c := r.get_center()
	var t := Rect2(c - Vector2(80, 40), Vector2(160, 80))
	if _put(ctx, t, 0.45, "table", 60.0):
		_chairs_around(ctx, t)
	for w in _side_walls(back):
		_run(ctx, w, 40.0, 100.0, 1.0, "shelf", 4.0, 60.0, -60.0)


static func _storage(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	var cold := _has(ctx["rooms"][ctx["i"]][1], ["냉장", "냉동", "영안실"])
	_run(ctx, back, 44.0, 90.0, 1.0, "machine" if cold else "shelf", 4.0)
	for w in _side_walls(back):
		_run(ctx, w, 44.0, 90.0, 1.0, "machine" if cold else "shelf", 4.0, 70.0, -70.0)
	# A middle rack when the room is big enough to walk around it.
	if minf(r.size.x, r.size.y) >= 360.0:
		var c := r.get_center()
		var wide := r.size.x >= r.size.y
		_put(ctx, Rect2(c - Vector2(r.size.x * 0.25, 30), Vector2(r.size.x * 0.5, 60)) if wide else Rect2(c - Vector2(30, r.size.y * 0.25), Vector2(60, r.size.y * 0.5)), 1.0, "shelf", 70.0)
	var rng: RandomNumberGenerator = ctx["rng"]
	for k in 3:
		var p := Vector2(rng.randf_range(r.position.x + 70, r.end.x - 110), rng.randf_range(r.position.y + 70, r.end.y - 110))
		_put(ctx, Rect2(p, Vector2(40, 40)), 0.45, "box", 40.0)

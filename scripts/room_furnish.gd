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


static func furnish(rooms: Array, i: int, furniture: Array, rng: RandomNumberGenerator, keep_clear: Array = [], decals: Array = []) -> bool:
	var name: String = rooms[i][1]
	var r: Rect2 = rooms[i][0]
	var before := furniture.size()
	var doors := MapGen._doors_of(rooms, i)
	doors.append_array(keep_clear)
	var ctx := {"rooms": rooms, "i": i, "r": r, "furn": furniture, "rng": rng, "doors": doors, "decals": decals, "back": _back_wall(rooms, i)}
	# Narrow rooms first: entries and balconies.
	if name.ends_with("현관") and not _has(name, ["공동", "중앙"]):
		_entry(ctx)
		return furniture.size() > before
	if _has(name, ["발코니"]):
		_balcony(ctx)
		return furniture.size() > before
	if r.size.x < 200.0 or r.size.y < 200.0:
		return false
	if _blueprint_room(ctx, name):
		return true
	if _has(name, ["계단실"]):
		_stairs(ctx)
		return furniture.size() > before
	if _has(name, ["엘리베이터"]):
		_lift(ctx)
		return furniture.size() > before
	if _has(name, ["로비", "공동 현관", "중앙 현관", "출입구", "고객 센터"]):
		_lobby(ctx)
		return furniture.size() > before
	if _has(name, ["간호사 스테이션"]):
		_station(ctx)
	elif _has(name, ["카페"]):
		_cafe(ctx)
	elif _has(name, ["거실"]):
		_living(ctx)
	elif _has(name, ["학년", "교실", "음악실", "컴퓨터실"]):
		_classroom(ctx)
	elif _has(name, ["화장실", "욕실"]):
		_restroom(ctx)
	elif _has(name, ["탈의실", "드레스룸"]):
		_lockers(ctx)
	elif _has(name, ["회의실", "상담실", "조사실", "면회실", "상황실"]):
		_meeting(ctx)
	elif _has(name, ["사장실", "임원실", "서장실", "소장실", "지휘관실"]):
		_boss_office(ctx)
	elif _has(name, ["업무", "사무", "역무실", "관리실", "교도관실", "총무실", "안내실", "형사과", "교통계", "민원실", "학예실", "학습", "비서실", "교육실", "작업실", "교무실", "행정실", "경비실", "인쇄실", "사무소"]):
		_desks(ctx)
	elif _has(name, ["탕비실", "주방", "휴게실", "경로당"]):
		_kitchen(ctx)
	elif _has(name, ["세탁실", "다용도실", "린넨실"]):
		_laundry(ctx)
	elif _has(name, ["침실", "아이방", "손님방", "작은방", "안방"]):
		_bedroom(ctx)
	elif _has(name, ["병실", "회복실", "중환자실", "격리실", "1인실", "응급"]):
		_ward(ctx)
	elif _has(name, ["수술실"]):
		_surgery(ctx)
	elif _has(name, ["진료실", "상담"]):
		_clinic(ctx)
	elif _has(name, ["의무실", "과학수사팀", "실험실", "시약실", "배양실", "분석실", "표본실", "관찰실", "처치실", "검사실", "약제실", "소독실", "과학실", "간호사실", "보건실", "방송실"]):
		_lab(ctx)
	elif _has(name, ["서버실", "통신실", "관제실"]):
		_server(ctx)
	elif _has(name, ["기계실", "발전기실", "보일러실", "전기실", "물탱크실", "정비실", "환풍기실", "도장실", "영사실", "펌프실", "밸브실"]):
		_machines(ctx)
	elif _has(name, ["도서실", "서재"]):
		_library(ctx)
	elif _has(name, ["무기고", "탄약고", "증거", "보관실", "수장고", "장비실", "검수실", "분류실", "출하장", "창고", "비품", "부품", "공구", "반품", "냉장", "냉동", "자료실", "기록실", "포장실", "검수실", "금고", "영안실", "린넨실", "오물실", "편의점"]):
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
	var pad: float = ctx.get("pad", 100.0)
	for d in ctx["doors"]:
		if rect.grow(pad).has_point(d):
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


## Counter along the back wall, small round tables with two chairs.
static func _cafe(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	_put(ctx, _strip(r, back, 50.0, 40.0, _wall_len(r, back) - 80.0), 0.9, "counter")
	var rng: RandomNumberGenerator = ctx["rng"]
	for k in 10:
		var p := Vector2(rng.randf_range(r.position.x + 60, r.end.x - 120), rng.randf_range(r.position.y + 60, r.end.y - 120))
		var t := Rect2(p.snapped(Vector2(10, 10)), Vector2(56, 56))
		if _put(ctx, t, 0.6, "round", 70.0):
			_put(ctx, Rect2(t.position.x - 34.0, t.position.y + 15.0, 26, 26), 0.35, "chair", 4.0)
			_put(ctx, Rect2(t.end.x + 8.0, t.position.y + 15.0, 26, 26), 0.35, "chair", 4.0)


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


# --- Real-building rooms (RealPlans) ------------------------------------------------

## The wall a room's own door is on (0 left, 1 right, 2 top, 3 bottom).
static func _own_wall(ctx: Dictionary) -> int:
	var r: Rect2 = ctx["r"]
	var d: Vector2 = ctx["rooms"][ctx["i"]][3]
	if is_equal_approx(d.x, r.position.x):
		return 0
	if is_equal_approx(d.x, r.end.x):
		return 1
	if is_equal_approx(d.y, r.position.y):
		return 2
	return 3


## Walls with no door or opening on them.
static func _quiet_walls(ctx: Dictionary) -> Array:
	var r: Rect2 = ctx["r"]
	var busy := [false, false, false, false]
	for q in ctx["doors"]:
		var p: Vector2 = q
		if absf(p.x - r.position.x) < 2.0:
			busy[0] = true
		elif absf(p.x - r.end.x) < 2.0:
			busy[1] = true
		elif absf(p.y - r.position.y) < 2.0:
			busy[2] = true
		elif absf(p.y - r.end.y) < 2.0:
			busy[3] = true
	var out := []
	for w in 4:
		if not busy[w]:
			out.append(w)
	return out


## Entry hall: a shoe cabinet along a side wall.
static func _entry(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var own := _own_wall(ctx)
	for w in _side_walls(own):
		var l := _wall_len(r, w)
		if l - 140.0 >= 60.0 and _put(ctx, _strip(r, w, 30.0, 70.0, l - 140.0), 1.0, "shelf", 4.0):
			return


## Balcony: washer and dryer at one end, plants at the other.
static func _balcony(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var along_x := r.size.x >= r.size.y
	var deep := minf(r.size.x, r.size.y)
	var s := minf(58.0, deep - 30.0)
	if s < 30.0:
		return
	var c := (deep - s) / 2.0
	for k in 2:
		var a := 20.0 + k * (s + 4.0)
		_put(ctx, Rect2(r.position + (Vector2(a, c) if along_x else Vector2(c, a)), Vector2(s, s)), 0.85, "machine", 2.0)
	var l := r.size.x if along_x else r.size.y
	for k in 3:
		var a := l - 60.0 - k * 50.0
		_put(ctx, Rect2(r.position + (Vector2(a, c + 6.0) if along_x else Vector2(c + 6.0, a)), Vector2(36, 36)), 0.7, "plant", 6.0)


## Stair core: two flights side by side running away from the door, a
## landing in front of the door and one at the far end.
static func _stairs(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var own := _own_wall(ctx)
	var land := 100.0
	var far := 70.0
	var across := _wall_len(r, own) - 2.0 * INSET
	var fw := (across - 12.0) / 2.0
	var run := (r.size.y if own >= 2 else r.size.x) - land - far
	if run < 80.0 or fw < 50.0:
		return
	for k in 2:
		var a := INSET + k * (fw + 12.0)
		var fr: Rect2
		match own:
			3: fr = Rect2(r.position.x + a, r.position.y + far, fw, run)
			2: fr = Rect2(r.position.x + a, r.end.y - far - run, fw, run)
			1: fr = Rect2(r.position.x + far, r.position.y + a, run, fw)
			_: fr = Rect2(r.end.x - far - run, r.position.y + a, run, fw)
		# Up away from the door on one flight, back down on the other.
		var up := k == 0
		var toward_plus := (own == 0 or own == 2) == up
		ctx["furn"].append([ctx["i"], fr, 0.9, "stairs+" if toward_plus else "stairs-"])
	# Handrail wall between the flights.
	var mid := INSET + fw + 6.0
	var wall: Rect2
	match own:
		3: wall = Rect2(r.position.x + mid - 4.0, r.position.y + far, 8.0, run)
		2: wall = Rect2(r.position.x + mid - 4.0, r.end.y - far - run, 8.0, run)
		1: wall = Rect2(r.position.x + far, r.position.y + mid - 4.0, run, 8.0)
		_: wall = Rect2(r.end.x - far - run, r.position.y + mid - 4.0, run, 8.0)
	ctx["furn"].append([ctx["i"], wall, 1.1, "partition"])


## Lift lobby: lift doors on the wall facing the way in.
static func _lift(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = _opposite(_own_wall(ctx))
	var l := _wall_len(r, back)
	var n := clampi(int((l - 60.0) / 140.0), 1, 3)
	var a := (l - n * 140.0) / 2.0 + 10.0
	for k in n:
		_put(ctx, _strip(r, back, 46.0, a + k * 140.0, 120.0), 1.4, "lift", 4.0)
	for w in _side_walls(back):
		if _put(ctx, _strip(r, w, 36.0, _wall_len(r, w) * 0.5 - 40.0, 80.0), 0.5, "bench", 10.0):
			break


## Entrance lobby: mailboxes or a desk on a side wall, a plant.
static func _lobby(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var own := _own_wall(ctx)
	var name: String = ctx["rooms"][ctx["i"]][1]
	var sides: Array = _side_walls(own)
	var w: int = sides[ctx["rng"].randi() % 2]
	var l := _wall_len(r, w)
	if _has(name, ["고객 센터", "로비"]):
		_put(ctx, _strip(r, w, 50.0, l * 0.25, l * 0.5, 50.0), 0.9, "counter", 10.0)
	else:
		_put(ctx, _strip(r, w, 30.0, l * 0.3, l * 0.4), 1.2, "locker", 4.0)
	var o: int = _opposite(w)
	_put(ctx, _strip(r, o, 36.0, 30.0, 36.0, 24.0), 0.8, "plant", 10.0)


## Nurse station: a long counter facing the corridor, desks behind it,
## shelves on the back wall.
static func _station(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var own := _own_wall(ctx)
	var l := _wall_len(r, own)
	var counter := _strip(r, own, 46.0, 50.0, l - 150.0, 96.0)
	_put(ctx, counter, 1.0, "counter", 4.0)
	var back := _opposite(own)
	_run(ctx, back, 40.0, 70.0, 1.1, "shelf", 6.0, 40.0, -40.0)
	for k in 3:
		_put(ctx, _strip(r, own, 26.0, 90.0 + k * 110.0, 26.0, 172.0), 0.35, "chair", 4.0)
	_put(ctx, _strip(r, back, 60.0, l * 0.5 - 60.0, 120.0, 90.0), 0.45, "desk", 20.0)


## Living room: sofa against one side wall, TV on the other, a low table
## between, dining table nearer the kitchen.
static func _living(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var pairs := [[0, 1], [1, 0], [2, 3], [3, 2]]
	var done := false
	for pr in pairs:
		if done:
			break
		var sw: int = pr[0]
		var tw: int = pr[1]
		var l := _wall_len(r, sw)
		for k in 9:
			if done:
				break
			var a := 30.0 + (l - 220.0) * k / 8.0
			var sofa := _strip(r, sw, 50.0, a, 160.0)
			if not _fits(ctx, sofa, 30.0):
				continue
			var tv := Rect2()
			for o in [10.0, 60.0, -40.0, 110.0, -90.0]:
				var cand := _strip(r, tw, 14.0, a + o, 140.0)
				if _fits(ctx, cand, 30.0):
					tv = cand
					break
			if not tv.has_area():
				continue
			done = true
			_put(ctx, sofa, 0.42, "sofa", 30.0)
			_put(ctx, tv, 0.9, "screen", 30.0)
			# Low table between them, nearer the sofa.
			var c := sofa.get_center().lerp(tv.get_center(), 0.35)
			var tsz := Vector2(50, 90) if sw < 2 else Vector2(90, 50)
			_put(ctx, Rect2(c - tsz / 2.0, tsz), 0.3, "table", 30.0)
			break
	# Dining table with four chairs where there is room.
	for k in 6:
		var p := Vector2(ctx["rng"].randf_range(r.position.x + 60, r.end.x - 180), ctx["rng"].randf_range(r.position.y + 60, r.end.y - 140))
		var t := Rect2(p, Vector2(120, 80))
		if _fits(ctx, t.grow(40.0), 20.0):
			_put(ctx, t, 0.45, "table", 0.0)
			_chairs_around(ctx, t)
			break


## Classroom: board and teacher's desk at the front (the end with the
## door), rows of desks facing it, lockers at the back.
static func _classroom(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var own := _own_wall(ctx)
	var d: Vector2 = ctx["rooms"][ctx["i"]][3]
	var front: int
	if own >= 2:
		front = 0 if d.x < r.get_center().x else 1
	else:
		front = 2 if d.y < r.get_center().y else 3
	var fl := _wall_len(r, front)
	_put(ctx, _strip(r, front, 10.0, fl * 0.2, fl * 0.6, 8.0), 1.2, "screen", 4.0)
	_put(ctx, _strip(r, front, 60.0, fl * 0.5 - 60.0, 120.0, 70.0), 0.5, "desk", 20.0)
	var back := _opposite(front)
	_run(ctx, back, 34.0, 50.0, 1.0, "locker", 2.0, 40.0, -40.0)
	# Desk grid, 0.6 m desks, 1.2 m rows.
	var inner := r.grow(-60.0)
	var depth_axis_x := front < 2
	var start := 190.0
	var stop := 80.0
	var u := start
	var span := inner.size.x if depth_axis_x else inner.size.y
	while u <= span - stop:
		var vv := 30.0
		var cross := inner.size.y if depth_axis_x else inner.size.x
		while vv + 50.0 <= cross - 10.0:
			var along := (inner.position.x + (u if front == 0 else span - u - 40.0)) if depth_axis_x else 0.0
			var rr: Rect2
			if depth_axis_x:
				rr = Rect2(along, inner.position.y + vv, 40.0, 50.0)
			else:
				var y := inner.position.y + (u if front == 2 else span - u - 40.0)
				rr = Rect2(inner.position.x + vv, y, 50.0, 40.0)
			_put(ctx, rr, 0.45, "desk", 26.0)
			vv += 96.0
		u += 92.0


# --- Blueprint rooms ----------------------------------------------------------------
# Rooms only some buildings have; each leaves the walk to its doors open.

static func _blueprint_room(ctx: Dictionary, name: String) -> bool:
	# Zones have wide openings on every side: their rows of things may
	# stand closer to them than furniture does to a door.
	if ctx["rooms"].size() > 0 and _has(name, ["라인 ", "매장", "적재", "구역", "개찰구", "승강장", "계산대", "하역장"]):
		ctx["pad"] = 62.0
	if name.ends_with("호") or name.begins_with("원룸"):
		_guest(ctx, name.begins_with("원룸"))
	elif name.begins_with("유치장 ") and not name.contains("복도") or _has(name, ["감방", "독방"]):
		_cell(ctx)
	elif name.contains("개찰구"):
		_gates(ctx)
	elif name.contains("승강장"):
		_platform(ctx)
	elif name.contains("호차"):
		_train(ctx)
	elif name in Blueprints.SHOPS or _has(name, ["약국", "편의점", "기념품점", "매점"]):
		_shop(ctx)
	elif name.contains("라인 "):
		_line(ctx)
	elif name.contains("전시실"):
		_gallery(ctx)
	elif name in ["남탕", "여탕"] or _has(name, ["저류조", "침사지", "정화조", "집수정"]):
		_pool(ctx)
	elif _has(name, ["사우나", "황토방", "숯가마방", "얼음방", "대합실", "찜질 마당"]):
		_benches(ctx)
	elif _has(name, ["수면실", "생활관"]):
		_bunks(ctx)
	elif name.contains("상영"):
		_auditorium(ctx)
	elif name.contains("오락실"):
		_arcade_games(ctx)
	elif name.ends_with(" 매장"):
		_aisles(ctx, "fridge" if name.contains("냉동") else "shelf", 1.2)
	elif name.contains("적재"):
		_aisles(ctx, "rack", 1.4)
	elif name.contains("계산대"):
		_checkouts(ctx)
	elif name.contains("구역") and name.length() == 3:
		_bays(ctx)
	elif name.contains("하역장"):
		_dock(ctx)
	elif _has(name, ["식당", "연회장"]):
		_cafe(ctx)
	elif _has(name, ["프런트", "안내 데스크", "카운터", "매표소", "검문소", "보안 검색실", "작업 준비실", "접수 구역", "주차 관리실", "중앙 감시소"]):
		_desk_front(ctx)
	elif _has(name, ["샤워실", "세신실"]):
		_restroom(ctx)
	elif name.contains("신발장"):
		_lockers(ctx)
	else:
		return false
	return true


## True when the room is wider than it is deep.
static func _wide(ctx: Dictionary) -> bool:
	var r: Rect2 = ctx["r"]
	return r.size.x >= r.size.y


static func _paint(ctx: Dictionary, r: Rect2, kind := "paint") -> void:
	(ctx["decals"] as Array).append([ctx["i"], r, kind, 0.0])


## Hotel room or studio: bed with its head to the back wall, desk on a
## side wall, wardrobe near the door.
static func _guest(ctx: Dictionary, tiny: bool) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	var l := _wall_len(r, back)
	var bw := 66.0 if tiny else 104.0
	var a: float = 24.0 if ctx["rng"].randf() < 0.5 else l - 24.0 - bw
	if not _put(ctx, _strip(r, back, 140.0 if tiny else 160.0, a, bw), 0.42, "bed", 8.0):
		_put(ctx, _strip(r, back, 140.0, l - a - bw, bw), 0.42, "bed", 8.0)
	_put(ctx, _strip(r, back, 34.0, a + bw + 8.0 if a < l / 2.0 else a - 42.0, 34.0), 0.5, "table", 2.0)
	for side in _side_walls(back):
		var sl := _wall_len(r, side)
		if _put(ctx, _strip(r, side, 44.0, sl * 0.45, 90.0), 0.5, "desk", 12.0):
			_put(ctx, _strip(r, side, 26.0, sl * 0.45 + 32.0, 26.0, 68.0), 0.35, "chair", 2.0)
			break
	for side in _side_walls(back):
		var sl := _wall_len(r, side)
		if _put(ctx, _strip(r, side, 40.0, sl - 130.0, 90.0), 1.1, "locker", 10.0) or _put(ctx, _strip(r, side, 40.0, 40.0, 90.0), 1.1, "locker", 10.0):
			break


static func _cell(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	var side: int = _side_walls(back)[ctx["rng"].randi() % 2]
	var sl := _wall_len(r, side)
	_put(ctx, _strip(r, side, 54.0, 30.0, minf(140.0, sl - 60.0)), 0.42, "bunk", 8.0) or _put(ctx, _strip(r, side, 54.0, sl - 170.0, 140.0), 0.42, "bunk", 8.0)
	var o := _opposite(side)
	_put(ctx, _strip(r, o, 34.0, 30.0, 34.0), 0.4, "fixture", 8.0) or _put(ctx, _strip(r, o, 34.0, sl - 64.0, 34.0), 0.4, "fixture", 8.0)


## Ticket gates: a row of slim machines across the way.
static func _gates(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var x := r.position.x + 70.0
	while x + 24.0 < r.end.x - 60.0:
		_put(ctx, Rect2(x, r.get_center().y - 50.0, 24.0, 100.0), 0.55, "gate", 60.0)
		x += 108.0
	_paint(ctx, Rect2(r.position.x + 30.0, r.get_center().y + 78.0, r.size.x - 60.0, 14.0), "tactile")


## Platform: a yellow tactile strip along the train side, benches, bins.
static func _platform(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var train_above := false
	for o in ctx["rooms"]:
		if (o[1] as String).contains("호차") and (o[0] as Rect2).end.y <= r.position.y + 5.0:
			train_above = true
	var y := r.position.y + 34.0 if train_above else r.end.y - 50.0
	_paint(ctx, Rect2(r.position.x + 6.0, y, r.size.x - 12.0, 16.0), "tactile")
	var x := r.position.x + 90.0
	while x + 120.0 < r.end.x - 60.0:
		_put(ctx, Rect2(x, r.get_center().y - 20.0, 120.0, 40.0), 0.4, "bench", 40.0)
		x += 260.0


## Train car: seats along both long walls, poles down the middle.
static func _train(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	for w in [2, 3]:
		_run(ctx, w, 40.0, 110.0, 0.4, "seat", 34.0, 40.0, -40.0)


static func _shop(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var back: int = ctx["back"]
	_run(ctx, back, 40.0, 80.0, 1.1, "shelf", 4.0, 24.0, -24.0)
	var sides := _side_walls(back)
	_run(ctx, sides[0], 38.0, 74.0, 1.0, "goods", 4.0, 70.0, -60.0)
	var l := _wall_len(r, sides[1])
	_put(ctx, _strip(r, sides[1], 40.0, l * 0.35, l * 0.4), 0.7, "counter", 10.0)
	var c := r.get_center()
	_put(ctx, Rect2(c - Vector2(38, 30), Vector2(76, 60)), 0.55, "goods", 52.0)


## Production line: a conveyor the length of the bay with machines over it,
## a painted walkway beside it.
static func _line(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var y := r.position.y + 122.0
	_put(ctx, Rect2(r.position.x + 90.0, y, r.size.x - 180.0, 50.0), 0.5, "belt", 40.0)
	var x := r.position.x + 120.0
	while x + 80.0 < r.end.x - 110.0:
		if _over(ctx, Rect2(x, y, 70.0, 50.0)):
			ctx["furn"].append([ctx["i"], Rect2(x, y - 8.0, 70.0, 66.0), 0.95, "machine"])
		x += 190.0
	_paint(ctx, Rect2(r.position.x + 30.0, r.end.y - 92.0, r.size.x - 60.0, 8.0), "tactile")
	_run(ctx, 3, 44.0, 60.0, 0.5, "crate", 150.0, 70.0, -70.0)


## True when a belt already lies under the rect.
static func _over(ctx: Dictionary, q: Rect2) -> bool:
	for f in ctx["furn"]:
		if int(f[0]) == int(ctx["i"]) and f[3] == "belt" and (f[1] as Rect2).encloses(q.grow(-1.0)):
			return true
	return false


## Gallery: pictures on the walls, cases and plinths in the middle.
static func _gallery(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var rng: RandomNumberGenerator = ctx["rng"]
	for w in _quiet_walls(ctx):
		_run(ctx, w, 10.0, 80.0, 0.9, "picture", 60.0, 50.0, -50.0)
	var c := r.get_center()
	match rng.randi() % 3:
		0:
			if _put(ctx, Rect2(c - Vector2(85, 60), Vector2(170, 120)), 0.35, "plinth", 50.0):
				ctx["furn"].append([ctx["i"], Rect2(c - Vector2(50, 30), Vector2(100, 60)), 0.8, "statue"])
		1:
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var p := c + Vector2(sx * r.size.x * 0.22, sy * r.size.y * 0.22)
					_put(ctx, Rect2(p - Vector2(36, 36), Vector2(72, 72)), 0.7, "case", 40.0)
		_:
			_put(ctx, Rect2(c - Vector2(48, 48), Vector2(96, 96)), 0.3, "round", 50.0)
			for sx in [-1.0, 1.0]:
				var sz := Vector2(50, 130)
				_put(ctx, Rect2(c + Vector2(sx * r.size.x * 0.3, 0) - sz / 2.0, sz), 0.7, "case", 40.0)


## Water in a tiled basin, a walkway round it.
static func _pool(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var c := r.get_center()
	if _wide(ctx) and r.size.x > 480.0:
		var w := r.size.x * 0.5 - 160.0
		for sx in [-1.0, 1.0]:
			var p := c + Vector2(sx * (w / 2.0 + 55.0), 0)
			_put(ctx, Rect2(p - Vector2(w, r.size.y - 260.0) / 2.0, Vector2(w, r.size.y - 260.0)), 0.16, "pool", 20.0)
	else:
		_put(ctx, r.grow(-minf(115.0, minf(r.size.x, r.size.y) * 0.32)), 0.16, "pool", 20.0)


static func _benches(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	for w in _quiet_walls(ctx):
		_run(ctx, w, 46.0, 110.0, 0.4, "bench", 10.0, 34.0, -34.0)
	if minf(r.size.x, r.size.y) > 330.0:
		_put(ctx, Rect2(r.get_center() - Vector2(70, 30), Vector2(140, 60)), 0.35, "bench", 60.0)


static func _bunks(ctx: Dictionary) -> void:
	for w in _side_walls(ctx["back"]):
		_run(ctx, w, 130.0, 60.0, 0.5, "bunk", 34.0, 40.0, -40.0)


## Screen on the back wall, curved-free rows of seats with a middle aisle.
static func _auditorium(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var quiet := _quiet_walls(ctx)
	var front: int = 2 if 2 in quiet else (3 if 3 in quiet else ctx["back"])
	var l := _wall_len(r, front)
	_put(ctx, _strip(r, front, 14.0, l * 0.12, l * 0.76, 20.0), 1.3, "cine", 4.0)
	var deep := r.size.y if front >= 2 else r.size.x
	var o := 180.0
	while o + 34.0 < deep - 100.0:
		var half := (l - 200.0) / 2.0
		for k in 2:
			_put(ctx, _strip(r, front, 34.0, 60.0 + k * (half + 80.0), half, o), 0.38, "cineseat", 20.0)
		o += 106.0


static func _arcade_games(ctx: Dictionary) -> void:
	for w in _quiet_walls(ctx):
		_run(ctx, w, 56.0, 50.0, 1.1, "game", 14.0, 30.0, -30.0)


## Rows of shelves or racks with aisles, across or along by room.
static func _aisles(ctx: Dictionary, look: String, h: float) -> void:
	var r: Rect2 = ctx["r"]
	var inner := r.grow(-95.0)
	var along_x: bool = (int(ctx["i"]) % 2 == 0) == (look != "rack")
	var long := inner.size.x if along_x else inner.size.y
	var across := inner.size.y if along_x else inner.size.x
	var n := maxi(1, int((across + 100.0) / 156.0))
	var step := (across - 50.0) / maxf(n - 1, 1.0) if n > 1 else 0.0
	for k in n:
		var o := step * k if n > 1 else (across - 50.0) / 2.0
		# Two lengths with a gap, the gap moving from row to row.
		var gap := 0.35 + 0.3 * float((k * 7) % 3) / 2.0
		var parts: Array = [[0.0, gap * long - 55.0], [gap * long + 55.0, long]] if long > 460.0 else [[60.0 * (k % 2), long - 60.0 * ((k + 1) % 2)]]
		for part in parts:
			var ln: float = part[1] - part[0]
			if ln < 70.0:
				continue
			var q := Rect2(inner.position + (Vector2(part[0], o) if along_x else Vector2(o, part[0])), Vector2(ln, 50.0) if along_x else Vector2(50.0, ln))
			_put(ctx, q, h, look, 70.0)


static func _checkouts(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var x := r.position.x + 70.0
	while x + 46.0 < r.end.x - 60.0:
		_put(ctx, Rect2(x, r.get_center().y - 65.0, 46.0, 130.0), 0.6, "counter", 60.0)
		x += 128.0


## Parking zone: a row of bays on the far long walls, painted lines, cars.
static func _bays(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var rng: RandomNumberGenerator = ctx["rng"]
	var bay := 196.0
	for row in 2:
		var y := r.position.y + 14.0 if row == 0 else r.end.y - 14.0 - 312.0
		if row == 1 and r.size.y < 640.0:
			break
		var n := int((r.size.x - 30.0) / bay)
		var x0 := r.position.x + (r.size.x - n * bay) / 2.0
		for k in n + 1:
			_paint(ctx, Rect2(x0 + k * bay - 3.0, y, 6.0, 312.0))
		for k in n:
			if rng.randf() < 0.62:
				_put(ctx, Rect2(x0 + k * bay + (bay - 120.0) / 2.0, y + 6.0 + rng.randf_range(0, 8), 120.0, 296.0), 0.6, "car", 20.0)


static func _dock(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var rng: RandomNumberGenerator = ctx["rng"]
	_paint(ctx, r.grow(-40.0), "hatch")
	for k in 7:
		var p := Vector2(rng.randf_range(r.position.x + 50, r.end.x - 150), rng.randf_range(r.position.y + 50, r.end.y - 140))
		_put(ctx, Rect2(p, Vector2(92, 78)), 0.5, "pallet" if k % 2 == 0 else "crate", 64.0)


## A counter facing the way in, seats or a plant by the walls.
static func _desk_front(ctx: Dictionary) -> void:
	var r: Rect2 = ctx["r"]
	var c := r.get_center()
	for o in [Vector2.ZERO, Vector2(0, -50), Vector2(r.size.x * 0.22, 0), Vector2(-r.size.x * 0.22, 0)]:
		var q := Rect2(c + o - Vector2(80, 24), Vector2(160, 48))
		if _put(ctx, q, 0.7, "counter", 50.0):
			_put(ctx, Rect2(q.get_center() + Vector2(-13, -58), Vector2(26, 26)), 0.35, "chair", 4.0)
			break
	for w in _quiet_walls(ctx):
		_run(ctx, w, 40.0, 100.0, 0.4, "bench", 60.0, 70.0, -70.0)
	for p in [r.position + Vector2(24, 24), Vector2(r.end.x - 62.0, r.position.y + 24.0)]:
		_put(ctx, Rect2(p, Vector2(38, 38)), 0.8, "plant", 10.0)

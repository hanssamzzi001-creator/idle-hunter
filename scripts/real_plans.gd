class_name RealPlans
extends RefCounted
## Floors drawn after real building plans, at a real scale (M px per
## meter; a door is about 1.1 m). No real building or brand: each plan
## is the common type of its building, with the room sizes, corridor
## widths, stair cores and entrances such buildings have.
##  apartment  corridor type (units in a row on an open corridor, stairs
##             at both ends, lifts by the entrance) or tower type (two to
##             four units around one stair and lift lobby). Each unit is
##             the usual 84 m2 4-bay plan: entry, living room between the
##             master bedroom and two bedrooms, kitchen at the front,
##             bathroom, small room, utility hall and a balcony across.
##  office     a central core (two stairs, lift lobby, restrooms, pantry)
##             ringed by open-plan office floor, meeting rooms and
##             executive offices along the window side, lobby in front.
##  warehouse  a logistics centre (rack floor, loading docks, office
##             block, cold rooms) or a supermarket (aisles, checkouts by
##             the door, fridges along the walls, stock rooms at the back).
##  hospital   a ward: double-loaded corridor, six-bed rooms, nurse
##             station by the lifts, treatment, linen and sluice rooms,
##             stairs at the end.
##  school     a single-loaded corridor: classrooms in a row on the
##             window side, stairs and restrooms at the ends, staff room,
##             office and nurse's room by the central entrance.
##  parking    basement car park (plan PARKING): column grid, marked
##             bays, drive aisles, ramp, plant rooms, stair core.

const M := 80.0  # px per meter while laying out
## Then everything shrinks by this, to 60 px per real meter. The survivor
## is drawn at 60% of a person (1.11 m ~ 93 px tall), so 60 px/m keeps
## rooms and cars in step with them, with doors a bit wider than real as
## games usually make them.
const SCALE := 0.75
const PARKING := 7

## Variant names, for debug output.
const VARIANTS := {
	0: ["복도식 아파트", "계단식 아파트"], 1: ["중심 코어 사무실"], 2: ["물류센터", "마트"],
	3: ["병원 병동"], 4: ["편복도 학교"],
}

## Debug: "-- variant N".
static var force_variant := -1


static func generate(theme: int, g: float, seed_value: int, parking := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var t: Dictionary = MapGen.THEMES[theme]
	var b := {
		"rooms": [], "kinds": [], "links": [], "rng": rng, "t": t,
		"counts": {"_i": 0}, "furn": [], "solids": [], "polys": [], "decals": [],
		"boss": [], "name": t["name"],
	}
	g = clampf(g, 0.0, 1.0)
	if parking:
		_parking(b, g)
		return _finish(b, PARKING)
	var vs: Array = VARIANTS[theme]
	var v := force_variant if force_variant >= 0 else rng.randi() % vs.size()
	v = clampi(v, 0, vs.size() - 1)
	b["variant"] = vs[v]
	match theme:
		0:
			if v == 0:
				_apt_corridor(b, g)
			else:
				_apt_tower(b, g)
		1: _office(b, g)
		2:
			if v == 0:
				_logistics(b, g)
			else:
				_mart(b, g)
		3: _hospital(b, g)
		_: _school(b, g)
	return _finish(b, 6)


# --- Helpers -------------------------------------------------------------------

static func _m(v: float) -> float:
	return MapGen._snap(v * M)


## Meters rounded to whole 10 px steps, so sums of lengths stay exact.
static func _q(v: float) -> float:
	return roundf(v * M / 10.0) * 10.0 / M


## Stretches spec lengths to fill `total` m exactly (the last takes the rest).
static func _fill(specs: Array, total: float) -> void:
	var sum := 0.0
	for sp in specs:
		sum += float(sp[1])
	var used := 0.0
	for k in specs.size():
		if k == specs.size() - 1:
			specs[k][1] = total - used
		else:
			specs[k][1] = _q(float(specs[k][1]) * total / sum)
			used += float(specs[k][1])


## A rect in meters (x, y, w, h) to px.
static func _rm(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(_m(x), _m(y), _m(x + w) - _m(x), _m(y + h) - _m(y))


## Adds a room with its door on the wall it shares with its parent, at
## `at` (0..1) along that wall.
static func _room(b: Dictionary, r: Rect2, name: String, floor: String, parent: int, kind := "side", at := 0.5, door_at := Vector2.INF) -> int:
	var door := Vector2(-1, -1)
	if door_at != Vector2.INF:
		door = door_at
	elif parent >= 0:
		var s := MapPlans._shared(r, b["rooms"][parent][0])
		if s.is_empty():
			push_error("RealPlans: %s does not touch its parent" % name)
			return -1
		var lo: float = s[2] + 60.0
		var hi: float = s[3] - 60.0
		var p := MapGen._snap(lerpf(lo, hi, at)) if hi > lo else MapGen._snap((s[2] + s[3]) / 2.0)
		door = Vector2(s[1], p) if s[0] else Vector2(p, s[1])
	b["rooms"].append([r, name, floor, door, parent])
	b["kinds"].append(kind)
	return b["rooms"].size() - 1


## The entrance (index 0) and the room it opens into (index 1).
static func _start(b: Dictionary, ent: Rect2, ent_name: String, hall: Rect2, hall_name: String, hall_floor: String, hall_kind := "hall") -> int:
	var s := MapPlans._shared(ent, hall)
	var p := MapGen._snap((s[2] + s[3]) / 2.0)
	b["rooms"].append([ent, ent_name, "tile", Vector2(s[1], p) if s[0] else Vector2(p, s[1]), 1])
	b["kinds"].append("entrance")
	b["rooms"].append([hall, hall_name, hall_floor, Vector2(-1, -1), -1])
	b["kinds"].append(hall_kind)
	return 1


## An extra opening between two rooms that share a wall: width < 0 opens
## most of the wall (open-plan), otherwise a doorway of that width.
static func _link(b: Dictionary, a: int, c: int, width := -1.0, at := 0.5) -> void:
	var s := MapPlans._shared(b["rooms"][a][0], b["rooms"][c][0])
	if s.is_empty():
		return
	var len: float = s[3] - s[2]
	var w := MapGen._snap(len - 60.0) if width < 0.0 else width
	if w < 80.0 or w > len - 20.0:
		return
	var lo: float = s[2] + 10.0 + w / 2.0
	var hi: float = s[3] - 10.0 - w / 2.0
	var p := MapGen._snap(lerpf(lo, hi, at))
	b["links"].append([Vector2(s[1], p) if s[0] else Vector2(p, s[1]), s[0], w, true])


static func _furn(b: Dictionary, room: int, r: Rect2, h: float, look := "") -> void:
	b["furn"].append([room, r, h, look])


static func _decal(b: Dictionary, room: int, r: Rect2, kind: String) -> void:
	b["decals"].append([room, r, kind, 0.0])


## Rooms side by side along a line: specs [name, length m, floor, kind];
## `place` turns (start px, length px) into the room's rect.
static func _strip_rooms(b: Dictionary, parent: int, specs: Array, start: float, place: Callable, at := 0.5) -> Array[int]:
	var out: Array[int] = []
	var p := start
	for sp in specs:
		var ln := _m(float(sp[1]))
		var r: Rect2 = place.call(p, ln)
		var k: String = sp[3] if sp.size() > 3 else "side"
		out.append(_room(b, r, sp[0], sp[2], parent, k, at))
		p += ln
	return out


# --- Apartment -----------------------------------------------------------------
# The 84 m2 4-bay unit, 12 m wide x 10.2 m deep, in unit meters: u across,
# v away from the corridor (front door at v = 0).
const UNIT_W := 12.0
const UNIT_D := 10.2
const UNIT := [
	# name, u0, v0, u1, v1, parent (index in this list, -1 = corridor), floor
	["현관", 5.0, 0.0, 7.0, 3.4, -1, "tile"],
	["거실", 5.0, 3.4, 9.4, 8.8, 0, "wood"],
	["주방", 7.0, 0.0, 12.0, 3.4, 1, "tile"],
	# The master bedroom's door sits near the entry end of its wall,
	# leaving the long wall free for the TV.
	["안방", 9.4, 3.4, 12.0, 8.8, 1, "wood", [9.4, 4.2]],
	["복도", 0.0, 3.4, 5.0, 5.0, 1, "wood"],
	["욕실", 3.0, 0.0, 5.0, 3.4, 4, "tile"],
	["작은방", 0.0, 0.0, 3.0, 3.4, 4, "wood"],
	["침실", 2.5, 5.0, 5.0, 8.8, 4, "wood"],
	["아이방", 0.0, 5.0, 2.5, 8.8, 4, "wood"],
	["발코니", 0.0, 8.8, 12.0, 10.2, 1, "concrete"],
]


## One unit. origin: the corridor-side corner at u = 0; ax: the u
## direction; av: the v direction (away from the corridor), both unit
## axis vectors. Returns the master bedroom's index.
static func _unit(b: Dictionary, no: int, origin: Vector2, ax: Vector2, av: Vector2, corridor: int, flip: bool) -> int:
	var idx: Array[int] = []
	for e in UNIT:
		var u0: float = e[1]
		var u1: float = e[3]
		if flip:
			var t := UNIT_W - u1
			u1 = UNIT_W - u0
			u0 = t
		var p0: Vector2 = origin + ax * _m(u0) + av * _m(e[2])
		var p1: Vector2 = origin + ax * _m(u1) + av * _m(e[4])
		var r := Rect2(Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)), (p1 - p0).abs())
		var par: int = corridor if int(e[5]) < 0 else idx[int(e[5])]
		var door := Vector2.INF
		if e.size() > 7:
			var du: float = e[7][0]
			if flip:
				du = UNIT_W - du
			door = (origin + ax * _m(du) + av * _m(e[7][1])).snapped(Vector2(10, 10))
		var name: String = e[0]
		if name == "현관":
			name = "%d호 현관" % no
		var kind := "unit"
		if name in ["복도", "발코니"] or name.ends_with("현관"):
			kind = "small"
		idx.append(_room(b, r, name, e[6], par, kind, 0.5, door))
	# Master bedroom opens onto the balcony too.
	_link(b, idx[3], idx[9], 90.0)
	b["boss"].append(idx[3])
	return idx[3]


## 복도식: units in a row on an open corridor, stairs at both ends, lift
## lobby and caretaker's office by the entrance.
static func _apt_corridor(b: Dictionary, g: float) -> void:
	var n := 2 + int(roundf(2.0 * g))
	var sw := 3.0
	var cw := 2.2
	var len_m := sw * 2.0 + n * UNIT_W
	var mid := MapGen._snap(_m(len_m) / 2.0)
	var hall := _start(b, Rect2(mid - _m(2.0), _m(cw), _m(4.0), _m(3.2)), "공동 현관",
			_rm(0, 0, len_m, cw), "공용 복도", "concrete")
	for k in n:
		var x0 := sw + k * UNIT_W
		var flip := k % 2 == 1
		var origin := Vector2(_m(x0), 0.0)
		_unit(b, 101 + k, origin, Vector2(1, 0), Vector2(0, -1), hall, flip)
	_room(b, _rm(0, -5.5, sw, 5.5), "계단실", "concrete", hall, "stairs")
	_room(b, _rm(len_m - sw, -5.5, sw, 5.5), "계단실 2", "concrete", hall, "stairs")
	# Lift lobby left of the entrance, caretaker's office right of it.
	var ent: Rect2 = b["rooms"][0][0]
	_room(b, Rect2(ent.position.x - _m(3.4), ent.position.y, _m(3.4), ent.size.y), "엘리베이터 홀", "tile", hall, "lift")
	_room(b, Rect2(ent.end.x, ent.position.y, _m(3.0), ent.size.y), "관리 사무소", "tile", hall, "side")


## 계단식 (tower): one stair and lift lobby, units on both sides of it.
static func _apt_tower(b: Dictionary, g: float) -> void:
	var rows := 1 if g < 0.4 else 2
	var cw := 3.2
	var hl := rows * UNIT_W
	var hall := _start(b, _rm(-0.4, 0, 4.0, 3.2), "공동 현관", _rm(0, -hl, cw, hl), "계단·엘리베이터 홀", "tile")
	var no := 101
	for r in rows:
		var y0 := _m(-(r + 1) * UNIT_W)
		# Left unit: v runs -x from the lobby wall, u runs down the lobby.
		_unit(b, no, Vector2(0, y0), Vector2(0, 1), Vector2(-1, 0), hall, r % 2 == 0)
		_unit(b, no + 1, Vector2(_m(cw), y0), Vector2(0, 1), Vector2(1, 0), hall, r % 2 == 1)
		no += 2
	_room(b, _rm(0, -hl - 5.0, cw, 5.0), "계단실", "concrete", hall, "stairs")
	# Two lifts against the lobby wall near the stairs.
	var top := _m(-hl)
	for k in 2:
		_furn(b, hall, Rect2(_m(cw) - 70.0, top + 60.0 + k * 130.0, 50.0, 110.0), 1.4, "lift")


# --- Office --------------------------------------------------------------------

static func _office(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var d := _q(6.0 + 1.0 * g)  # open-plan depth from the core to the windows
	var cw := _q(13.0 + 4.0 * g)
	var ch := _q(7.0 + 1.5 * g)
	var w := cw + 2.0 * d
	var hall := _start(b, _rm(w / 2.0 - 2.5, 0, 5.0, 3.2), "로비", _rm(0, -d, w, d), "업무 공간", "tile", "open")
	var left := _room(b, _rm(0, -d - ch, d, ch), "업무 공간 2", "tile", hall, "open")
	var right := _room(b, _rm(w - d, -d - ch, d, ch), "업무 공간 3", "tile", hall, "open")
	var top := _room(b, _rm(0, -2.0 * d - ch, w, d), "업무 공간 4", "tile", left, "open")
	_link(b, hall, left)
	_link(b, hall, right)
	_link(b, top, left)
	_link(b, top, right)
	# The core: stairs, lift lobby and stairs facing the front; restrooms
	# and pantry facing the back.
	var cy := -d - ch
	var half := _q(ch / 2.0)
	var lift_w := cw - 6.0
	_strip_rooms(b, hall, [["계단실", 3.0, "concrete", "stairs"], ["엘리베이터 홀", lift_w, "tile", "lift"], ["계단실 2", 3.0, "concrete", "stairs"]],
			_m(d), func(p: float, l: float) -> Rect2: return Rect2(p, _m(cy + half), l, _m(-d) - _m(cy + half)))
	_strip_rooms(b, top, [["남자 화장실", 4.0, "tile"], ["탕비실", cw - 8.0, "tile"], ["여자 화장실", 4.0, "tile"]],
			_m(d), func(p: float, l: float) -> Rect2: return Rect2(p, _m(cy), l, _m(cy + half) - _m(cy)))
	# Window side at the back: meeting rooms and executive offices.
	var specs: Array = [["회의실", 5.0, "wood"], ["임원실", 4.5, "wood"], ["사장실", 6.0, "wood", "boss"], ["자료실", 3.5, "tile"], ["회의실 2", 4.5, "wood"]]
	if rng.randf() < 0.5:
		specs.reverse()
	var sum := 0.0
	var fit: Array = []
	for sp in specs:
		if sum + float(sp[1]) <= w:
			fit.append(sp)
			sum += float(sp[1])
	_fill(fit, w)
	var ids := _strip_rooms(b, top, fit, 0.0, func(p: float, l: float) -> Rect2: return Rect2(p, _m(-2.0 * d - ch - 4.5), l, _m(-2.0 * d - ch) - _m(-2.0 * d - ch - 4.5)))
	for i in ids:
		if b["kinds"][i] == "boss":
			b["boss"].append(i)
	# Round columns in the open floor, on the structural grid (~8 m).
	for band in [hall, top]:
		var r: Rect2 = b["rooms"][band][0]
		var x := r.position.x + _m(8.0)
		while x < r.end.x - _m(4.0):
			if absf(x - _m(w / 2.0)) > _m(2.5):
				b["polys"].append([_circle(Vector2(x, r.get_center().y), 26.0), 3.0, band])
			x += _m(8.0)


static func _circle(c: Vector2, rad: float, n := 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n:
		pts.append(c + Vector2.from_angle(TAU * k / n) * rad)
	return pts


# --- Hospital ward -------------------------------------------------------------

static func _hospital(b: Dictionary, g: float) -> void:
	var cw := 2.8
	var depth := 6.5
	var len_m := _q(26.0 + 14.0 * g)
	var hall := _start(b, _rm(cw / 2.0 - 2.0, 0, 4.0, 3.2), "엘리베이터 홀", _rm(0, -len_m, cw, len_m), "병동 복도", "tile")
	var n_rooms := int((len_m - 10.0) / 6.0)
	var left: Array = [["간호사 스테이션", 6.0, "tile", "station"], ["처치실", 4.0, "tile"]]
	var right: Array = [["상담실", 4.0, "wood"], ["1인실", 4.5, "tile"]]
	var no := 1
	for k in n_rooms:
		var sp := ["병실 %d" % no, 6.0, "tile"]
		no += 1
		if k % 2 == 0:
			left.append(sp)
		else:
			right.append(sp)
	left.append_array([["오물실", 3.0, "tile"], ["린넨실", 3.0, "tile"]])
	right.append_array([["격리실", 5.0, "tile", "boss"], ["화장실", 4.0, "tile"]])
	var lt := 0.0
	var rt := 0.0
	for sp in left:
		lt += float(sp[1])
	for sp in right:
		rt += float(sp[1])
	# Fill each side to the corridor's length: the last ward grows.
	var place_side := func(specs: Array, total: float, x: float) -> Array[int]:
		while total > len_m and specs.size() > 3:
			total -= float(specs[specs.size() - 3][1])
			specs.remove_at(specs.size() - 3)
		var extra := len_m - total
		specs[specs.size() - 3][1] = float(specs[specs.size() - 3][1]) + extra
		return _strip_rooms(b, hall, specs, 0.0, func(p: float, l: float) -> Rect2: return Rect2(_m(x), -p - l, _m(depth), l))
	var lids: Array[int] = place_side.call(left, lt, -depth)
	var rids: Array[int] = place_side.call(right, rt, cw)
	# The nurse station is open to the corridor over a counter.
	_link(b, lids[0], hall, -1.0)
	for i in lids + rids:
		if b["kinds"][i] == "boss":
			b["boss"].append(i)
	_room(b, _rm(0, -len_m - 4.5, cw, 4.5), "계단실", "concrete", hall, "stairs")
	# Day room across the end, next to the stairs.
	var end_y := -len_m
	_room(b, _rm(-depth, end_y - 4.5, depth, 4.5), "환자 휴게실", "wood", lids[lids.size() - 1], "side")
	_room(b, _rm(cw, end_y - 4.5, depth, 4.5), "직원 휴게실", "wood", rids[rids.size() - 1], "side")


# --- School --------------------------------------------------------------------

static func _school(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var n := 3 + int(roundf(2.0 * g))
	var cw := 2.7
	var cls_w := 9.0
	var cls_d := 7.5
	var len_m := 3.5 + n * cls_w + 4.0
	var mid := len_m / 2.0
	var hall := _start(b, _rm(mid - 2.0, cw, 4.0, 6.0), "중앙 현관", _rm(0, 0, len_m, cw), "복도", "wood")
	var grade := 1 + rng.randi() % 3
	var specs: Array = [["계단실", 3.5, "concrete", "stairs"]]
	var special := ["과학실", "음악실", "컴퓨터실"]
	for k in n:
		if n >= 4 and k == n - 1:
			specs.append([special[rng.randi() % special.size()], cls_w, "wood", "boss"])
		else:
			specs.append(["%d학년 %d반" % [grade, k + 1], cls_w, "wood", "boss" if k == n - 1 else "side"])
	specs.append(["화장실", 4.0, "tile"])
	if rng.randf() < 0.5:
		specs.reverse()
	var ids := _strip_rooms(b, hall, specs, 0.0, func(p: float, l: float) -> Rect2: return Rect2(p, _m(-cls_d), l, _m(cls_d)), 0.2)
	for i in ids:
		if b["kinds"][i] == "boss":
			b["boss"].append(i)
	# Below the corridor, out from the entrance: staff room, office,
	# nurse's room, broadcast room.
	var ent: Rect2 = b["rooms"][0][0]
	var below_l: Array = [["교무실", 8.0, "wood"], ["화장실 2", 4.0, "tile"], ["창고", 4.0, "concrete"]]
	var below_r: Array = [["행정실", 5.0, "wood"], ["보건실", 5.0, "tile"], ["방송실", 4.0, "wood"]]
	var x := ent.position.x
	for sp in below_l:
		var ln := _m(float(sp[1]))
		if x - ln < 0.0:
			break
		_room(b, Rect2(x - ln, _m(cw), ln, ent.size.y), sp[0], sp[2], hall)
		x -= ln
	x = ent.end.x
	for sp in below_r:
		var ln := _m(float(sp[1]))
		if x + ln > _m(len_m):
			break
		_room(b, Rect2(x, _m(cw), ln, ent.size.y), sp[0], sp[2], hall)
		x += ln


# --- Warehouse: logistics centre and supermarket ---------------------------------

static func _logistics(b: Dictionary, g: float) -> void:
	var w := _q(22.0 + 8.0 * g)
	var h := _q(16.0 + 6.0 * g)
	var dock_w := roundf(w * 0.55)
	var hall := _start(b, _rm(dock_w, 0, 4.0, 5.0), "사무동 출입구", _rm(0, -h, w, h), "적재 구역", "concrete", "racks")
	var ent: Rect2 = b["rooms"][0][0]
	var dock := _room(b, _rm(0, 0, dock_w, 5.0), "하역장", "concrete", hall, "dock")
	_link(b, dock, hall, -1.0)
	var x := ent.end.x
	for sp in [["사무소", 5.0, "tile"], ["휴게실", 4.0, "tile"], ["탈의실", 3.5, "tile"]]:
		var ln := _m(float(sp[1]))
		if x + ln > _m(w):
			break
		_room(b, Rect2(x, 0.0, ln, ent.size.y), sp[0], sp[2], hall)
		x += ln
	# Dock doors along the outside wall, hatched loading spots inside.
	var dr: Rect2 = b["rooms"][dock][0]
	var dx := dr.position.x + _m(1.5)
	while dx + _m(3.0) < dr.end.x - _m(1.0):
		_decal(b, dock, Rect2(dx, dr.end.y - 20.0, _m(3.0), 14.0), "paint")
		_decal(b, dock, Rect2(dx, dr.end.y - _m(3.2), _m(3.0), _m(3.0)), "hatch")
		dx += _m(4.5)
	# Cold rooms and plant room at the back.
	var specs: Array = [["냉장실", 6.0, "concrete"], ["냉동실", 6.0, "concrete", "boss"], ["포장실", 5.0, "tile"], ["기계실", 4.0, "concrete"]]
	_fill(specs, w)
	var ids := _strip_rooms(b, hall, specs, 0.0, func(p: float, l: float) -> Rect2: return Rect2(p, _m(-h - 4.5), l, _m(-h) - _m(-h - 4.5)))
	for i in ids:
		if b["kinds"][i] == "boss":
			b["boss"].append(i)


static func _mart(b: Dictionary, g: float) -> void:
	b["name"] = "마트"
	var w := _q(20.0 + 8.0 * g)
	var h := _q(14.0 + 5.0 * g)
	var ex := _q(2.0 + (w - 8.0) * (b["rng"] as RandomNumberGenerator).randf())
	var hall := _start(b, _rm(ex, 0, 4.0, 3.2), "출입구", _rm(0, -h, w, h), "매장", "tile", "store")
	var ent: Rect2 = b["rooms"][0][0]
	# A customer service desk and lockers beside the way in.
	if ent.position.x > _m(4.0):
		_room(b, Rect2(ent.position.x - _m(3.5), 0.0, _m(3.5), ent.size.y), "고객 센터", "tile", hall)
	var specs: Array = [["창고", 7.0, "concrete", "boss"], ["냉장 창고", 5.0, "concrete", "boss"], ["직원 휴게실", 4.0, "tile"], ["사무실", 4.0, "tile"]]
	if (b["rng"] as RandomNumberGenerator).randf() < 0.5:
		specs.reverse()
	_fill(specs, w)
	var ids := _strip_rooms(b, hall, specs, 0.0, func(p: float, l: float) -> Rect2: return Rect2(p, _m(-h - 4.5), l, _m(-h) - _m(-h - 4.5)))
	for i in ids:
		if b["kinds"][i] == "boss":
			b["boss"].append(i)
	_store(b, hall)


## Supermarket floor: checkout counters across the front, gondola aisles
## up the middle, fridge cases along the side walls.
static func _store(b: Dictionary, hall: int) -> void:
	var r: Rect2 = b["rooms"][hall][0]
	var ent: Rect2 = b["rooms"][0][0]
	# Checkouts: a counter 0.6 x 1.8 m every 3 m, 3 m in from the front.
	var cy := r.end.y - _m(3.6)
	var x := r.position.x + _m(2.5)
	while x + _m(1.8) < r.end.x - _m(2.5):
		if absf(x + _m(0.3) - ent.get_center().x) > _m(2.4):
			_furn(b, hall, Rect2(x, cy, _m(0.6), _m(1.8)), 0.9, "counter")
		x += _m(3.0)
	# Gondolas: 1 m deep, aisles 2.2 m, cross aisle in the middle.
	var top := r.position.y + _m(2.6)
	var bottom := cy - _m(2.4)
	var mid := (top + bottom) / 2.0
	x = r.position.x + _m(3.0)
	while x + _m(1.0) < r.end.x - _m(3.0):
		_furn(b, hall, Rect2(x, top, _m(1.0), mid - _m(1.0) - top), 1.5, "shelf")
		_furn(b, hall, Rect2(x, mid + _m(1.0), _m(1.0), bottom - mid - _m(1.0)), 1.5, "shelf")
		x += _m(3.2)
	# Fridge cases along the side walls.
	for side in 2:
		var fx := r.position.x + 18.0 if side == 0 else r.end.x - 18.0 - _m(0.9)
		var y := top
		while y + _m(2.0) < bottom:
			_furn(b, hall, Rect2(fx, y, _m(0.9), _m(2.0)), 1.6, "fridge")
			y += _m(2.1)


# --- Basement car park -----------------------------------------------------------

static func _parking(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var w := _q(22.0 + 8.0 * g)
	var bay := 2.5
	var stall := 5.0
	var aisle := 6.0
	var h := aisle + 2.0 * stall + aisle + stall
	var ex := _q(3.0 + rng.randf() * 4.0)
	var hall := _start(b, _rm(ex, 0, 4.0, 3.2), "계단실", _rm(0, -h, w, h), "주차장", "concrete", "parking")
	var ent: Rect2 = b["rooms"][0][0]
	_room(b, Rect2(ent.end.x, 0.0, _m(3.6), ent.size.y), "엘리베이터 홀", "tile", hall, "lift")
	# Ramp up at the top right, plant rooms down the right side below it.
	var ramp := _room(b, _rm(w, -h, 6.0, 8.0), "경사로", "concrete", hall, "ramp")
	var specs: Array = [["기계실", 6.0, "concrete", "boss"], ["전기실", 5.0, "concrete"], ["물탱크실", 6.0, "concrete", "boss"]]
	var ids := _strip_rooms(b, hall, specs, _m(-h + 8.5), func(p: float, l: float) -> Rect2: return Rect2(_m(w), p, _m(5.0), l))
	for i in ids:
		if b["kinds"][i] == "boss":
			b["boss"].append(i)
	_link(b, ramp, hall, -1.0)
	var rr: Rect2 = b["rooms"][ramp][0]
	_decal(b, ramp, Rect2(rr.position.x + 30.0, rr.position.y + 30.0, rr.size.x - 60.0, rr.size.y - 60.0), "hatch")
	# Bays: a single row against the top wall, a double row in the middle.
	var r: Rect2 = b["rooms"][hall][0]
	# [top, rows deep, end x]: the top row stops short of the ramp.
	var rows := [[r.position.y, 1, r.end.x - _m(7.0)], [r.position.y + _m(stall + aisle), 2, r.end.x - _m(1.0)]]
	var x0 := r.position.x + _m(1.5)
	for row in rows:
		var y: float = row[0]
		var depth := _m(stall) * int(row[1])
		var k := 0
		var x := x0
		while x + _m(bay) <= float(row[2]):
			# Bay lines.
			_decal(b, hall, Rect2(x - 3.0, y + 10.0, 6.0, depth - 20.0), "paint")
			# Columns every three bays, on the nose line between the rows;
			# the bays beside a column stay empty.
			var by_column := int(row[1]) == 2 and ((k % 3 == 0 and k > 0) or k % 3 == 2)
			for s in int(row[1]):
				var sy := y + _m(stall) * s
				if rng.randf() < 0.55 and not by_column:
					# A car 1.8 x 4.5 m at the survivor's 60% scale.
					var car := Rect2(x + (_m(bay) - 120.0) / 2.0, sy + (_m(stall) - 300.0) / 2.0, 120.0, 300.0)
					_furn(b, hall, car, 0.6, "car")
			if int(row[1]) == 2 and k % 3 == 0 and k > 0:
				b["solids"].append(Rect2(x - 25.0, y + depth / 2.0 - 25.0, 50.0, 50.0))
			k += 1
			x += _m(bay)
		_decal(b, hall, Rect2(x - 3.0, y + 10.0, 6.0, depth - 20.0), "paint")
	# Columns along the bottom drive aisle edge.
	var cx := x0 + _m(bay * 3.0)
	while cx < r.end.x - _m(2.0):
		b["solids"].append(Rect2(cx - 25.0, r.position.y + _m(stall) + 10.0, 50.0, 50.0))
		cx += _m(bay * 3.0)
	# Drive direction arrows in the aisles (pale paint bars).
	for ay in [r.position.y + _m(stall + aisle / 2.0), r.end.y - _m(aisle / 2.0)]:
		var ax := x0 + _m(2.0)
		while ax < r.end.x - _m(4.0):
			_decal(b, hall, Rect2(ax, ay - 4.0, _m(1.6), 8.0), "paint")
			ax += _m(6.0)


# --- Finish ----------------------------------------------------------------------

static func _finish(b: Dictionary, plan: int) -> Dictionary:
	var rng: RandomNumberGenerator = b["rng"]
	var rooms: Array = b["rooms"]
	var kinds: Array = b["kinds"]
	# Boss: of the candidates, the one farthest along the way in.
	var far := {}
	for i in rooms.size():
		var dist := 0.0
		var k := i
		while k > 0 and int(rooms[k][4]) >= 0:
			var p := int(rooms[k][4])
			dist += (rooms[k][0] as Rect2).get_center().distance_to((rooms[p][0] as Rect2).get_center())
			k = p
		far[i] = dist
	var cands: Array = b["boss"]
	if cands.is_empty():
		for i in rooms.size():
			if kinds[i] in ["side", "unit"]:
				cands.append(i)
	var boss: int = cands[0]
	for i in cands:
		if float(far[i]) > float(far[boss]):
			boss = i
	# Furniture: rooms by name; open floors by kind.
	var furniture: Array = b["furn"]
	var links: Array = b["links"]
	for i in rooms.size():
		match kinds[i]:
			"racks":
				MapPlans._rack_rows(b, i, furniture)
			"hall", "store", "parking", "ramp":
				pass
			"dock":
				_dock_props(b, i, furniture)
			_:
				RoomFurnish.furnish(rooms, i, furniture, rng, _link_points(links, rooms[i][0]))
	# Move everything so the map starts at (20, 20).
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
	var out_links: Array = []
	for l in links:
		out_links.append([l[0] + shift, l[1], l[2], true])
	var solids: Array = []
	for s in b["solids"]:
		solids.append(Rect2((s as Rect2).position + shift, (s as Rect2).size))
	var polys: Array = []
	for pl in b["polys"]:
		var pts := PackedVector2Array()
		for q in pl[0]:
			pts.append(q + shift)
		polys.append([pts, pl[1], pl[2]])
	var decals: Array = []
	for d in b["decals"]:
		decals.append([d[0], Rect2((d[1] as Rect2).position + shift, (d[1] as Rect2).size), d[2], d[3]])
	var weights: Array = []
	for i in rooms.size():
		var a := (rooms[i][0] as Rect2).get_area()
		var wgt := 1
		if i == 0 or i == boss or kinds[i] in ["stairs", "lift", "small", "ramp"] or a < 60000.0:
			wgt = 0
		elif kinds[i] in ["hall", "open", "racks", "store", "parking", "dock"]:
			wgt = 2
		weights.append(wgt)
	# Plans are laid out at M px per meter so the furniture fits, then the
	# whole floor shrinks to the game's scale next to the survivor.
	_scale_all(rooms, furniture, out_links, solids, polys, decals, SCALE)
	bounds = Rect2(bounds.position * SCALE, bounds.size * SCALE)
	var br: Rect2 = rooms[boss][0]
	var boss_at := _clear_spot(br, boss, furniture, solids)
	var name: String = b["name"]
	return {
		"name": name,
		"variant": b.get("variant", "지하주차장"),
		"size": ((bounds.size + Vector2(40, 40)) / 10.0).ceil() * 10.0,
		"rooms": rooms,
		"weights": weights,
		"boss": boss_at,
		"boss_room": boss,
		"furniture": furniture,
		"links": out_links,
		"solids": solids,
		"polys": polys,
		"decals": decals,
		"plan": plan,
		"real": true,
	}


static func _sc(v: Vector2, k: float) -> Vector2:
	return (v * k).snapped(Vector2(10, 10))


static func _sc_rect(r: Rect2, k: float) -> Rect2:
	var a := _sc(r.position, k)
	return Rect2(a, _sc(r.end, k) - a)


static func _sc_free(r: Rect2, k: float) -> Rect2:
	return Rect2((r.position * k).snapped(Vector2(2, 2)), (r.size * k).snapped(Vector2(2, 2)))


static func _scale_all(rooms: Array, furniture: Array, links: Array, solids: Array, polys: Array, decals: Array, k: float) -> void:
	var off := Vector2(20, 20)
	for r in rooms:
		r[0] = _sc_rect(r[0], k)
		if r[3] != Vector2(-1, -1):
			r[3] = _sc(r[3], k)
	for f in furniture:
		f[1] = _sc_free(f[1], k)
	for l in links:
		l[0] = _sc(l[0], k)
		l[2] = maxf(snappedf(float(l[2]) * k, 10.0), 90.0)
	for i in solids.size():
		solids[i] = _sc_free(solids[i], k)
	for pl in polys:
		var pts := PackedVector2Array()
		for q in pl[0]:
			pts.append(q * k)
		pl[0] = pts
	for d in decals:
		d[1] = _sc_free(d[1], k)
	# Keep the floor's corner where it was.
	var shift := off - off * k
	shift = shift.snapped(Vector2(10, 10))
	for r in rooms:
		r[0] = Rect2((r[0] as Rect2).position + shift, (r[0] as Rect2).size)
		if r[3] != Vector2(-1, -1):
			r[3] = r[3] + shift
	for f in furniture:
		f[1] = Rect2((f[1] as Rect2).position + shift, (f[1] as Rect2).size)
	for l in links:
		l[0] = l[0] + shift
	for i in solids.size():
		solids[i] = Rect2((solids[i] as Rect2).position + shift, (solids[i] as Rect2).size)
	for pl in polys:
		var pts := PackedVector2Array()
		for q in pl[0]:
			pts.append(q + shift)
		pl[0] = pts
	for d in decals:
		d[1] = Rect2((d[1] as Rect2).position + shift, (d[1] as Rect2).size)


## The spot nearest a room's middle with nothing within 50 px.
static func _clear_spot(r: Rect2, room: int, furniture: Array, solids: Array) -> Vector2:
	var best := r.get_center()
	var best_d := INF
	var inner := r.grow(-50.0)
	var y := inner.position.y
	while y <= inner.end.y:
		var x := inner.position.x
		while x <= inner.end.x:
			var p := Vector2(x, y)
			var ok := true
			for f in furniture:
				if int(f[0]) == room and float(f[2]) >= 0.05 and (f[1] as Rect2).grow(50.0).has_point(p):
					ok = false
					break
			for sr in solids:
				if (sr as Rect2).grow(50.0).has_point(p):
					ok = false
			var d := p.distance_to(r.get_center())
			if ok and d < best_d:
				best = p
				best_d = d
			x += 20.0
		y += 20.0
	return best


## Points along the openings that touch a room, kept clear of furniture.
static func _link_points(links: Array, r: Rect2) -> Array:
	var out: Array = []
	for l in links:
		var c: Vector2 = l[0]
		if not r.grow(2.0).has_point(c):
			continue
		var along := Vector2(0, 1) if l[1] else Vector2(1, 0)
		var n := int(float(l[2]) / 60.0)
		for k in range(-n / 2, n / 2 + 1):
			out.append(c + along * 60.0 * k)
	return out


## Pallets and boxes in the loading bay, clear of the dock spots' middle.
static func _dock_props(b: Dictionary, i: int, furniture: Array) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var r: Rect2 = b["rooms"][i][0]
	var keep := _link_points(b["links"], r)
	for k in 6:
		var sz := Vector2(_m(1.2), _m(1.0))
		var p := Vector2(rng.randf_range(r.position.x + 40.0, r.end.x - 40.0 - sz.x), r.position.y + _m(0.4) + rng.randf_range(0, _m(1.0)))
		var fr := Rect2(p.snapped(Vector2(10, 10)), sz)
		var ok := true
		for q in keep:
			if fr.grow(70.0).has_point(q):
				ok = false
		for d in MapGen._doors_of(b["rooms"], i):
			if fr.grow(90.0).has_point(d):
				ok = false
		if ok and MapGen._fits(fr, r, [], furniture, 40.0):
			furniture.append([i, fr, 0.5, "pallet"])

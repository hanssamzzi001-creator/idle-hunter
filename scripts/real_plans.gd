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
## Ground around the building (before SCALE).
const MARGIN := 160.0
const PARKING := 7
## Several buildings around an outdoor yard (단지).
const COMPLEX := 8
## Less bare ground round a complex: its fence is the edge of the site.
const MARGIN_COMPLEX := 100.0
## Rooms joined room to room with loops, no big hall (MazePlans).
const MAZE := 9

## Variant names, for debug output.
const VARIANTS := {
	0: ["복도식 아파트", "계단식 아파트"], 1: ["중심 코어 사무실", "ㄱ자 사무실"], 2: ["물류센터", "마트"],
	3: ["병원 병동"], 4: ["편복도 학교"],
}

## Debug: "-- variant N".
static var force_variant := -1


static func generate(theme: int, g: float, seed_value: int, parking := false, complex := false, maze := false, variant := -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := _blank(theme, rng)
	g = clampf(g, 0.0, 1.0)
	if parking:
		_parking(b, g)
		return _finish(b, PARKING)
	if maze:
		MazePlans.build(b, theme, g)
		b["variant"] = "방 연결형"
		return _finish(b, MAZE)
	var vs: Array = VARIANTS[theme]
	var v := force_variant if force_variant >= 0 else (variant if variant >= 0 else rng.randi() % vs.size())
	v = clampi(v, 0, vs.size() - 1)
	if complex:
		# The main building small, so the yard and a second building fit;
		# a few tries, as outlines vary.
		for k in 8:
			rng.seed = seed_value + k * 1013
			b = _blank(theme, rng)
			# Main building: rooms joined room to room (no big hall).
			MazePlans.build(b, theme, g * 0.5)
			b["variant"] = "방 연결형"
			if _complex(b, theme, v, g):
				b["margin"] = MARGIN_COMPLEX
				return _finish(b, COMPLEX)
		# No fit: the plain plan instead.
		rng.seed = seed_value
		b = _blank(theme, rng)
	_main(b, theme, v, g)
	return _finish(b, 6)


## A floor from Blueprints.
static func blueprint(id: String, g: float, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := _blank(int(Blueprints.TYPES[id][1]), rng)
	Blueprints.build(b, id, clampf(g, 0.0, 1.0))
	return _finish(b, Blueprints.PLAN)


static func _blank(theme: int, rng: RandomNumberGenerator) -> Dictionary:
	var t: Dictionary = MapGen.THEMES[theme]
	return {
		"rooms": [], "kinds": [], "links": [], "rng": rng, "t": t,
		"counts": {"_i": 0}, "furn": [], "solids": [], "polys": [], "decals": [],
		"boss": [], "name": t["name"], "outdoor": [],
	}


static func _main(b: Dictionary, theme: int, v: int, g: float) -> void:
	var vs: Array = VARIANTS[theme]
	b["variant"] = vs[v]
	match theme:
		0:
			if v == 0:
				_apt_corridor(b, g)
			else:
				_apt_tower(b, g)
		1:
			if v == 0:
				_office(b, g)
			else:
				_office_l(b, g)
		2:
			if v == 0:
				_logistics(b, g)
			else:
				_mart(b, g)
		3: _hospital(b, g)
		_: _school(b, g)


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
	["복도", 0.0, 3.4, 5.0, 5.2, 1, "wood"],
	["욕실", 3.0, 0.0, 5.0, 3.4, 4, "tile"],
	["작은방", 0.0, 0.0, 3.0, 3.4, 4, "wood"],
	["침실", 2.5, 5.2, 5.0, 8.8, 4, "wood"],
	["아이방", 0.0, 5.2, 2.5, 8.8, 4, "wood"],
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
	var rng: RandomNumberGenerator = b["rng"]
	var sw := 3.0
	var cw := 2.2
	# 꺾인 판상형 (ㄱ): a second run of units up a corridor at one end.
	var bent := rng.randf() < 0.65
	var n := (1 + int(g > 0.3)) if bent else 2 + int(roundf(1.5 * g))
	var n2 := 1 + int(g > 0.6)
	var right := rng.randf() < 0.5
	var len_m := sw + n * UNIT_W + (0.0 if bent else sw)
	var x_off := 0.0
	if bent and not right:
		# Mirror: the bend at the left end, stairs at the right.
		x_off = 0.0
	b["variant"] = "꺾인 복도식 아파트" if bent else "복도식 아파트"
	var mid := MapGen._snap(_m(len_m) / 2.0)
	var hall := _start(b, Rect2(mid - _m(2.0), _m(cw), _m(4.0), _m(3.2)), "공동 현관",
			_rm(0, 0, len_m, cw), "공용 복도", "concrete")
	var no := 101
	var x0 := sw if (not bent or right) else 0.0
	for k in n:
		_unit(b, no, Vector2(_m(x0 + k * UNIT_W), 0.0), Vector2(1, 0), Vector2(0, -1), hall, k % 2 == 1)
		no += 1
	if not bent or right:
		_room(b, _rm(0, -5.5, sw, 5.5), "계단실", "concrete", hall, "stairs")
	if not bent or not right:
		_room(b, _rm(len_m - sw, -5.5, sw, 5.5), "계단실 2", "concrete", hall, "stairs")
	if bent:
		# Corridor up from the free end, units on its outer side.
		var wl := n2 * UNIT_W
		var wx := len_m if right else -cw
		var wing := _room(b, _rm(wx, cw - wl, cw, wl), "공용 복도 2", "concrete", hall, "wing")
		_link(b, wing, hall, -1.0)
		for k in n2:
			var y0 := _m(cw - (k + 1) * UNIT_W)
			if right:
				_unit(b, no, Vector2(_m(wx + cw), y0), Vector2(0, 1), Vector2(1, 0), wing, k % 2 == 0)
			else:
				_unit(b, no, Vector2(_m(wx), y0), Vector2(0, 1), Vector2(-1, 0), wing, k % 2 == 1)
			no += 1
		_room(b, _rm(wx, cw - wl - 5.0, cw, 5.0), "계단실 3", "concrete", wing, "stairs")
	# Lift lobby left of the entrance, caretaker's office right of it.
	var ent: Rect2 = b["rooms"][0][0]
	_room(b, Rect2(ent.position.x - _m(3.4), ent.position.y, _m(3.4), ent.size.y), "엘리베이터 홀", "tile", hall, "lift")
	_room(b, Rect2(ent.end.x, ent.position.y, _m(3.0), ent.size.y), "관리 사무소", "tile", hall, "side")


## 계단식 (tower): one stair and lift lobby, units on both sides of it,
## one side set back half a room (the stepped outline of tower blocks).
static func _apt_tower(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var rows := 1 if g < 0.4 else 2
	var cw := 3.2
	var off := 4.0 if rng.randf() < 0.75 else 0.0
	var left_low := rng.randf() < 0.5
	var hl := rows * UNIT_W + off
	b["variant"] = "엇갈린 탑상형 아파트" if off > 0.0 else "계단식 아파트"
	var hall := _start(b, _rm(-0.4, 0, 4.0, 3.2), "공동 현관", _rm(0, -hl, cw, hl), "계단·엘리베이터 홀", "tile")
	var no := 101
	for r in rows:
		var yl := -(r + 1) * UNIT_W - (0.0 if left_low else off)
		var yr := -(r + 1) * UNIT_W - (off if left_low else 0.0)
		# Left unit: v runs -x from the lobby wall, u runs down the lobby.
		_unit(b, no, Vector2(0, _m(yl)), Vector2(0, 1), Vector2(-1, 0), hall, r % 2 == 0)
		_unit(b, no + 1, Vector2(_m(cw), _m(yr)), Vector2(0, 1), Vector2(1, 0), hall, r % 2 == 1)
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


## ㄱ자 사무실: two open-plan wings at right angles, the core in the inner
## corner, private offices along the outer edges.
static func _office_l(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var d := 7.5
	var w := _q(22.0 + 5.0 * g)
	var hb := _q(14.0 + 5.0 * g)
	var hall := _start(b, _rm(_q(w * 0.6), 0, 5.0, 3.2), "로비", _rm(0, -d, w, d), "업무 공간", "tile", "open")
	var wing := _room(b, _rm(0, -d - hb, d, hb), "업무 공간 2", "tile", hall, "open")
	_link(b, wing, hall, -1.0)
	# Core in the inner corner.
	_room(b, _rm(d, -d - 3.5, 5.0, 3.5), "엘리베이터 홀", "tile", hall, "lift")
	_room(b, _rm(d + 5.0, -d - 3.5, 3.0, 3.5), "계단실", "concrete", hall, "stairs")
	_room(b, _rm(d, -d - 7.0, 8.0, 3.5), "탕비실", "tile", wing, "side")
	# Offices along the top of the low wing, right of the core.
	var top: Array = [["화장실", 4.0, "tile"], ["회의실", 5.0, "wood"], ["회의실 2", 5.0, "wood"]]
	_fill(top, w - d - 8.0)
	_strip_rooms(b, hall, top, _m(d + 8.0), func(p: float, l: float) -> Rect2: return Rect2(p, _m(-d - 4.5), l, _m(-d) - _m(-d - 4.5)))
	# Executive offices down the outer side of the tall wing.
	var side: Array = [["사장실", 6.0, "wood", "boss"], ["임원실", 4.5, "wood"], ["회의실 3", 4.5, "wood"]]
	if rng.randf() < 0.5:
		side.reverse()
	_fill(side, hb)
	var ids := _strip_rooms(b, wing, side, _m(-d - hb), func(p: float, l: float) -> Rect2: return Rect2(_m(-4.5), p, _m(4.5), l))
	for i in ids:
		if b["kinds"][i] == "boss":
			b["boss"].append(i)
	# Server room and second stairs capping the tall wing.
	var cap: Array = [["서버실", 4.0, "tile"], ["계단실 2", 3.5, "concrete", "stairs"]]
	_fill(cap, d)
	_strip_rooms(b, wing, cap, 0.0, func(p: float, l: float) -> Rect2: return Rect2(p, _m(-d - hb - 4.0), l, _m(-d - hb) - _m(-d - hb - 4.0)))
	# Round columns on the structural grid.
	for band in [hall, wing]:
		var r: Rect2 = b["rooms"][band][0]
		var c := r.get_center()
		var long_x := r.size.x > r.size.y
		var a := (r.position.x if long_x else r.position.y) + _m(8.0)
		var e := (r.end.x if long_x else r.end.y) - _m(4.0)
		while a < e:
			var p := Vector2(a, c.y) if long_x else Vector2(c.x, a)
			if absf(a - (_m(w * 0.6 + 2.5) if long_x else 0.0)) > _m(2.5):
				b["polys"].append([_circle(p, 26.0), 3.0, band])
			a += _m(8.0)


static func _circle(c: Vector2, rad: float, n := 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n:
		pts.append(c + Vector2.from_angle(TAU * k / n) * rad)
	return pts


# --- Hospital ward -------------------------------------------------------------

static func _hospital(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var cw := 2.8
	var depth := 6.5
	var len_m := _q(16.0 + 10.0 * g)
	# The ward corridor ends in a cross wing: T, or lopsided (ㄱ-like).
	var arms: Array = [[6.0, 6.0], [0.0, 9.0], [9.0, 0.0], [6.0, 3.0], [3.0, 6.0]][rng.randi() % 5]
	var al: float = arms[0]
	var ar: float = arms[1]
	b["variant"] = "T자 병동" if al > 0.0 and ar > 0.0 else "ㄱ자 병동"
	var hall := _start(b, _rm(cw / 2.0 - 2.0, 0, 4.0, 3.2), "엘리베이터 홀", _rm(0, -len_m, cw, len_m), "병동 복도", "tile")
	var n_rooms := maxi(2, int((len_m - 10.0) / 6.0))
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
	right.append_array([["화장실", 4.0, "tile"], ["약제실", 3.0, "tile"]])
	var lt := 0.0
	var rt := 0.0
	for sp in left:
		lt += float(sp[1])
	for sp in right:
		rt += float(sp[1])
	# Fill each side to the corridor's length: the last ward grows.
	var place_side := func(specs: Array, total: float, x: float) -> Array[int]:
		while total > len_m and specs.size() > 4:
			total -= float(specs[specs.size() - 3][1])
			specs.remove_at(specs.size() - 3)
		var extra := len_m - total
		specs[specs.size() - 3][1] = float(specs[specs.size() - 3][1]) + extra
		return _strip_rooms(b, hall, specs, 0.0, func(p: float, l: float) -> Rect2: return Rect2(_m(x), -p - l, _m(depth), l))
	place_side.call(left, lt, -depth)
	place_side.call(right, rt, cw)
	# The nurse station is open to the corridor over a counter.
	var station := 2
	_link(b, station, hall, -1.0)
	# Cross wing at the far end.
	var x0 := -depth - al
	var cross_w := al + depth + cw + depth + ar
	var ccw := 2.6
	var cross := _room(b, _rm(x0, -len_m - ccw, cross_w, ccw), "병동 복도 2", "tile", hall, "wing")
	_link(b, cross, hall, -1.0)
	var top: Array = [["병실 %d" % no, 6.0, "tile"], ["환자 휴게실", 5.0, "wood"], ["병실 %d" % (no + 1), 6.0, "tile"], ["중환자실", 6.0, "tile", "boss"], ["계단실", 3.0, "concrete", "stairs"]]
	if rng.randf() < 0.5:
		top.reverse()
	_fill(top, cross_w)
	var ids := _strip_rooms(b, cross, top, _m(x0), func(p: float, l: float) -> Rect2: return Rect2(p, _m(-len_m - ccw - depth), l, _m(-len_m - ccw) - _m(-len_m - ccw - depth)))
	for i in ids:
		if b["kinds"][i] == "boss":
			b["boss"].append(i)
	# Rooms under the arms, beside the ward block.
	if al >= 3.0:
		var k := "boss" if al >= 6.0 else "stairs"
		var i := _room(b, _rm(x0, -len_m, al, depth), "격리실" if al >= 6.0 else "계단실 2", "tile" if al >= 6.0 else "concrete", cross, k)
		if k == "boss":
			b["boss"].append(i)
	if ar >= 3.0:
		var k := "boss" if ar >= 6.0 else "stairs"
		var i := _room(b, _rm(cw + depth, -len_m, ar, depth), "격리실 2" if ar >= 6.0 else "계단실 3", "tile" if ar >= 6.0 else "concrete", cross, k)
		if k == "boss":
			b["boss"].append(i)


# --- School --------------------------------------------------------------------

static func _school(b: Dictionary, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var cw := 2.7
	var cls_w := 9.0
	var cls_d := 7.5
	# Plan shape: 일자, ㄱ자 or ㄷ자 (wings around a courtyard).
	var r := rng.randf()
	var form := "ㄱ"
	if g < 0.3:
		form = "ㄱ" if r < 0.7 else "일"
	elif r < 0.55:
		form = "ㄷ"
	b["variant"] = "%s자 학교" % form
	var n := 3 + int(roundf(2.0 * g))
	var k := 1 + int(g > 0.35)
	if form == "ㄱ":
		n = 2
	elif form == "ㄷ":
		n = 1 + int(g > 0.8)
		k = 2
	var len_m := 3.5 + n * cls_w + 4.0
	var mid := len_m / 2.0
	var hall := _start(b, _rm(mid - 2.0, cw, 4.0, 6.0), "중앙 현관", _rm(0, 0, len_m, cw), "복도", "wood")
	var grade := 1 + rng.randi() % 3
	var specs: Array = [["계단실", 3.5, "concrete", "stairs"]]
	var special := ["과학실", "음악실", "컴퓨터실", "도서실", "미술실"]
	var cls := 1
	for j in n:
		specs.append(["%d학년 %d반" % [grade, cls], cls_w, "wood", "side"])
		cls += 1
	specs.append(["화장실", 4.0, "tile"])
	var sides: Array = []
	if form == "ㄱ":
		sides = [1 if rng.randf() < 0.5 else -1]
	elif form == "ㄷ":
		sides = [-1, 1]
	if form == "일" and rng.randf() < 0.5:
		specs.reverse()
	elif sides.size() == 1 and sides[0] < 0:
		specs.reverse()  # stairs away from the wing
	var ids := _strip_rooms(b, hall, specs, 0.0, func(p: float, l: float) -> Rect2: return Rect2(p, _m(-cls_d), l, _m(cls_d)), 0.2)
	for i in ids:
		if (b["rooms"][i][1] as String).contains("반"):
			b["boss"].append(i)
	# Wings: a corridor up from the end of the main one, classrooms on its
	# outer side, the inner side looking onto the courtyard.
	for sd in sides:
		var wx := len_m if sd > 0 else -cw
		var wing := _room(b, _rm(wx, cw - k * cls_w, cw, k * cls_w), "복도 %s" % ("동" if sd > 0 else "서"), "wood", hall, "wing")
		_link(b, wing, hall, -1.0)
		var rx := wx + cw if sd > 0 else wx - cls_d
		for j in k:
			var nm: String = special[rng.randi() % special.size()] if j == k - 1 and rng.randf() < 0.6 else "%d학년 %d반" % [grade, cls]
			if nm.contains("반"):
				cls += 1
			var i := _room(b, _rm(rx, cw - (j + 1) * cls_w, cls_d, cls_w), nm, "wood", wing, "side", 0.8)
			b["boss"].append(i)
		_room(b, _rm(wx, cw - k * cls_w - 4.0, cw, 4.0), "계단실 %s" % ("동" if sd > 0 else "서"), "concrete", wing, "stairs")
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
	# The loading bay runs out past the shed's side under its canopy.
	var dock := _room(b, _rm(-4.0, 0, dock_w + 4.0, 5.0), "하역장", "concrete", hall, "dock")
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
	# The cold store block covers only part of the back: a stepped outline.
	var rng: RandomNumberGenerator = b["rng"]
	var part := _q(w * rng.randf_range(0.6, 0.8))
	var from_left := rng.randf() < 0.5
	_fill(specs, part)
	var ids := _strip_rooms(b, hall, specs, 0.0 if from_left else _m(w - part), func(p: float, l: float) -> Rect2: return Rect2(p, _m(-h - 4.5), l, _m(-h) - _m(-h - 4.5)))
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


# --- Complex (단지) -----------------------------------------------------------------
# Several buildings around an outdoor yard, as real sites are: an
# apartment block with its car park and management building, an office
# on a plaza with a row of shops, a school on its playground with the
# gym, a hospital with its ambulance bay and emergency wing, a logistics
# centre with its truck yard. The yard is a room of its own (fenced, a
# gate at the bottom); the main building's entrance opens onto it.

## Yard per theme (and variant): [yard name, floor, gate name, annex name, annex rooms].
const YARDS := {
	"0": [["단지 주차장", "asphalt", "단지 정문", "관리동", ["관리사무소", "경로당"]],
			["단지 주차장", "asphalt", "단지 정문", "상가동", ["편의점", "세탁실"]]],
	"1": [["앞 광장", "paving", "광장 입구", "상가동", ["카페", "편의점"]]],
	"2": [["트럭 야드", "concrete", "출입 게이트", "정비동", ["경비실", "정비실"]]],
	"2m": [["마트 주차장", "asphalt", "주차장 입구", "상가동", ["카페", "세탁실"]]],
	"3": [["응급차 진입로", "asphalt", "병원 정문", "응급센터", ["응급 병상", "처치실"]]],
	"4": [["운동장", "dirt", "교문", "체육관", []]],
}


static func _complex(b: Dictionary, theme: int, v: int, g: float) -> bool:
	var rng: RandomNumberGenerator = b["rng"]
	var rooms: Array = b["rooms"]
	var ent: Rect2 = rooms[0][0]
	var bounds: Rect2 = ent
	for r in rooms:
		bounds = bounds.merge(r[0])
	# The yard runs along the front; nothing may hang below the entrance.
	if bounds.end.y > ent.end.y + 1.0:
		return false
	var key := str(theme) + ("m" if theme == 2 and v == 1 else "")
	var opts: Array = YARDS[key]
	var y: Array = opts[rng.randi() % opts.size()]
	var gym: bool = (y[4] as Array).is_empty()
	var top := ent.end.y
	# Annex: the smallest bounding box wins, so it tucks into a notch of
	# the main building's outline when there is one (T and L shapes),
	# otherwise it stands beside it. Sizes shrink until the whole site
	# fits the screen budget.
	var sizes: Array = [[12.0, 9.0], [10.0, 8.0], [8.0, 7.0]] if gym else [[9.0, 8.0], [7.5, 7.0], [6.5, 6.5]]
	var best := Rect2()
	var best_area := INF
	var pd := 0.0
	for depth in [_q(9.5 + 1.5 * g), 8.5, 7.5]:
		for sz in sizes:
			var aw := _m(float(sz[0]))
			var ah := _m(float(sz[1]))
			var x := MapGen._snap(bounds.position.x - aw)
			while x <= bounds.end.x:
				var cand := Rect2(x, top - ah, aw, ah)
				var ok := true
				for r in rooms:
					if (r[0] as Rect2).intersects(cand):
						ok = false
						break
				if ok:
					var all := bounds.merge(cand)
					all.size.y += _m(depth + 2.6 + 3.0)
					var px := all.size * SCALE + Vector2(MARGIN_COMPLEX, MARGIN_COMPLEX) * (1.0 + SCALE)
					var area := px.x * px.y
					# Prefer a notch or right against the building.
					var touch := absf(cand.end.x - bounds.position.x) < 1.0 or absf(cand.position.x - bounds.end.x) < 1.0 or bounds.intersects(cand)
					if not touch:
						area += 1e6
					if area < best_area:
						best_area = area
						best = cand
						pd = depth
				x += 40.0
		if best_area <= FloorMap.MAX_SCREENS * 720.0 * 1280.0:
			break
	if best_area > FloorMap.MAX_SCREENS * 720.0 * 1280.0:
		return false
	var x0 := minf(bounds.position.x, best.position.x)
	var x1 := maxf(bounds.end.x, best.end.x)
	var yard := Rect2(x0, top, x1 - x0, _m(pd))
	# The gate somewhere along the bottom fence, away from the main door
	# so the way in crosses the yard.
	var gw := _m(4.0)
	var gx := MapGen._snap(rng.randf_range(x0 + _m(1.5), x1 - _m(1.5) - gw))
	for k in 8:
		if absf(gx + gw / 2.0 - ent.get_center().x) > _m(6.0):
			break
		gx = MapGen._snap(rng.randf_range(x0 + _m(1.5), x1 - _m(1.5) - gw))
	var gate := Rect2(gx, yard.end.y, gw, _m(2.6))
	# The yard in a few fenced parts (no part over about 13% of the
	# floor), joined by gaps in the fences: a car park beside a garden,
	# not one open field.
	var total := 0.0
	for r in rooms:
		total += (r[0] as Rect2).get_area()
	total += best.get_area() + yard.get_area()
	# Walk left to right: each part about 12% of the floor, at least 5 m
	# wide, no cut through the main door or the gate.
	var target := maxf(_m(5.0), 0.10 * total / yard.size.y)
	var cuts: Array = [yard.position.x]
	var avoid := [ent.get_center().x, gate.get_center().x]
	while yard.end.x - float(cuts[-1]) > target * 1.15:
		var want := float(cuts[-1]) + target * rng.randf_range(0.85, 1.0)
		var got := -1.0
		# Any snapped x from 4.5 m past the last cut to the far end works;
		# take the one nearest the wanted width that keeps clear of the
		# main door and the gate.
		var cx := MapGen._snap(float(cuts[-1]) + _m(4.5))
		while cx <= yard.end.x - _m(4.5):
			var ok := true
			for q in avoid:
				if absf(cx - q) < _m(2.6):
					ok = false
			if ok and (got < 0.0 or absf(cx - want) < absf(got - want)):
				got = cx
			cx += 10.0
		if got < 0.0:
			break
		cuts.append(got)
	cuts.append(yard.end.x)
	var k := cuts.size() - 1
	var parts: Array = []
	for c in k:
		parts.append(Rect2(cuts[c], yard.position.y, cuts[c + 1] - cuts[c], yard.size.y))
	var gcx := gate.get_center().x
	var root_p := 0
	for c in k:
		if gcx >= (parts[c] as Rect2).position.x and gcx < (parts[c] as Rect2).end.x:
			root_p = c
	# Order: the part under the gate first, then outwards, so each part's
	# parent (its neighbour toward the gate) comes before it.
	var order: Array = [root_p]
	for d in range(1, k):
		for c in [root_p - d, root_p + d]:
			if c >= 0 and c < k:
				order.append(c)
	var pidx := {}
	for o in order.size():
		pidx[order[o]] = 1 + o
	var sh := 1 + k
	var part_at := func(x: float) -> int:
		for c in k:
			if x >= (parts[c] as Rect2).position.x and x < (parts[c] as Rect2).end.x:
				return pidx[c]
		return 1
	# New tree: gate (0) -> yard parts (1..k) -> old entrance -> old hall.
	var out: Array = []
	var gs := MapPlans._shared(gate, parts[root_p])
	out.append([gate, y[2], "paving", Vector2(MapGen._snap((gs[2] + gs[3]) / 2.0), gs[1]), 1])
	var part_names: Array = _part_names(key, k)
	for o in order.size():
		var c: int = order[o]
		var pr: Rect2 = parts[c]
		var door := Vector2(-1, -1)
		var par := -1
		if o > 0:
			var toward: int = c + (1 if c < root_p else -1)
			par = pidx[toward]
			var ps := MapPlans._shared(pr, parts[toward])
			door = Vector2(ps[1], MapGen._snap(lerpf(ps[2] + _m(1.5), ps[3] - _m(1.5), rng.randf_range(0.2, 0.8))))
		out.append([pr, part_names[o], y[1] if o == 0 else _part_floor(key, y[1], o), door, par])
	for r in rooms:
		var nr: Array = (r as Array).duplicate()
		nr[4] = int(nr[4]) + sh if int(nr[4]) >= 0 else -1
		out.append(nr)
	var main_door := Vector2(MapGen._snap(ent.get_center().x), ent.end.y)
	out[sh + 1][3] = rooms[0][3]
	out[sh + 1][4] = sh
	out[sh][3] = main_door
	out[sh][4] = part_at.call(main_door.x)
	b["rooms"] = out
	var kinds: Array = ["gate"]
	for o in k:
		kinds.append("yard")
	kinds.append_array(b["kinds"])
	b["kinds"] = kinds
	for f in b["furn"]:
		f[0] = int(f[0]) + sh
	for d in b["decals"]:
		d[0] = int(d[0]) + sh
	for pl in b["polys"]:
		pl[2] = int(pl[2]) + sh
	var boss: Array = []
	for i in b["boss"]:
		boss.append(int(i) + sh)
	b["boss"] = boss
	b["outdoor"] = range(0, k + 1)
	b["variant"] = "%s 단지" % b.get("variant", b["name"])
	# The second building on the yard, beside the main one.
	var annex := best
	var ax := annex.position.x
	var aw_m := annex.size.x / M
	var annex_door := Vector2.INF
	var ap: int = part_at.call(annex.get_center().x)
	if gym:
		var gi := _room(b, annex, y[3], "wood", ap, "gym")
		annex_door = b["rooms"][gi][3]
		_gym(b, gi)
	else:
		var lob := _room(b, Rect2(ax, top - _m(2.2), annex.size.x, _m(2.2)), "%s 복도" % y[3], "tile", ap, "small")
		annex_door = b["rooms"][lob][3]
		var specs: Array = [[y[4][0], aw_m / 2.0, "tile"], [y[4][1], aw_m / 2.0, "tile"]]
		_fill(specs, aw_m)
		_strip_rooms(b, lob, specs, ax, func(p: float, l: float) -> Rect2: return Rect2(p, annex.position.y, l, annex.size.y - _m(2.2)))
	# Props per part; the widest part gets the theme's centrepiece.
	var widest := 1
	for o in k:
		if (out[1 + o][0] as Rect2).size.x > (out[widest][0] as Rect2).size.x:
			widest = 1 + o
	for o in k:
		var yi := 1 + o
		var pr: Rect2 = out[yi][0]
		var doors: Array = []
		for q in [out[0][3], main_door, annex_door]:
			if pr.grow(2.0).has_point(q):
				doors.append(q)
		for i in range(1, k + 1):
			if int(out[i][4]) == yi or i == yi:
				if out[i][3] != Vector2(-1, -1):
					doors.append(out[i][3])
		var steps: Array = []
		for q in [main_door, annex_door]:
			if q != Vector2.INF and pr.grow(2.0).has_point(q):
				steps.append(q)
		_yard_props(b, yi, key, pr, doors, steps, yi == widest)
	return true


## Names of the yard parts, the first the one by the gate.
static func _part_names(key: String, k: int) -> Array:
	var extra: Dictionary = {
		"0": ["어린이 놀이터", "쓰레기 집하장", "단지 화단"], "1": ["흡연 구역", "주차장", "조경 정원"],
		"2": ["하역 대기장", "컨테이너 적치장", "주차장"], "2m": ["카트 보관소", "하역장", "주차장"],
		"3": ["주차장", "환자 정원", "앰뷸런스 대기"], "4": ["화단", "자전거 보관소", "텃밭"],
	}
	var base: Dictionary = {"0": "단지 주차장", "1": "앞 광장", "2": "트럭 야드", "2m": "마트 주차장", "3": "응급차 진입로", "4": "운동장"}
	var out: Array = [base[key]]
	for i in range(1, k):
		out.append(extra[key][(i - 1) % 3])
	return out


static func _part_floor(key: String, main: String, o: int) -> String:
	if key == "4" or key == "1":
		return "paving"
	return main if o % 2 == 0 else "paving"


## Lines of a court on the gym floor, a hoop at each end.
static func _gym(b: Dictionary, i: int) -> void:
	var r: Rect2 = b["rooms"][i][0]
	var c := r.grow(-_m(1.2))
	for e in [Rect2(c.position, Vector2(c.size.x, 6)), Rect2(Vector2(c.position.x, c.end.y - 6), Vector2(c.size.x, 6)),
			Rect2(c.position, Vector2(6, c.size.y)), Rect2(Vector2(c.end.x - 6, c.position.y), Vector2(6, c.size.y)),
			Rect2(Vector2(c.get_center().x - 3, c.position.y), Vector2(6, c.size.y))]:
		_decal(b, i, e, "paint")
	var mid := c.get_center()
	_decal(b, i, Rect2(mid - Vector2(_m(1.8), _m(1.8)), Vector2(_m(3.6), _m(3.6))), "ring")
	for sx in [c.position.x + 20.0, c.end.x - 20.0 - _m(0.5)]:
		_furn(b, i, Rect2(sx, mid.y - _m(0.9), _m(0.5), _m(1.8)), 1.2, "hoop")


## Cars, planters, benches, trucks or goals on the yard, leaving a lane
## in front of every door and a drive aisle through the middle.
static func _yard_props(b: Dictionary, yi: int, key: String, yard: Rect2, doors: Array, steps: Array, centre: bool) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var furn: Array = b["furn"]
	var lanes: Array = []
	for d in doors:
		var side := absf((d as Vector2).x - yard.position.x) < 1.0 or absf((d as Vector2).x - yard.end.x) < 1.0
		if side:
			lanes.append(Rect2((d as Vector2) - Vector2(_m(3.4), _m(1.8)), Vector2(_m(6.8), _m(3.6))))
		else:
			lanes.append(Rect2((d as Vector2) - Vector2(_m(1.8), _m(3.4)), Vector2(_m(3.6), _m(6.8))))
	var free := func(r: Rect2) -> bool:
		for l in lanes:
			if (l as Rect2).intersects(r):
				return false
		for f in furn:
			if int(f[0]) == yi and (f[1] as Rect2).grow(30.0).intersects(r):
				return false
		return yard.grow(-24.0).encloses(r)
	# Entrance steps in front of the main door and the annex door: three
	# treads and low side walls (the building sits a little higher).
	for d in steps:
		var dv: Vector2 = d
		var sw := _m(3.0)
		if not yard.grow(-4.0).encloses(Rect2(dv.x - sw / 2.0 - _m(0.4), dv.y + 8.0, sw + _m(0.8), _m(1.1))):
			continue
		_furn(b, yi, Rect2(dv.x - sw / 2.0, dv.y + 8.0, sw, _m(1.1)), 0.03, "steps")
		_furn(b, yi, Rect2(dv.x - sw / 2.0 - _m(0.4), dv.y + 8.0, _m(0.4), _m(1.1)), 0.45, "cheek")
		_furn(b, yi, Rect2(dv.x + sw / 2.0, dv.y + 8.0, _m(0.4), _m(1.1)), 0.45, "cheek")
	var row_bottom := Rect2(yard.position.x, yard.end.y - _m(5.4), yard.size.x, _m(5.4))
	# A shallow yard keeps only the fence row, so the aisle stays open.
	var row_top := Rect2(yard.position.x, yard.position.y, yard.size.x, _m(2.2) if yard.size.y >= _m(9.0) else 0.0)
	match key:
		"0", "2m", "3":
			# Bays along the fence: 2.5 m wide, 5 m deep, lines painted.
			var amb := key == "3"
			var bay := 3.2 if amb else 2.5
			var x := row_bottom.position.x + _m(1.0)
			while x + _m(bay) < row_bottom.end.x - _m(1.0):
				var cell := Rect2(x, row_bottom.position.y, _m(bay), _m(5.0))
				var ok := true
				for l in lanes:
					if (l as Rect2).intersects(cell):
						ok = false
				if ok:
					_decal(b, yi, Rect2(x - 3.0, cell.position.y + 10.0, 6.0, cell.size.y - 20.0), "paint")
					_decal(b, yi, Rect2(x + _m(bay) - 3.0, cell.position.y + 10.0, 6.0, cell.size.y - 20.0), "paint")
					if rng.randf() < (0.85 if amb else 0.85):
						var cs := Vector2(150.0, 360.0) if amb else Vector2(120.0, 300.0)
						var car := Rect2(cell.get_center() - cs / 2.0 + Vector2(0, 8), cs)
						if free.call(car):
							_furn(b, yi, car, 0.75 if amb else 0.6, "ambulance" if amb else "car")
				x += _m(bay)
			if amb and centre and not steps.is_empty():
				_decal(b, yi, Rect2(steps[0].x - _m(3.0), yard.position.y + _m(1.4), _m(6.0), _m(3.0)), "hatch")
		"1":
			# A fountain and benches on the plaza.
			var fc := Vector2(yard.get_center().x, row_bottom.get_center().y)
			for k in (6 if centre else 0):
				var fr := Rect2(fc - Vector2(_m(1.7), _m(1.7)), Vector2(_m(3.4), _m(3.4)))
				if free.call(fr):
					_furn(b, yi, fr, 0.45, "fountain")
					break
				fc.x = rng.randf_range(yard.position.x + _m(3.0), yard.end.x - _m(3.0))
			var x := row_bottom.position.x + _m(1.2)
			while x < row_bottom.end.x - _m(2.0):
				var bench := Rect2(x, row_bottom.end.y - _m(1.2), _m(1.8), _m(0.6))
				if free.call(bench):
					_furn(b, yi, bench, 0.45, "bench")
				x += _m(4.5)
		"2":
			# Trailers parked along the fence, pallets by them.
			var x := row_bottom.position.x + _m(1.0)
			while x + _m(9.0) < row_bottom.end.x:
				var tr := Rect2(x, row_bottom.position.y + _m(1.2), _m(9.0), _m(2.5))
				if free.call(tr) and rng.randf() < 0.85:
					_furn(b, yi, tr, 1.1, "container")
					x += _m(10.5)
				else:
					var pal := Rect2(x + _m(0.4), row_bottom.position.y + _m(2.0), _m(1.2), _m(1.0))
					if free.call(pal):
						_furn(b, yi, pal, 0.5, "pallet")
					x += _m(2.0)
		"4":
			# Field lines, a goal at each end, a stand of steps by the school.
			var f := yard.grow(-_m(1.2))
			if not centre:
				f = Rect2()
			for e in [Rect2(f.position, Vector2(f.size.x, 6)), Rect2(Vector2(f.position.x, f.end.y - 6), Vector2(f.size.x, 6)),
					Rect2(f.position, Vector2(6, f.size.y)), Rect2(Vector2(f.end.x - 6, f.position.y), Vector2(6, f.size.y))]:
				if centre:
					_decal(b, yi, e, "paint")
			if centre:
				_decal(b, yi, Rect2(f.get_center() - Vector2(_m(2.0), _m(2.0)), Vector2(_m(4.0), _m(4.0))), "ring")
				_decal(b, yi, Rect2(Vector2(f.get_center().x - 3, f.position.y), Vector2(6, f.size.y)), "paint")
			for gx in ([f.position.x + _m(0.6), f.end.x - _m(1.2)] if centre else []):
				var goal := Rect2(gx, f.get_center().y - _m(1.6), _m(0.6), _m(3.2))
				if free.call(goal):
					_furn(b, yi, goal, 1.0, "goal")
			var x := row_top.position.x + _m(1.0)
			while row_top.size.y > 0.0 and x + _m(4.0) < row_top.end.x - _m(1.0):
				var st := Rect2(x, row_top.position.y + 6.0, _m(4.0), _m(1.6))
				if free.call(st) and rng.randf() < 0.7:
					_furn(b, yi, st, 0.6, "stairs-")
				x += _m(4.6)
	# Planters with a tree along the building front and the fence.
	for k in 14:
		var top_row := k % 2 == 0
		if top_row and row_top.size.y <= 0.0:
			continue
		var band := row_top if top_row else row_bottom
		var p := Vector2(rng.randf_range(band.position.x + _m(1.0), band.end.x - _m(2.4)), band.position.y + (_m(0.6) if top_row else band.size.y - _m(2.0)))
		var pr := Rect2(p.snapped(Vector2(10, 10)), Vector2(_m(1.4), _m(1.4)))
		if free.call(pr):
			_furn(b, yi, pr, 0.5, "tree")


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
			"hall", "store", "parking", "ramp", "yard", "gate", "gym":
				pass
			"dock":
				_dock_props(b, i, furniture)
			_:
				RoomFurnish.furnish(rooms, i, furniture, rng, _link_points(links, rooms[i][0]), b["decals"])
	_corner_cuts(b, furniture)
	# Move everything so the building starts MARGIN in: ground shows
	# around it.
	var bounds: Rect2 = rooms[0][0]
	for r in rooms:
		bounds = bounds.merge(r[0])
	var mg: float = b.get("margin", MARGIN)
	var shift := -bounds.position + Vector2(mg, mg)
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
		elif kinds[i] in ["hall", "open", "racks", "store", "parking", "dock", "yard", "gym", "zone"]:
			wgt = 2
		weights.append(wgt)
	# Plans are laid out at M px per meter so the furniture fits, then the
	# whole floor shrinks to the game's scale next to the survivor.
	_scale_all(rooms, furniture, out_links, solids, polys, decals, SCALE, mg)
	bounds = Rect2(bounds.position * SCALE, bounds.size * SCALE)
	var br: Rect2 = rooms[boss][0]
	var boss_at := _clear_spot(br, boss, furniture, solids)
	var name: String = b["name"]
	return {
		"name": name,
		"variant": b.get("variant", "지하주차장"),
		"size": ((bounds.size + Vector2(mg, mg) * 2.0 * SCALE) / 10.0).ceil() * 10.0,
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
		"outdoor": b.get("outdoor", []),
	}


static func _sc(v: Vector2, k: float) -> Vector2:
	return (v * k).snapped(Vector2(10, 10))


static func _sc_rect(r: Rect2, k: float) -> Rect2:
	var a := _sc(r.position, k)
	return Rect2(a, _sc(r.end, k) - a)


static func _sc_free(r: Rect2, k: float) -> Rect2:
	return Rect2((r.position * k).snapped(Vector2(2, 2)), (r.size * k).snapped(Vector2(2, 2)))


static func _scale_all(rooms: Array, furniture: Array, links: Array, solids: Array, polys: Array, decals: Array, k: float, mg := MARGIN) -> void:
	var off := Vector2(mg, mg)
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


## Corners of the building's outline cut on the slant or rounded, as
## real buildings often are (corner entrances, rounded stair towers,
## chamfered street corners). Only outside corners of big enough rooms,
## clear of doors, openings and furniture.
static func _corner_cuts(b: Dictionary, furniture: Array) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var rooms: Array = b["rooms"]
	var inside := func(p: Vector2) -> bool:
		for r in rooms:
			if (r[0] as Rect2).has_point(p):
				return true
		return false
	var made := 0
	var order := range(1, rooms.size())
	order = _shuffled_ints(order, rng)
	for i in order:
		if made >= 7:
			break
		var r: Rect2 = rooms[i][0]
		if b["kinds"][i] in ["stairs", "lift", "small", "yard", "gate", "corridor", "entrance"]:
			continue
		var keep: Array = MapGen._doors_of(rooms, i)
		keep.append_array(_link_points(b["links"], r))
		for corner in [[r.position, Vector2(-1, -1)], [Vector2(r.end.x, r.position.y), Vector2(1, -1)], [r.end, Vector2(1, 1)], [Vector2(r.position.x, r.end.y), Vector2(-1, 1)]]:
			var c: Vector2 = corner[0]
			var o: Vector2 = corner[1]
			if inside.call(c + o * 6.0) or inside.call(c + Vector2(o.x, -o.y) * 6.0) or inside.call(c + Vector2(-o.x, o.y) * 6.0):
				continue
			# Nothing below the entrance's street side.
			if rng.randf() > 0.6:
				continue
			var sz := MapGen._snap(rng.randf_range(1.6, 3.2) * M)
			sz = minf(sz, MapGen._snap(minf(r.size.x, r.size.y) * 0.4))
			if sz < 100.0:
				continue
			var a := c - Vector2(o.x * sz, 0)
			var bb := c - Vector2(0, o.y * sz)
			var pts := PackedVector2Array([c, a])
			if rng.randf() < 0.5:
				# Rounded: a quarter circle bulging out toward the corner.
				var ctr := c - o * sz
				for k in range(1, 8):
					var t := float(k) / 8.0 * PI / 2.0
					pts.append(ctr + Vector2(o.x * sin(t), o.y * cos(t)) * sz)
			pts.append(bb)
			var box := Rect2(c, Vector2.ZERO).expand(a).expand(bb)
			var ok := true
			for q in keep:
				if box.grow(80.0).has_point(q):
					ok = false
			for f in furniture:
				if int(f[0]) == i and float(f[2]) >= 0.05 and (f[1] as Rect2).intersects(box.grow(16.0)):
					ok = false
			if not ok:
				continue
			b["polys"].append([pts, FloorMap.CUT_H, i])
			made += 1


static func _shuffled_ints(a: Array, rng: RandomNumberGenerator) -> Array:
	var out := a.duplicate()
	for k in range(out.size() - 1, 0, -1):
		var j := rng.randi() % (k + 1)
		var t = out[k]
		out[k] = out[j]
		out[j] = t
	return out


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

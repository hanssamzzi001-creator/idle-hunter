class_name MapGen
extends RefCounted
## Builds bigger buildings for later chapters. A generated building has
## a main hall running up from the entrance, rows of rooms on both sides,
## side corridors ("wings") with their own rooms, rooms tucked behind
## other rooms, and the boss in the deepest room at the top. Growth
## (stage 11 -> 50) makes the hall longer and adds wings and back rooms,
## up to about eight or nine screens of floor.
##
## The result is a layout dictionary in the same form as FloorMap's
## hand-made layouts (rooms with one door into a parent room).

const CORRIDOR := 220.0
const ROW_DEPTH := 300.0

## Per building theme: hall width, side room depth, names, floors and
## furniture pieces [w, h, height m].
const THEMES: Array[Dictionary] = [
	{
		"name": "아파트", "hall": "거실", "wing": "복도", "hall_w": [520, 600], "depth": [380, 430],
		"rooms": ["침실", "욕실", "주방", "서재", "창고", "세탁실", "드레스룸", "아이방", "다용도실", "작은방", "손님방"],
		"top": "기계실", "deep": "보일러실",
		"floors": ["wood", "check", "tile", "wood", "concrete"], "hall_floor": "wood", "wing_floor": "tile",
		"items": [[170, 210, 0.35], [180, 60, 0.4], [120, 80, 0.45], [70, 45, 0.8], [40, 160, 0.8], [60, 60, 0.6]],
		"islands": [[90, 160, 0.4], [60, 180, 0.35]],
	},
	{
		"name": "사무실", "hall": "업무 공간", "wing": "복도", "hall_w": [700, 860], "depth": [320, 380],
		"rooms": ["회의실", "탕비실", "화장실", "자료실", "서버실", "임원실", "경비실", "비품 창고", "상담실", "인쇄실", "기록실"],
		"top": "사장실", "deep": "금고",
		"floors": ["tile", "wood", "check", "concrete"], "hall_floor": "tile", "wing_floor": "tile",
		"items": [[140, 70, 0.45], [40, 130, 0.9], [200, 90, 0.45], [60, 50, 0.6], [40, 180, 0.9]],
		"islands": [[190, 90, 0.45]],
	},
	{
		"name": "물류창고", "hall": "적재 구역", "wing": "통로", "hall_w": [820, 960], "depth": [260, 320],
		"rooms": ["사무소", "휴게실", "탈의실", "냉장실", "포장실", "검수실", "부품 창고", "공구실", "냉동실", "반품실"],
		"top": "기계실", "deep": "발전기실",
		"floors": ["concrete", "tile", "concrete", "wood"], "hall_floor": "concrete", "wing_floor": "concrete",
		"items": [[50, 230, 0.9], [90, 90, 0.5], [70, 70, 0.6], [150, 60, 0.45]],
		"islands": [[50, 300, 0.9], [90, 90, 0.5]],
	},
	{
		"name": "병원", "hall": "복도", "wing": "병동 복도", "hall_w": [340, 400], "depth": [380, 420],
		"rooms": ["병실", "처치실", "약제실", "수술실", "회복실", "간호사실", "검사실", "진료실", "격리실", "소독실", "중환자실"],
		"top": "응급 수술실", "deep": "영안실",
		"floors": ["tile", "wood", "check", "tile"], "hall_floor": "tile", "wing_floor": "tile",
		"items": [[70, 130, 0.45], [40, 140, 0.9], [50, 60, 0.5], [180, 50, 0.5], [130, 70, 0.45]],
		"islands": [[30, 110, 0.35]],
	},
	{
		"name": "학교", "hall": "중앙 복도", "wing": "복도", "hall_w": [300, 360], "depth": [400, 440],
		"rooms": ["교실", "교무실", "과학실", "음악실", "보건실", "도서실", "미술실", "화장실", "방송실", "컴퓨터실", "교실"],
		"top": "강당", "deep": "체육 창고",
		"floors": ["wood", "tile", "check", "wood"], "hall_floor": "wood", "wing_floor": "wood",
		"items": [[140, 40, 0.5], [30, 140, 0.9], [40, 160, 0.9], [120, 60, 0.45]],
		"islands": [[30, 140, 0.9]],
		"grid": true,
	},
]


## growth: 0 (just past the hand-made floors) .. 1 (largest size).
static func generate(theme: int, growth: float, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var t: Dictionary = THEMES[theme]
	growth = clampf(growth, 0.0, 1.0)
	var hw := _snap(rng.randf_range(t["hall_w"][0], t["hall_w"][1]))
	var depth := _snap(rng.randf_range(t["depth"][0], t["depth"][1]))
	var hall_len := _snap(1150.0 + 750.0 * growth + rng.randf_range(0, 120))
	var nest_chance := 0.2 + 0.25 * growth

	var rooms: Array = []  # [rect, name, floor, door, parent]
	var kinds: Array[String] = []  # "room", "wing", "hall", ...
	# (Lambdas copy captured locals, so the running index lives in a dict.)
	var counts := {"_i": rng.randi() % (t["rooms"] as Array).size()}
	var next_name := func() -> String:
		var names: Array = t["rooms"]
		var n: String = names[int(counts["_i"]) % names.size()]
		counts["_i"] = int(counts["_i"]) + 1
		counts[n] = int(counts.get(n, 0)) + 1
		return n if counts[n] == 1 else "%s %d" % [n, counts[n]]
	var floor_of := func() -> String:
		var f: Array = t["floors"]
		return f[rng.randi() % f.size()]

	# 0 entrance, 1 hall. The hall spans x 0..hw, y -hall_len..0.
	rooms.append([Rect2(hw / 2.0 - 150.0, 0, 300, 250), "입구", "tile", Vector2(hw / 2.0, 0), 1])
	kinds.append("entrance")
	rooms.append([Rect2(0, -hall_len, hw, hall_len), t["hall"], t["hall_floor"], Vector2(-1, -1), -1])
	kinds.append("hall")

	# Wings: split between the sides, evenly spaced up the hall.
	var wings := int(roundf(0.4 + 2.6 * growth))
	var per_side := [0, 0]
	for i in wings:
		per_side[(i + rng.randi() % 2) % 2] += 1
	for side in 2:
		var k: int = per_side[side]
		var wing_at: Array[float] = []  # distance from the bottom to the wing's lower edge
		if k > 0:
			var lo := 260.0
			var hi := hall_len - CORRIDOR - 260.0
			var step := maxf((hi - lo) / maxf(k - 1, 1), CORRIDOR + 2.0 * ROW_DEPTH + 20.0)
			var start := lo if k > 1 else lo + rng.randf_range(0, maxf(hi - lo, 0))
			for j in k:
				var y := _snap(start + step * j)
				if y + CORRIDOR <= hall_len - 200.0:
					wing_at.append(y)
		# Fill the side: rooms between wings.
		var x_wall := 0.0 if side == 0 else hw
		var out := -1.0 if side == 0 else 1.0
		var cursor := 0.0
		var marks: Array[float] = []
		for w in wing_at:
			marks.append(w)
		marks.append(hall_len)
		for mi in marks.size():
			var gap_end: float = marks[mi]
			var gap := gap_end - cursor
			if gap >= 200.0:
				var n := maxi(1, int(gap / 300.0))
				var h := _snap(gap / n)
				for r in n:
					var y0 := cursor + h * r
					var y1 := gap_end if r == n - 1 else y0 + h
					var rect := Rect2(x_wall + (out * depth if out < 0 else 0.0), -y1, depth, y1 - y0)
					var dy := -(y0 + y1) / 2.0 + _snap(rng.randf_range(-1, 1) * maxf((y1 - y0) / 2.0 - 70.0, 0))
					rooms.append([rect, next_name.call(), floor_of.call(), Vector2(x_wall, dy), 1])
					kinds.append("side")
			if mi < wing_at.size():
				cursor = wing_at[mi] + CORRIDOR
				_add_wing(rooms, kinds, rng, t, x_wall, out, depth, wing_at[mi], growth, next_name, floor_of)
	# The top: a big room across the hall's end, sometimes with the boss
	# room behind it.
	var top_d := _snap(rng.randf_range(260, 340))
	var top := Rect2(-depth * 0.5, -hall_len - top_d, hw + depth, top_d)
	rooms.append([top, t["top"], floor_of.call(), Vector2(_snap(hw / 2.0 + rng.randf_range(-1, 1) * (hw / 2.0 - 80.0)), -hall_len), 1])
	kinds.append("top")
	var boss_room := rooms.size() - 1
	if growth > 0.3 or rng.randf() < 0.5:
		var bw := _snap(rng.randf_range(340, 460))
		var bx := _snap(top.get_center().x - bw / 2.0 + rng.randf_range(-1, 1) * 120.0)
		var deep := Rect2(bx, top.position.y - 280.0, bw, 280)
		rooms.append([deep, t["deep"], "concrete", Vector2(_snap(deep.get_center().x), top.position.y), boss_room])
		kinds.append("deep")
		boss_room = rooms.size() - 1

	# Rooms tucked behind side and wing rooms.
	var base := rooms.size()
	for i in base:
		if kinds[i] in ["side", "wing_room"] and rng.randf() < nest_chance:
			_add_behind(rooms, kinds, rng, i, next_name, floor_of)

	# Furniture.
	var furniture: Array = []
	_hall_islands(rooms, kinds, furniture, rng, t, hw, hall_len)
	for i in rooms.size():
		if kinds[i] in ["hall", "wing"]:
			continue
		_furnish(rooms, i, furniture, rng, t, kinds[i])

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
	var weights: Array = []
	for i in rooms.size():
		weights.append(0 if i == 0 or i == boss_room else (2 if kinds[i] == "hall" else 1))
	var br: Rect2 = rooms[boss_room][0]
	return {
		"name": t["name"],
		"size": bounds.size + Vector2(40, 40),
		"rooms": rooms,
		"weights": weights,
		"boss": br.get_center() + Vector2(0, -br.size.y * 0.15),
		"boss_room": boss_room,
		"furniture": furniture,
	}


static func _snap(v: float) -> float:
	return roundf(v / 10.0) * 10.0


## A side corridor leaving the hall, with rooms above and below it past
## the side row, and sometimes a room at its far end.
static func _add_wing(rooms: Array, kinds: Array[String], rng: RandomNumberGenerator, t: Dictionary,
		x_wall: float, out: float, depth: float, at: float, growth: float, next_name: Callable, floor_of: Callable) -> void:
	var y_low := -at  # lower edge of the corridor
	var y_high := -at - CORRIDOR
	var n := 1 + rng.randi() % 2 + int(growth * 1.2)
	var widths: Array[float] = []
	var total := 0.0
	for i in n:
		var w := _snap(rng.randf_range(260, 340))
		widths.append(w)
		total += w
	var length := depth + total
	var cx0 := x_wall if out > 0 else x_wall - length
	var corridor := Rect2(cx0, y_high, length, CORRIDOR)
	var dy := _snap((y_low + y_high) / 2.0)
	rooms.append([corridor, t["wing"], t["wing_floor"], Vector2(x_wall, dy), 1])
	kinds.append("wing")
	var wing_i := rooms.size() - 1
	var x := x_wall + out * depth
	for w in widths:
		var rx := x if out > 0 else x - w
		var door_x := _snap(rx + w / 2.0 + rng.randf_range(-1, 1) * (w / 2.0 - 70.0))
		var up := Rect2(rx, y_high - ROW_DEPTH, w, ROW_DEPTH)
		rooms.append([up, next_name.call(), floor_of.call(), Vector2(door_x, y_high), wing_i])
		kinds.append("wing_room")
		if rng.randf() < 0.85:
			var down := Rect2(rx, y_low, w, ROW_DEPTH)
			var dx2 := _snap(rx + w / 2.0 + rng.randf_range(-1, 1) * (w / 2.0 - 70.0))
			rooms.append([down, next_name.call(), floor_of.call(), Vector2(dx2, y_low), wing_i])
			kinds.append("wing_room")
		x += out * w
	if rng.randf() < 0.5:
		var ew := _snap(rng.randf_range(260, 340))
		var er := Rect2(x if out > 0 else x - ew, y_high - ROW_DEPTH, ew, CORRIDOR + 2.0 * ROW_DEPTH)
		rooms.append([er, next_name.call(), floor_of.call(), Vector2(x, dy), wing_i])
		kinds.append("end")


## A small room behind room i, on the side away from its door.
static func _add_behind(rooms: Array, kinds: Array[String], rng: RandomNumberGenerator, i: int, next_name: Callable, floor_of: Callable) -> void:
	var r: Rect2 = rooms[i][0]
	var d: Vector2 = rooms[i][3]
	var size := _snap(rng.randf_range(200, 280))
	var cand: Rect2
	var door: Vector2
	if is_equal_approx(d.x, r.position.x) or is_equal_approx(d.x, r.end.x):
		# Door on a left/right wall: the new room goes beyond the far wall.
		var far_x := r.end.x if is_equal_approx(d.x, r.position.x) else r.position.x
		var x0 := far_x if far_x == r.end.x else far_x - size
		cand = Rect2(x0, r.position.y, size, r.size.y)
		door = Vector2(far_x, _snap(r.get_center().y + rng.randf_range(-1, 1) * maxf(r.size.y / 2.0 - 70.0, 0)))
	else:
		var far_y := r.end.y if is_equal_approx(d.y, r.position.y) else r.position.y
		var y0 := far_y if far_y == r.end.y else far_y - size
		cand = Rect2(r.position.x, y0, r.size.x, size)
		door = Vector2(_snap(r.get_center().x + rng.randf_range(-1, 1) * maxf(r.size.x / 2.0 - 70.0, 0)), far_y)
	for o in rooms:
		if (o[0] as Rect2).intersection(cand).get_area() > 1.0:
			return
	rooms.append([cand, next_name.call(), floor_of.call(), door, i])
	kinds.append("behind")


## Doors that open in or out of room i.
static func _doors_of(rooms: Array, i: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in rooms.size():
		if k == i or int(rooms[k][4]) == i:
			if rooms[k][3] != Vector2(-1, -1):
				out.append(rooms[k][3])
	return out


static func _fits(rect: Rect2, room: Rect2, doors: Array[Vector2], furniture: Array, gap := 46.0) -> bool:
	if not room.grow(-18.0).encloses(rect):
		return false
	for d in doors:
		if rect.grow(95.0).has_point(d):
			return false
	for f in furniture:
		if (f[1] as Rect2).grow(gap).intersects(rect):
			return false
	return true


## Desk islands, shelf rows or a few pieces along the walls, leaving a
## clear lane up the middle and in front of every door.
static func _hall_islands(rooms: Array, kinds: Array[String], furniture: Array, rng: RandomNumberGenerator, t: Dictionary, hw: float, hall_len: float) -> void:
	var hall: Rect2 = rooms[1][0]
	var doors := _doors_of(rooms, 1)
	var lanes: Array[Rect2] = [Rect2(hw / 2.0 - 100.0, -hall_len, 200.0, hall_len), Rect2(0, -260, hw, 260)]
	for d in doors:
		if not (is_equal_approx(d.x, 0.0) or is_equal_approx(d.x, hw)):
			lanes.append(Rect2(d - Vector2(130, 130), Vector2(260, 260)))
		# From a side door, a lane across to the middle aisle.
		if is_equal_approx(d.x, 0.0):
			lanes.append(Rect2(0, d.y - 55.0, hw / 2.0, 110))
		elif is_equal_approx(d.x, hw):
			lanes.append(Rect2(hw / 2.0, d.y - 55.0, hw / 2.0, 110))
	var pieces: Array = t["islands"]
	if hw >= 500.0:
		var p: Array = pieces[0]
		var pw: float = p[0]
		var ph: float = p[1]
		# Columns of islands on each side of the middle aisle.
		var span := hw / 2.0 - 100.0 - 140.0
		var cols := maxi(1, int((span + 100.0) / (pw + 100.0)))
		var w := minf(pw, (span - 100.0 * (cols - 1)) / cols)
		if w >= 50.0:
			for side in 2:
				for c in cols:
					var x := 140.0 + c * (w + 100.0)
					if side == 1:
						x = hw - 140.0 - w - c * (w + 100.0)
					var y := -300.0 - ph
					while y > -hall_len + 90.0:
						var r := Rect2(_snap(x), _snap(y), _snap(w), ph)
						var ok := true
						for l in lanes:
							if l.intersects(r):
								ok = false
								break
						if ok and _fits(r, hall, [], furniture, 40.0):
							furniture.append([1, r, p[2]])
							y -= ph + 100.0 + _snap(rng.randf_range(0, 40))
						else:
							y -= 20.0
	else:
		# Corridor: benches and carts against the walls.
		var p: Array = pieces[0]
		for i in int(hall_len / 260.0):
			var y := -rng.randf_range(300, hall_len - 120)
			var left := rng.randf() < 0.5
			var r := Rect2(16.0 if left else hw - 16.0 - p[0], y, p[0], p[1])
			var ok := true
			for l in lanes.slice(2):
				if l.intersects(r):
					ok = false
			if ok and _fits(r, hall, [], furniture, 60.0):
				furniture.append([1, r, p[2]])


static func _furnish(rooms: Array, i: int, furniture: Array, rng: RandomNumberGenerator, t: Dictionary, kind: String) -> void:
	var room: Rect2 = rooms[i][0]
	var doors := _doors_of(rooms, i)
	var name: String = rooms[i][1]
	if t.get("grid", false) and (name.begins_with("교실") or name.begins_with("컴퓨터실") or name.begins_with("미술실")) \
			and room.size.x >= 300.0 and room.size.y >= 260.0:
		# Rows of school desks.
		var inner := room.grow(-70.0)
		var y := inner.position.y
		while y + 40.0 <= inner.end.y:
			var x := inner.position.x
			while x + 50.0 <= inner.end.x:
				var r := Rect2(x, y, 50, 40)
				if _fits(r, room, doors, furniture, 40.0):
					furniture.append([i, r, 0.45])
				x += 110.0
			y += 100.0
		return
	if RoomFurnish.furnish(rooms, i, furniture, rng):
		return
	var items: Array = t["items"]
	var want := clampi(int(room.get_area() / 45000.0) + 1, 2, 5)
	var placed := 0
	for attempt in 40:
		if placed >= want:
			break
		var it: Array = items[rng.randi() % items.size()]
		var sz := Vector2(it[0], it[1])
		if rng.randf() < 0.5:
			sz = Vector2(sz.y, sz.x)
		var inner := room.grow(-20.0)
		if sz.x > inner.size.x * 0.7 or sz.y > inner.size.y * 0.7:
			continue
		# Against a random wall.
		var side := rng.randi() % 4
		var pos := Vector2(rng.randf_range(inner.position.x, inner.end.x - sz.x), rng.randf_range(inner.position.y, inner.end.y - sz.y))
		match side:
			0: pos.x = inner.position.x
			1: pos.x = inner.end.x - sz.x
			2: pos.y = inner.position.y
			3: pos.y = inner.end.y - sz.y
		var r := Rect2(pos.snapped(Vector2(10, 10)), sz)
		if _fits(r, room, doors, furniture):
			furniture.append([i, r, it[2]])
			placed += 1

class_name FloorMap
extends RefCounted
## The apartment floor, in world pixels (the screen shows a 720-wide
## window of it and scrolls with the survivor). A big central hall runs
## up the middle; every other room opens onto it through one door, so a
## path between two rooms is: own door -> across the hall -> other door.

const START := 0
const HALL := 1
const SIZE := Vector2(1440, 1600)

const ROOMS: Array[Rect2] = [
	Rect2(420, 1300, 600, 300),  # 0 entrance
	Rect2(420, 300, 600, 1000),  # 1 hall
	Rect2(0, 300, 420, 330),  # 2 bedroom
	Rect2(0, 630, 420, 340),  # 3 bathroom
	Rect2(0, 970, 420, 330),  # 4 kitchen
	Rect2(1020, 300, 420, 330),  # 5 office
	Rect2(1020, 630, 420, 340),  # 6 storage
	Rect2(1020, 970, 420, 330),  # 7 laundry
	Rect2(0, 0, 720, 300),  # 8 meeting room
	Rect2(720, 0, 720, 300),  # 9 machine room (the boss comes from here)
]
const ROOM_NAMES: Array[String] = ["현관", "거실", "침실", "욕실", "주방", "사무실", "창고", "세탁실", "회의실", "기계실"]
## Floor look per room (BattleView3D makes the textures).
const FLOORS: Array[String] = ["tile", "wood", "wood", "check", "check", "tile", "concrete", "tile", "concrete", "concrete"]
## Each room's door into the hall (the hall has none).
const DOORS: Array[Vector2] = [
	Vector2(720, 1300), Vector2(-1, -1),
	Vector2(420, 465), Vector2(420, 800), Vector2(420, 1135),
	Vector2(1020, 465), Vector2(1020, 800), Vector2(1020, 1135),
	Vector2(570, 300), Vector2(870, 300),
]
const DOOR_WIDTH := 90.0
## Where a new floor starts: inside the hall, in front of the bottom
## (entrance) door.
const START_SPOT := Vector2(720, 1225)
const BOSS_SPAWN := Vector2(1080, 150)
## Zombies placed per room on a fresh floor (10 in all).
const ROOM_WEIGHTS: Array[int] = [0, 2, 1, 1, 1, 1, 1, 1, 1, 1]
## Furniture: [room, rect, height in meters]. Kept low so it never hides
## the floor behind it from the steep camera.
const FURNITURE: Array = [
	[0, Rect2(440, 1520, 160, 50), 0.5], [0, Rect2(840, 1530, 150, 40), 0.3], [0, Rect2(950, 1320, 45, 45), 0.6],
	[1, Rect2(440, 560, 60, 180), 0.35], [1, Rect2(960, 560, 45, 180), 0.7], [1, Rect2(470, 890, 90, 160), 0.4],
	[1, Rect2(965, 880, 40, 160), 0.5], [1, Rect2(600, 640, 240, 260), 0.01], [1, Rect2(440, 320, 45, 45), 0.6], [1, Rect2(955, 1235, 45, 45), 0.6],
	[2, Rect2(30, 340, 170, 220), 0.35], [2, Rect2(210, 340, 50, 50), 0.4], [2, Rect2(300, 320, 100, 50), 0.8],
	[3, Rect2(30, 660, 90, 210), 0.4], [3, Rect2(320, 660, 60, 70), 0.4], [3, Rect2(320, 880, 70, 55), 0.5],
	[4, Rect2(20, 990, 380, 50), 0.5], [4, Rect2(120, 1130, 180, 80), 0.5], [4, Rect2(20, 1210, 75, 75), 0.9],
	[5, Rect2(1120, 340, 120, 60), 0.45], [5, Rect2(1290, 340, 120, 60), 0.45], [5, Rect2(1120, 490, 120, 60), 0.45], [5, Rect2(1290, 490, 120, 60), 0.45],
	[6, Rect2(1200, 660, 40, 280), 0.9], [6, Rect2(1320, 660, 40, 280), 0.9], [6, Rect2(1060, 890, 60, 50), 0.4], [6, Rect2(1060, 650, 50, 50), 0.4],
	[7, Rect2(1340, 1000, 70, 70), 0.6], [7, Rect2(1340, 1090, 70, 70), 0.6], [7, Rect2(1100, 1200, 160, 60), 0.45],
	[8, Rect2(150, 90, 300, 100), 0.45], [8, Rect2(20, 20, 40, 220), 0.8], [8, Rect2(600, 30, 90, 60), 0.5],
	[9, Rect2(1250, 40, 150, 100), 0.8], [9, Rect2(780, 40, 60, 60), 0.6], [9, Rect2(850, 40, 60, 60), 0.6], [9, Rect2(1380, 200, 45, 80), 0.7],
]


static func room_of(p: Vector2) -> int:
	for i in ROOMS.size():
		if i != HALL and ROOMS[i].has_point(p):
			return i
	return HALL


## Waypoints from one point to another through the doors (end included).
static func path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var a := room_of(from)
	var b := room_of(to)
	if a != b:
		if a != HALL:
			out.append(DOORS[a])
			out.append(_hall_side(a))
		if b != HALL:
			out.append(_hall_side(b))
			out.append(DOORS[b])
	out.append(to)
	return out


## Just inside the hall from a room's door.
static func _hall_side(room: int) -> Vector2:
	var d := DOORS[room]
	var c := ROOMS[HALL].get_center()
	var n := Vector2(signf(c.x - d.x), 0) if room >= 2 and room <= 7 else Vector2(0, signf(c.y - d.y))
	return d + n * 45.0


## A free spot inside a room, away from its walls.
static func random_spot(room: int, rng: RandomNumberGenerator) -> Vector2:
	var r := ROOMS[room].grow(-40.0)
	return Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))


## A dark hiding place in a room: a corner, or tucked beside furniture,
## away from the door and from where the survivor starts.
static func hiding_spot(room: int, rng: RandomNumberGenerator) -> Vector2:
	var r := ROOMS[room].grow(-30.0)
	var spots: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for f in FURNITURE:
		if int(f[0]) != room:
			continue
		var fr: Rect2 = f[1]
		var c := fr.get_center()
		spots.append(Vector2(fr.position.x - 24.0, c.y))
		spots.append(Vector2(fr.end.x + 24.0, c.y))
		spots.append(Vector2(c.x, fr.position.y - 24.0))
		spots.append(Vector2(c.x, fr.end.y + 24.0))
	var good: Array[Vector2] = []
	for p in spots:
		if not r.has_point(p) or p.distance_to(DOORS[room]) < 90.0 or p.distance_to(START_SPOT) < 260.0:
			continue
		var blocked := false
		for f in FURNITURE:
			if (f[1] as Rect2).grow(12.0).has_point(p):
				blocked = true
				break
		if not blocked:
			good.append(p)
	if good.is_empty():
		return random_spot(room, rng)
	return good[rng.randi() % good.size()] + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))


static var _wall_cache: Array[PackedVector2Array] = []


## True when nothing but doorways lies between two points (shots and
## sight stop at walls).
static func line_clear(a: Vector2, b: Vector2) -> bool:
	return clip(a, b) == b


## The point where a line from a toward b first meets a wall (b if none).
static func clip(a: Vector2, b: Vector2) -> Vector2:
	if _wall_cache.is_empty():
		_wall_cache = walls()
	var best := b
	var best_t := 1.0
	for seg in _wall_cache:
		var hit: Variant = Geometry2D.segment_intersects_segment(a, b, seg[0], seg[1])
		if hit != null:
			var t := a.distance_to(hit) / maxf(a.distance_to(b), 0.001)
			if t < best_t:
				best_t = t
				best = hit
	return best


## Wall segments: every room's outline with a gap at its door.
static func walls() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for i in ROOMS.size():
		if i == HALL:
			continue
		var r := ROOMS[i]
		var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for k in 4:
			var a: Vector2 = corners[k]
			var b: Vector2 = corners[(k + 1) % 4]
			var d: Vector2 = DOORS[i]
			var on_edge := absf((b - a).normalized().cross(d - a)) < 1.0 and (d - a).dot(b - d) >= 0.0
			if on_edge:
				var dir := (b - a).normalized()
				out.append(PackedVector2Array([a, d - dir * DOOR_WIDTH / 2.0]))
				out.append(PackedVector2Array([d + dir * DOOR_WIDTH / 2.0, b]))
			else:
				out.append(PackedVector2Array([a, b]))
	return out


## Can the survivor stand here (inside a room, or in a doorway)?
static func walkable(p: Vector2) -> bool:
	for r in ROOMS:
		if r.grow(-16.0).has_point(p):
			return true
	for i in DOORS.size():
		if i == HALL:
			continue
		var d := DOORS[i]
		var vertical := i >= 2 and i <= 7
		var half := Vector2(24, DOOR_WIDTH / 2.0 - 12.0) if vertical else Vector2(DOOR_WIDTH / 2.0 - 12.0, 24)
		if Rect2(d - half, half * 2.0).has_point(p):
			return true
	return false

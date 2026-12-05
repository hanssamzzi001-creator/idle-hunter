class_name FloorMap
extends RefCounted
## The apartment floor the survivor searches, in battle-field pixels.
## Rooms hang off the central hall (room 1) through one door each, so a
## path between any two rooms is: own door -> hall -> other room's door.

const START := 0
const HALL := 1
const LEFT := 2
const RIGHT := 3
const TOP := 4

## Room rectangles (the floor art draws them slightly larger).
const ROOMS: Array[Rect2] = [
	Rect2(0, 560, 720, 160),  # start room, survivor comes in here
	Rect2(150, 270, 420, 290),  # hall
	Rect2(0, 270, 150, 290),  # left room
	Rect2(570, 270, 150, 290),  # right room
	Rect2(0, 110, 720, 160),  # top room
]
## Each room's door into the hall (the hall has none).
const DOORS: Array[Vector2] = [
	Vector2(360, 560), Vector2(-1, -1), Vector2(150, 415), Vector2(570, 415), Vector2(360, 270),
]
## Search order and the spot the survivor checks in each room.
const SEARCH: Array[Vector2] = [
	Vector2(360, 490), Vector2(75, 415), Vector2(645, 415), Vector2(360, 330), Vector2(200, 190), Vector2(520, 190), Vector2(360, 200),
]
## Where the survivor waits for the floor's boss.
const BOSS_SPOT := Vector2(360, 470)
const BOSS_SPAWN := Vector2(360, 150)
## Share of a floor's zombies placed in each room.
const ROOM_WEIGHTS: Array[int] = [0, 3, 2, 2, 3]


static func room_of(p: Vector2) -> int:
	for i in [LEFT, RIGHT, HALL, TOP, START]:
		if ROOMS[i].has_point(p):
			return i
	if p.y >= 560.0:
		return START
	if p.y < 270.0:
		return TOP
	return LEFT if p.x < 150.0 else RIGHT if p.x > 570.0 else HALL


## Waypoints from one point to another through the doors (end included).
static func path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var a := room_of(from)
	var b := room_of(to)
	if a != b:
		if a != HALL:
			out.append(DOORS[a])
		if b != HALL:
			out.append(DOORS[b])
	out.append(to)
	return out


## A free spot inside a room, away from its walls.
static func random_spot(room: int, rng: RandomNumberGenerator) -> Vector2:
	var r := ROOMS[room].grow(-34.0)
	if room == TOP:
		r = Rect2(120, 150, 480, 90)
	return Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))

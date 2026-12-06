class_name FloorMap
extends RefCounted
## The searched building, in world pixels (the screen shows a 720-wide
## window of it and scrolls with the survivor). Each stage uses one of
## several layouts (apartment, office, warehouse, hospital, school).
##
## Every layout follows the same rules:
## - room 0 is the entrance at the bottom; the survivor starts just inside
##   the hall, in front of its door;
## - room 1 is the hall (corridor, open office, warehouse floor...);
## - every other room has one door, into its parent room (usually the
##   hall, sometimes another room: a vault behind the boss's office);
## - walls stop shots, sight and the flashlight; doorways do not;
## - furniture blocks walking (survivor and zombies path around it) but
##   not shots.

const START := 0
const HALL := 1
## Pathfinding grid cell (px) and how far bodies keep from furniture.
const CELL := 20.0
const FURNITURE_PAD := 14.0
const DOOR_WIDTH := 90.0

# --- Current layout (set by use_layout) --------------------------------------

static var current := -1
static var NAME := ""
static var SIZE := Vector2(1440, 1600)
static var ROOMS: Array[Rect2] = []
static var ROOM_NAMES: Array[String] = []
## Floor look per room (BattleView3D makes the textures).
static var FLOORS: Array[String] = []
## Each room's door into its parent (the hall has none: (-1, -1)).
static var DOORS: Array[Vector2] = []
static var PARENTS: Array[int] = []
## Where a new floor starts: inside the hall, in front of the entrance door.
static var START_SPOT := Vector2.ZERO
static var BOSS_SPAWN := Vector2.ZERO
## Zombies placed per room on a fresh floor.
static var ROOM_WEIGHTS: Array[int] = []
## Furniture: [room, rect, height in meters]. Kept low so it never hides
## the floor behind it from the steep camera.
static var FURNITURE: Array = []

static var _wall_cache: Array[PackedVector2Array] = []
static var _grid: AStarGrid2D
static var _cols := 0
static var _rows := 0
## 1 = a body can stand in this cell.
static var _free := PackedByteArray()
static var _path_cache := {}


# --- Layouts -------------------------------------------------------------------
# Room entry: [rect, name, floor, door, parent]. The hall's door is (-1, -1).

static func _layouts() -> Array[Dictionary]:
	var none := Vector2(-1, -1)
	return [
		# 0. Apartment: a big living hall up the middle, rooms on three sides.
		{
			"name": "아파트",
			"size": Vector2(1440, 1600),
			"rooms": [
				[Rect2(420, 1300, 600, 300), "현관", "tile", Vector2(720, 1300), HALL],
				[Rect2(420, 300, 600, 1000), "거실", "wood", none, -1],
				[Rect2(0, 300, 420, 330), "침실", "wood", Vector2(420, 465), HALL],
				[Rect2(0, 630, 420, 340), "욕실", "check", Vector2(420, 800), HALL],
				[Rect2(0, 970, 420, 330), "주방", "check", Vector2(420, 1135), HALL],
				[Rect2(1020, 300, 420, 330), "서재", "tile", Vector2(1020, 465), HALL],
				[Rect2(1020, 630, 420, 340), "창고", "concrete", Vector2(1020, 800), HALL],
				[Rect2(1020, 970, 420, 330), "세탁실", "tile", Vector2(1020, 1135), HALL],
				[Rect2(0, 0, 720, 300), "회의실", "concrete", Vector2(570, 300), HALL],
				[Rect2(720, 0, 720, 300), "기계실", "concrete", Vector2(870, 300), HALL],
			],
			"weights": [0, 2, 1, 1, 1, 1, 1, 1, 1, 1],
			"boss": Vector2(1080, 150),
			"furniture": [
				[0, Rect2(440, 1520, 160, 50), 0.5], [0, Rect2(840, 1530, 150, 40), 0.3], [0, Rect2(950, 1320, 45, 45), 0.6],
				[1, Rect2(440, 560, 60, 180), 0.35], [1, Rect2(960, 560, 45, 180), 0.7], [1, Rect2(470, 890, 90, 160), 0.4],
				[1, Rect2(965, 880, 40, 160), 0.5], [1, Rect2(600, 640, 240, 260), 0.01], [1, Rect2(440, 320, 45, 45), 0.6], [1, Rect2(955, 1235, 45, 45), 0.6],
				[2, Rect2(30, 340, 170, 220), 0.35], [2, Rect2(210, 340, 50, 50), 0.4], [2, Rect2(300, 320, 100, 50), 0.8],
				[3, Rect2(30, 660, 90, 210), 0.4], [3, Rect2(320, 660, 60, 70), 0.4], [3, Rect2(320, 880, 70, 55), 0.5],
				[4, Rect2(20, 990, 380, 50), 0.5], [4, Rect2(120, 1130, 180, 80), 0.5], [4, Rect2(20, 1210, 75, 75), 0.9],
				[5, Rect2(1120, 340, 120, 60), 0.45], [5, Rect2(1290, 340, 120, 60), 0.45], [5, Rect2(1120, 490, 120, 60), 0.45], [5, Rect2(1290, 490, 120, 60), 0.45],
				[6, Rect2(1200, 700, 40, 200), 0.9], [6, Rect2(1320, 700, 40, 200), 0.9], [6, Rect2(1060, 890, 60, 50), 0.4], [6, Rect2(1060, 650, 50, 50), 0.4],
				[7, Rect2(1340, 1000, 70, 70), 0.6], [7, Rect2(1340, 1090, 70, 70), 0.6], [7, Rect2(1100, 1200, 160, 60), 0.45],
				[8, Rect2(150, 90, 300, 100), 0.45], [8, Rect2(20, 20, 40, 220), 0.8], [8, Rect2(600, 30, 90, 60), 0.5],
				[9, Rect2(1250, 40, 150, 100), 0.8], [9, Rect2(780, 40, 60, 60), 0.6], [9, Rect2(850, 40, 60, 60), 0.6], [9, Rect2(1380, 200, 45, 80), 0.7],
			],
		},
		# 1. Office: an open-plan floor of desk islands, offices around it,
		# the vault behind the boss's office.
		{
			"name": "사무실",
			"size": Vector2(1600, 1500),
			"rooms": [
				[Rect2(650, 1250, 300, 250), "로비", "tile", Vector2(800, 1250), HALL],
				[Rect2(300, 350, 1000, 900), "업무 공간", "tile", none, -1],
				[Rect2(0, 350, 300, 450), "탕비실", "check", Vector2(300, 575), HALL],
				[Rect2(0, 800, 300, 450), "화장실", "check", Vector2(300, 1025), HALL],
				[Rect2(1300, 350, 300, 500), "사장실", "wood", Vector2(1300, 600), HALL],
				[Rect2(1300, 850, 300, 400), "서버실", "concrete", Vector2(1300, 1050), HALL],
				[Rect2(300, 0, 550, 350), "회의실", "wood", Vector2(575, 350), HALL],
				[Rect2(850, 0, 450, 350), "자료실", "tile", Vector2(1075, 350), HALL],
				[Rect2(1300, 0, 300, 350), "금고", "concrete", Vector2(1450, 350), 4],
				[Rect2(300, 1250, 350, 250), "경비실", "tile", Vector2(475, 1250), HALL],
				[Rect2(950, 1250, 350, 250), "비품 창고", "concrete", Vector2(1125, 1250), HALL],
			],
			"weights": [0, 3, 1, 1, 1, 1, 1, 1, 0, 1, 1],
			"boss": Vector2(1420, 200),
			"furniture": [
				[0, Rect2(680, 1430, 110, 45), 0.5], [0, Rect2(880, 1280, 45, 45), 0.6],
				# desk islands with a wide aisle down the middle
				[1, Rect2(400, 470, 190, 90), 0.45], [1, Rect2(400, 660, 190, 90), 0.45], [1, Rect2(400, 850, 190, 90), 0.45],
				[1, Rect2(1010, 470, 190, 90), 0.45], [1, Rect2(1010, 660, 190, 90), 0.45], [1, Rect2(1010, 850, 190, 90), 0.45],
				[1, Rect2(320, 1170, 45, 45), 0.6], [1, Rect2(1225, 1150, 50, 70), 0.6], [1, Rect2(700, 600, 200, 300), 0.01],
				[2, Rect2(20, 380, 60, 380), 0.5], [2, Rect2(130, 530, 110, 110), 0.45], [2, Rect2(220, 370, 60, 60), 0.9],
				[3, Rect2(20, 830, 80, 90), 0.6], [3, Rect2(20, 940, 80, 90), 0.6], [3, Rect2(20, 1050, 80, 90), 0.6], [3, Rect2(220, 1160, 60, 70), 0.5],
				[4, Rect2(1380, 520, 150, 70), 0.45], [4, Rect2(1330, 770, 180, 50), 0.4], [4, Rect2(1555, 560, 30, 200), 0.9],
				[5, Rect2(1410, 880, 40, 200), 0.9], [5, Rect2(1500, 880, 40, 200), 0.9], [5, Rect2(1330, 1180, 80, 45), 0.5],
				[6, Rect2(420, 110, 300, 110), 0.45], [6, Rect2(315, 20, 20, 150), 0.9],
				[7, Rect2(900, 40, 360, 35), 0.9], [7, Rect2(900, 150, 250, 35), 0.9],
				[8, Rect2(1330, 30, 240, 50), 0.8], [8, Rect2(1520, 120, 50, 120), 0.7],
				[9, Rect2(330, 1420, 150, 60), 0.45], [9, Rect2(590, 1290, 40, 150), 0.9],
				[10, Rect2(1200, 1290, 80, 80), 0.6], [10, Rect2(1200, 1400, 80, 80), 0.5], [10, Rect2(980, 1420, 120, 60), 0.5],
			],
		},
		# 2. Warehouse: a huge floor of tall shelf rows; side rooms, the
		# freezer behind the cold room, the machine room at the back.
		{
			"name": "물류창고",
			"size": Vector2(1500, 1700),
			"rooms": [
				[Rect2(500, 1450, 500, 250), "하역장", "concrete", Vector2(750, 1450), HALL],
				[Rect2(250, 250, 1000, 1200), "적재 구역", "concrete", none, -1],
				[Rect2(0, 1050, 250, 400), "사무소", "tile", Vector2(250, 1250), HALL],
				[Rect2(0, 650, 250, 400), "휴게실", "wood", Vector2(250, 850), HALL],
				[Rect2(0, 250, 250, 400), "탈의실", "check", Vector2(250, 450), HALL],
				[Rect2(1250, 250, 250, 600), "냉장실", "tile", Vector2(1250, 550), HALL],
				[Rect2(1250, 0, 250, 250), "냉동실", "tile", Vector2(1375, 250), 5],
				[Rect2(1250, 850, 250, 600), "포장실", "concrete", Vector2(1250, 1150), HALL],
				[Rect2(250, 0, 500, 250), "보일러실", "concrete", Vector2(500, 250), HALL],
				[Rect2(750, 0, 500, 250), "기계실", "concrete", Vector2(1000, 250), HALL],
			],
			"weights": [0, 3, 1, 1, 1, 1, 1, 1, 1, 0],
			"boss": Vector2(900, 160),
			"furniture": [
				[0, Rect2(530, 1600, 120, 80), 0.5], [0, Rect2(880, 1580, 90, 90), 0.6],
				# shelf rows either side of the main aisle
				[1, Rect2(340, 380, 50, 340), 0.9], [1, Rect2(490, 380, 50, 340), 0.9],
				[1, Rect2(340, 880, 50, 340), 0.9], [1, Rect2(490, 880, 50, 340), 0.9],
				[1, Rect2(960, 380, 50, 340), 0.9], [1, Rect2(1110, 380, 50, 340), 0.9],
				[1, Rect2(960, 880, 50, 340), 0.9], [1, Rect2(1110, 880, 50, 340), 0.9],
				[1, Rect2(640, 500, 80, 80), 0.5], [1, Rect2(800, 1060, 80, 80), 0.5], [1, Rect2(840, 700, 60, 110), 0.6],
				[2, Rect2(30, 1340, 150, 60), 0.45], [2, Rect2(20, 1080, 30, 150), 0.9],
				[3, Rect2(60, 780, 120, 120), 0.45], [3, Rect2(20, 670, 60, 50), 0.9], [3, Rect2(30, 980, 180, 45), 0.4],
				[4, Rect2(20, 280, 40, 330), 0.9], [4, Rect2(120, 380, 40, 180), 0.35],
				[5, Rect2(1440, 280, 40, 280), 0.9], [5, Rect2(1455, 620, 30, 180), 0.9],
				[6, Rect2(1290, 40, 40, 150), 0.9], [6, Rect2(1420, 40, 50, 150), 0.9],
				[7, Rect2(1330, 950, 40, 380), 0.5], [7, Rect2(1420, 1300, 60, 100), 0.5],
				[8, Rect2(300, 40, 140, 120), 0.9], [8, Rect2(600, 30, 120, 40), 0.6],
				[9, Rect2(1050, 50, 160, 110), 0.8], [9, Rect2(790, 30, 60, 60), 0.6],
			],
		},
		# 3. Hospital: one long corridor with wards on both sides, the
		# isolation room and prep room further in, the morgue at the end.
		{
			"name": "병원",
			"size": Vector2(1500, 1700),
			"rooms": [
				[Rect2(450, 1450, 600, 250), "응급실 입구", "tile", Vector2(750, 1450), HALL],
				[Rect2(560, 200, 380, 1250), "복도", "tile", none, -1],
				[Rect2(160, 200, 400, 300), "병실 A", "wood", Vector2(560, 350), HALL],
				[Rect2(160, 500, 400, 300), "병실 B", "wood", Vector2(560, 650), HALL],
				[Rect2(160, 800, 400, 300), "처치실", "check", Vector2(560, 950), HALL],
				[Rect2(160, 1100, 400, 350), "약제실", "tile", Vector2(560, 1275), HALL],
				[Rect2(0, 200, 160, 600), "격리실", "concrete", Vector2(160, 350), 2],
				[Rect2(940, 200, 400, 400), "수술실", "check", Vector2(940, 400), HALL],
				[Rect2(940, 600, 400, 400), "회복실", "wood", Vector2(940, 800), HALL],
				[Rect2(940, 1000, 400, 450), "간호사실", "tile", Vector2(940, 1225), HALL],
				[Rect2(560, 0, 380, 200), "영안실", "concrete", Vector2(750, 200), HALL],
				[Rect2(1340, 200, 160, 400), "수술 준비실", "tile", Vector2(1340, 400), 7],
			],
			"weights": [0, 2, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1],
			"boss": Vector2(830, 120),
			"furniture": [
				[0, Rect2(480, 1600, 200, 50), 0.5], [0, Rect2(850, 1560, 160, 40), 0.35],
				[1, Rect2(590, 500, 50, 110), 0.45], [1, Rect2(880, 860, 40, 40), 0.5], [1, Rect2(895, 1080, 30, 110), 0.35], [1, Rect2(575, 1060, 30, 100), 0.35],
				[2, Rect2(250, 370, 70, 110), 0.45], [2, Rect2(380, 370, 70, 110), 0.45], [2, Rect2(470, 220, 60, 50), 0.5],
				[3, Rect2(190, 530, 130, 70), 0.45], [3, Rect2(190, 700, 130, 70), 0.45], [3, Rect2(370, 720, 130, 60), 0.45],
				[4, Rect2(270, 900, 140, 80), 0.5], [4, Rect2(180, 820, 40, 150), 0.9], [4, Rect2(470, 1030, 60, 50), 0.5],
				[5, Rect2(190, 1130, 300, 35), 0.9], [5, Rect2(190, 1230, 280, 35), 0.9], [5, Rect2(190, 1370, 250, 40), 0.5],
				[6, Rect2(40, 600, 80, 130), 0.45], [6, Rect2(20, 230, 50, 60), 0.6],
				[7, Rect2(1080, 330, 140, 70), 0.5], [7, Rect2(1250, 230, 60, 60), 0.8], [7, Rect2(980, 520, 60, 50), 0.6],
				[8, Rect2(1000, 630, 130, 70), 0.45], [8, Rect2(1180, 630, 130, 70), 0.45], [8, Rect2(1180, 900, 130, 70), 0.45],
				[9, Rect2(1050, 1050, 200, 50), 0.5], [9, Rect2(1200, 1100, 50, 150), 0.5], [9, Rect2(1290, 1300, 40, 130), 0.9],
				[10, Rect2(580, 20, 340, 50), 0.9], [10, Rect2(590, 100, 110, 50), 0.45],
				[11, Rect2(1440, 230, 40, 120), 0.5], [11, Rect2(1370, 520, 100, 50), 0.45],
			],
		},
		# 4. School: a long hallway left to right, classrooms above and
		# below, a prep room behind the science lab.
		{
			"name": "학교",
			"size": Vector2(1600, 1250),
			"rooms": [
				[Rect2(720, 820, 260, 330), "중앙 현관", "tile", Vector2(850, 820), HALL],
				[Rect2(100, 600, 1500, 220), "복도", "wood", none, -1],
				[Rect2(100, 150, 400, 450), "1반 교실", "wood", Vector2(300, 600), HALL],
				[Rect2(500, 150, 400, 450), "2반 교실", "wood", Vector2(700, 600), HALL],
				[Rect2(900, 150, 400, 450), "교무실", "tile", Vector2(1100, 600), HALL],
				[Rect2(1300, 150, 300, 450), "과학실", "check", Vector2(1450, 600), HALL],
				[Rect2(1300, 0, 300, 150), "과학 준비실", "concrete", Vector2(1450, 150), 5],
				[Rect2(900, 0, 400, 150), "방송실", "concrete", Vector2(1100, 150), 4],
				[Rect2(100, 820, 300, 400), "화장실", "check", Vector2(250, 820), HALL],
				[Rect2(400, 820, 320, 400), "보건실", "tile", Vector2(560, 820), HALL],
				[Rect2(980, 820, 370, 400), "음악실", "wood", Vector2(1165, 820), HALL],
				[Rect2(1350, 820, 250, 400), "체육 창고", "concrete", Vector2(1475, 820), HALL],
			],
			"weights": [0, 2, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1],
			"boss": Vector2(1400, 95),
			"furniture": [
				[0, Rect2(735, 1000, 30, 130), 0.9], [0, Rect2(935, 1000, 30, 130), 0.9],
				[1, Rect2(400, 610, 180, 35), 0.9], [1, Rect2(1200, 610, 170, 35), 0.9], [1, Rect2(330, 780, 140, 30), 0.35], [1, Rect2(1010, 780, 50, 30), 0.6],
				[2, Rect2(160, 230, 50, 40), 0.45], [2, Rect2(270, 230, 50, 40), 0.45], [2, Rect2(380, 230, 50, 40), 0.45],
				[2, Rect2(160, 330, 50, 40), 0.45], [2, Rect2(270, 330, 50, 40), 0.45], [2, Rect2(380, 330, 50, 40), 0.45],
				[2, Rect2(160, 430, 50, 40), 0.45], [2, Rect2(380, 430, 50, 40), 0.45], [2, Rect2(230, 165, 140, 35), 0.5],
				[3, Rect2(560, 230, 50, 40), 0.45], [3, Rect2(670, 230, 50, 40), 0.45], [3, Rect2(780, 230, 50, 40), 0.45],
				[3, Rect2(560, 330, 50, 40), 0.45], [3, Rect2(780, 330, 50, 40), 0.45], [3, Rect2(560, 430, 50, 40), 0.45],
				[3, Rect2(670, 430, 50, 40), 0.45], [3, Rect2(780, 430, 50, 40), 0.45], [3, Rect2(630, 165, 140, 35), 0.5],
				[4, Rect2(940, 250, 130, 70), 0.45], [4, Rect2(1160, 250, 120, 70), 0.45], [4, Rect2(940, 400, 130, 70), 0.45], [4, Rect2(1160, 400, 120, 70), 0.45],
				[5, Rect2(1340, 260, 170, 50), 0.5], [5, Rect2(1340, 400, 170, 50), 0.5], [5, Rect2(1560, 200, 30, 150), 0.9],
				[6, Rect2(1320, 15, 200, 30), 0.9],
				[7, Rect2(950, 20, 120, 40), 0.5], [7, Rect2(1180, 20, 100, 40), 0.6],
				[8, Rect2(120, 1100, 70, 100), 0.6], [8, Rect2(200, 1100, 70, 100), 0.6], [8, Rect2(280, 1100, 70, 100), 0.6], [8, Rect2(340, 880, 40, 120), 0.5],
				[9, Rect2(430, 1140, 120, 60), 0.45], [9, Rect2(580, 1140, 120, 60), 0.45], [9, Rect2(620, 860, 80, 50), 0.45],
				[10, Rect2(1000, 1000, 120, 60), 0.6], [10, Rect2(1110, 1100, 170, 30), 0.4], [10, Rect2(1110, 1165, 170, 30), 0.4],
				[11, Rect2(1380, 1100, 180, 90), 0.3], [11, Rect2(1380, 880, 50, 60), 0.6],
			],
		},
	]


static var _all: Array[Dictionary] = []


static func layout_count() -> int:
	if _all.is_empty():
		_all = _layouts()
	return _all.size()


static func layout_name(i: int) -> String:
	layout_count()
	return str(_all[i]["name"])


## A building picked at random for a new stage, never the one just
## searched (so the same map doesn't come twice in a row).
static func random_layout(rng: RandomNumberGenerator) -> int:
	var n := layout_count()
	if current < 0 or n < 2:
		return rng.randi() % n
	var pick := rng.randi() % (n - 1)
	return pick + 1 if pick >= current else pick


## Switch to a layout (no-op if it is already the current one).
static func use_layout(i: int) -> void:
	layout_count()
	i = clampi(i, 0, _all.size() - 1)
	if i == current:
		return
	current = i
	var l: Dictionary = _all[i]
	NAME = l["name"]
	SIZE = l["size"]
	ROOMS.clear()
	ROOM_NAMES.clear()
	FLOORS.clear()
	DOORS.clear()
	PARENTS.clear()
	for r in l["rooms"]:
		ROOMS.append(r[0])
		ROOM_NAMES.append(r[1])
		FLOORS.append(r[2])
		DOORS.append(r[3])
		PARENTS.append(r[4])
	ROOM_WEIGHTS.clear()
	for w in l["weights"]:
		ROOM_WEIGHTS.append(int(w))
	FURNITURE = l["furniture"]
	BOSS_SPAWN = l["boss"]
	var d := DOORS[START]
	START_SPOT = d + Vector2(0, -75)
	_wall_cache = _build_walls()
	_build_grid()
	_path_cache.clear()


static func _ensure() -> void:
	if current < 0:
		use_layout(0)


# --- Rooms -----------------------------------------------------------------

static func room_of(p: Vector2) -> int:
	_ensure()
	for i in ROOMS.size():
		if i != HALL and ROOMS[i].has_point(p):
			return i
	return HALL


## True when the door of `room` sits on a left/right wall (people pass it
## sideways).
static func door_vertical(room: int) -> bool:
	var r := ROOMS[room]
	var d := DOORS[room]
	return is_equal_approx(d.x, r.position.x) or is_equal_approx(d.x, r.end.x)


## A free spot inside a room, away from its walls and furniture.
static func random_spot(room: int, rng: RandomNumberGenerator) -> Vector2:
	_ensure()
	var r := ROOMS[room].grow(-40.0)
	var p := r.get_center()
	for i in 24:
		p = Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
		if is_free(p):
			return p
	return _nearest_free(p)


## Somewhere to shuffle to inside the room that can be walked to in a
## straight line (no furniture in the way). Stays put if none is found.
static func wander_spot(room: int, from: Vector2, rng: RandomNumberGenerator) -> Vector2:
	_ensure()
	var r := ROOMS[room].grow(-40.0)
	for i in 12:
		var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
		if is_free(p) and _grid_clear(from, p):
			return p
	return from


## A dark hiding place in a room: a corner, or tucked beside furniture,
## away from the doors and from where the survivor starts.
static func hiding_spot(room: int, rng: RandomNumberGenerator) -> Vector2:
	_ensure()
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
		if not r.has_point(p) or p.distance_to(START_SPOT) < 260.0 or not is_free(p):
			continue
		var near_door := false
		for i in DOORS.size():
			if i != HALL and (i == room or PARENTS[i] == room) and p.distance_to(DOORS[i]) < 90.0:
				near_door = true
		if not near_door:
			good.append(p)
	if good.is_empty():
		return random_spot(room, rng)
	var pick := good[rng.randi() % good.size()] + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
	return pick if walkable(pick) else good[0]


# --- Walls and sight -------------------------------------------------------

## True when nothing but doorways lies between two points (shots and
## sight stop at walls).
static func line_clear(a: Vector2, b: Vector2) -> bool:
	return clip(a, b) == b


## The point where a line from a toward b first meets a wall (b if none).
static func clip(a: Vector2, b: Vector2) -> Vector2:
	_ensure()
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


## Wall segments: the outline of every room (shared walls drawn once),
## with a gap at each door.
static func walls() -> Array[PackedVector2Array]:
	_ensure()
	return _wall_cache


static func _build_walls() -> Array[PackedVector2Array]:
	# Collect edges per line: horizontal by y, vertical by x.
	var hor := {}
	var ver := {}
	for r in ROOMS:
		for y in [r.position.y, r.end.y]:
			if not hor.has(y):
				hor[y] = []
			hor[y].append(Vector2(r.position.x, r.end.x))
		for x in [r.position.x, r.end.x]:
			if not ver.has(x):
				ver[x] = []
			ver[x].append(Vector2(r.position.y, r.end.y))
	var out: Array[PackedVector2Array] = []
	for y in hor:
		var gaps: Array = []
		for i in DOORS.size():
			if i != HALL and is_equal_approx(DOORS[i].y, y) and not door_vertical(i):
				gaps.append(Vector2(DOORS[i].x - DOOR_WIDTH / 2.0, DOORS[i].x + DOOR_WIDTH / 2.0))
		for s in _cut(_union(hor[y]), gaps):
			out.append(PackedVector2Array([Vector2(s.x, y), Vector2(s.y, y)]))
	for x in ver:
		var gaps: Array = []
		for i in DOORS.size():
			if i != HALL and is_equal_approx(DOORS[i].x, x) and door_vertical(i):
				gaps.append(Vector2(DOORS[i].y - DOOR_WIDTH / 2.0, DOORS[i].y + DOOR_WIDTH / 2.0))
		for s in _cut(_union(ver[x]), gaps):
			out.append(PackedVector2Array([Vector2(x, s.x), Vector2(x, s.y)]))
	return out


## Merge overlapping 1D intervals (Vector2(start, end)).
static func _union(spans: Array) -> Array:
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var out: Array = []
	for s in spans:
		if not out.is_empty() and s.x <= out.back().y + 0.5:
			out[out.size() - 1] = Vector2(out.back().x, maxf(out.back().y, s.y))
		else:
			out.append(s)
	return out


## Remove gap intervals from spans.
static func _cut(spans: Array, gaps: Array) -> Array:
	var out := spans
	for g in gaps:
		var next: Array = []
		for s in out:
			if g.y <= s.x or g.x >= s.y:
				next.append(s)
				continue
			if g.x > s.x + 1.0:
				next.append(Vector2(s.x, g.x))
			if g.y < s.y - 1.0:
				next.append(Vector2(g.y, s.y))
		out = next
	return out


# --- Walking ---------------------------------------------------------------

## Inside a room or a doorway (furniture not counted).
static func _open(p: Vector2) -> bool:
	for r in ROOMS:
		if r.grow(-16.0).has_point(p):
			return true
	for i in DOORS.size():
		if i == HALL:
			continue
		var d := DOORS[i]
		var half := Vector2(24, DOOR_WIDTH / 2.0 - 12.0) if door_vertical(i) else Vector2(DOOR_WIDTH / 2.0 - 12.0, 24)
		if Rect2(d - half, half * 2.0).has_point(p):
			return true
	return false


static func _in_furniture(p: Vector2, pad: float) -> bool:
	for f in FURNITURE:
		if float(f[2]) >= 0.05 and (f[1] as Rect2).grow(pad).has_point(p):
			return true
	return false


## Can the survivor stand here (inside a room or a doorway, not in
## furniture)?
static func walkable(p: Vector2) -> bool:
	_ensure()
	return _open(p) and not _in_furniture(p, 10.0)


## Walkable with room to spare around furniture, and reachable from the
## start (pockets boxed in by furniture don't count).
static func is_free(p: Vector2) -> bool:
	_ensure()
	return _roomy(p) and _cell_free(_cell(p))


static func _roomy(p: Vector2) -> bool:
	return _open(p) and not _in_furniture(p, FURNITURE_PAD)


## Free cells cut off from the start (behind furniture) in the current
## layout; they are left out of the walkable grid.
static var pocket_cells := 0


static func _build_grid() -> void:
	_cols = ceili(SIZE.x / CELL)
	_rows = ceili(SIZE.y / CELL)
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, _cols, _rows)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = Vector2(CELL / 2.0, CELL / 2.0)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	_free = PackedByteArray()
	_free.resize(_cols * _rows)
	for y in _rows:
		for x in _cols:
			# A cell is free only if all of it can be stood on.
			var c := Vector2((x + 0.5) * CELL, (y + 0.5) * CELL)
			var h := CELL / 2.0
			var ok := _roomy(c) and walkable(c + Vector2(-h, -h)) and walkable(c + Vector2(h, -h)) \
					and walkable(c + Vector2(-h, h)) and walkable(c + Vector2(h, h))
			_free[y * _cols + x] = 1 if ok else 0
	# Keep only what can be reached from the start.
	var seen := PackedByteArray()
	seen.resize(_cols * _rows)
	var s := _cell(START_SPOT)
	var todo: Array[Vector2i] = [s]
	seen[s.y * _cols + s.x] = 1
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if _cell_free(n) and seen[n.y * _cols + n.x] == 0:
				seen[n.y * _cols + n.x] = 1
				todo.append(n)
	pocket_cells = 0
	for i in _free.size():
		if _free[i] == 1 and seen[i] == 0:
			_free[i] = 0
			pocket_cells += 1
		if _free[i] == 0:
			_grid.set_point_solid(Vector2i(i % _cols, i / _cols), true)


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / CELL), 0, _cols - 1), clampi(int(p.y / CELL), 0, _rows - 1))


static func _cell_free(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _cols and c.y < _rows and _free[c.y * _cols + c.x] == 1


## Straight walk from a to b stays on free cells.
static func _grid_clear(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / (CELL * 0.4)) + 1
	for i in n + 1:
		if not _cell_free(_cell(a.lerp(b, float(i) / n))):
			return false
	return true


static func _nearest_free_cell(c: Vector2i) -> Vector2i:
	if _cell_free(c):
		return c
	for ring in range(1, 6):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) == ring and _cell_free(c + Vector2i(dx, dy)):
					return c + Vector2i(dx, dy)
	return c


static func _nearest_free(p: Vector2) -> Vector2:
	var c := _nearest_free_cell(_cell(p))
	return (Vector2(c) + Vector2(0.5, 0.5)) * CELL


## Waypoints from one point to another, through doors and around
## furniture (end included).
static func path(from: Vector2, to: Vector2) -> Array[Vector2]:
	_ensure()
	var out: Array[Vector2] = []
	if _grid_clear(from, to):
		out.append(to)
		return out
	var a := _nearest_free_cell(_cell(from))
	var b := _nearest_free_cell(_cell(to))
	var key := Vector4i(a.x, a.y, b.x, b.y)
	var pts: Array
	if _path_cache.has(key):
		pts = _path_cache[key]
	else:
		pts = _smooth(_grid.get_point_path(a, b, true))
		if _path_cache.size() > 3000:
			_path_cache.clear()
		_path_cache[key] = pts
	# Skip corners the walker can already cut from where it stands.
	var start := 0
	while start + 1 < pts.size() and _grid_clear(from, pts[start + 1]):
		start += 1
	for i in range(start, pts.size()):
		out.append(pts[i])
	if out.is_empty() or out.back().distance_to(to) > 1.0:
		out.append(to)
	return out


## Keep only the corners of a grid path (string pulling).
static func _smooth(raw: PackedVector2Array) -> Array:
	var out: Array = []
	if raw.is_empty():
		return out
	var anchor := raw[0]
	var i := 1
	while i < raw.size():
		if not _grid_clear(anchor, raw[i]):
			anchor = raw[i - 1]
			out.append(anchor)
		i += 1
	out.append(raw[raw.size() - 1])
	return out

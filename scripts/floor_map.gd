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
const FURNITURE_PAD := 16.0
const DOOR_WIDTH := 90.0

# --- Current layout (set by use_layout) --------------------------------------

static var current := -1
static var NAME := ""
static var SIZE := Vector2(1440, 1600)
## The street in front of the entrance door: every floor starts out here
## and the camp stands here, facing the door (empty when the entrance is
## not on the bottom wall).
static var YARD := Rect2()
## The building's front door: in the bottom wall of the entrance room,
## opening onto the yard (INF when there is no yard).
static var ENTRANCE := Vector2.INF
const YARD_SIZE := Vector2(460, 290)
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
## Map look (MapDecor): solid wall blocks inside rooms (L-shaped rooms,
## pillars, half walls), wall breaches between neighbouring rooms
## ([centre, vertical, width]), floor marks ([room, rect, kind, angle])
## and loose debris ([room, pos, size px, height m, angle]) for the view.
static var SOLIDS: Array[Rect2] = []
## Shaped blocks (curves): [points, height m, room]. Height >= 2 is wall
## (stops sight and shots, drawn black); lower ones are furniture-like
## (curved counters) and only stop walking.
static var POLYS: Array = []
static var _poly_grown: Array = []  # [grown points, bbox] per POLYS entry
static var BREACHES: Array = []
static var DECALS: Array = []
static var RUBBLE: Array = []
## The floor follows a real building's plan (RealPlans): decor keeps to
## wear and tear instead of reshaping rooms.
static var REAL := false
## Rooms that are open ground (a complex's yard and gate): fenced, no roof.
static var OUTDOOR: Array = []
## POLYS height that marks a corner cut off the building's outline:
## outside ground, a wall along its slanted or curved side.
const CUT_H := 4.0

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


## Stages 1-10 use the hand-made floors; from 11 the building is
## generated and grows until stage 50; after that the run goes down
## basement floors of the same building (one per stage, new layout each).
const HANDMADE_UNTIL := 10
const GROW_UNTIL := 50
## Largest floor, in portrait screens (720 x 1280).
const MAX_SCREENS := 6.0

## Key of the map in use (theme and stage), so a re-search keeps it.
static var key := ""
## Floor plan skeleton of the current map (MapPlans).
static var PLAN := 0
## Room the boss waits in.
static var BOSS_ROOM := -1


static func growth(stage: int) -> float:
	return clampf(float(stage - HANDMADE_UNTIL - 1) / float(GROW_UNTIL - HANDMADE_UNTIL - 1), 0.0, 1.0)


## Basement level for a stage (0 = above ground).
static func basement(stage: int) -> int:
	return maxi(stage - GROW_UNTIL, 0)


## A building theme picked at random for a new stage, never the one just
## searched (so the same map doesn't come twice in a row).
static func random_layout(rng: RandomNumberGenerator) -> int:
	var n := layout_count()
	if current < 0 or n < 2:
		return rng.randi() % n
	var pick := rng.randi() % (n - 1)
	return pick + 1 if pick >= current else pick


## The building of the current card (MapDeck), its colours, the light over
## it and what the start yard looks out on (the 3D view reads these).
static var CARD := ""
static var LOOK := ""
static var LIGHT := "noon"
static var FRONT := "street"


## Switch to the building a card (MapDeck.deal) stands for. Returns true if
## the map changed.
static func use_card(card: Dictionary, stage: int) -> bool:
	if card["id"] == MapDeck.RUIN:
		return _use_ruin(card, stage)
	var c := MapDeck.info(card["id"])
	var changed := use_map(int(c["theme"]), stage, int(c["plan"]), card["id"], int(card["salt"]))
	CARD = card["id"]
	LOOK = card["look"]
	LIGHT = card["light"]
	# Below ground there is no street, garden or rail yard to stand in.
	FRONT = "under" if basement(stage) > 0 else str(c["front"])
	return changed


static func _use_ruin(card: Dictionary, stage: int) -> bool:
	var k := "ruin:%d:%s:%s:%s:%d" % [stage, card["shape"], card["kind"], card["site"], int(card["salt"])]
	if k == key:
		return false
	layout_count()
	RuinMap.use(card, stage)
	LIGHT = "lamps" if basement(stage) > 0 else str(card["light"])
	if stage <= HANDMADE_UNTIL:
		_clear_hazard()
	else:
		_place_hazard(stage)
	PLAN = RuinMap.PLAN
	key = k
	return true


## Switch to the building of `theme` for `stage`. Returns true if the map
## changed.
static func use_map(theme: int, stage: int, plan := -1, id := "", salt := 0) -> bool:
	layout_count()
	theme = clampi(theme, 0, _all.size() - 1)
	var k := "%d:%d" % [theme, stage if stage > HANDMADE_UNTIL or id != "" else 0]
	if id != "":
		k += ":%s:%d" % [id, salt]
	if k == key:
		return false
	RuinMap.clear()
	CARD = ""
	LOOK = ""
	LIGHT = "noon"
	FRONT = "street"
	if plan < 0:
		plan = MapPlans.plan_for(theme, stage)
	if stage <= HANDMADE_UNTIL and plan == 0:
		_apply(_all[theme], theme)
		_clear_hazard()
	else:
		# Keep the floor within about six screens.
		var g := growth(stage)
		var seed_value := stage * 7919 + theme * 131 + salt * 104729
		var l := MapPlans.generate(theme, g, seed_value, plan, id)
		for tries in 20:
			var sz: Vector2 = l["size"]
			if sz.x * sz.y <= MAX_SCREENS * 720.0 * 1280.0:
				break
			if tries % 2 == 1:
				g *= 0.85
			seed_value += 1
			l = MapPlans.generate(theme, g, seed_value, plan, id)
		_apply(l, theme)
		_settle_generated(l)
		if stage <= HANDMADE_UNTIL:
			_clear_hazard()
		else:
			_place_hazard(stage)
		var b := basement(stage)
		if b > 0:
			NAME = "%s 지하 %d층" % [NAME, b] if not NAME.begins_with("지하") else "%s %d층" % [NAME, b]
			ROOM_NAMES[START] = "계단"
	PLAN = plan
	key = k
	return true


# --- Zone themes (hazards) ----------------------------------------------------
# A generated floor may have one hazard for the whole floor:
#  blackout: cleared rooms stay dark, flashlight and sight reach less;
#  flood: some rooms (and part of the hall) stand in water, which slows
#    everyone down;
#  fire: burning patches that hurt the survivor and zombies in them.
# Special zombie kinds per hazard are chosen in Balance (another thread);
# Battle._zone_theme(pos) asks hazard_at(pos).

const HAZARDS: Array[String] = ["blackout", "flood", "fire"]
const HAZARD_NAMES := {"blackout": "정전", "flood": "침수", "fire": "화재"}
const WATER_SLOW := 0.6
const DARK_REACH := 0.75
## Burn per second, as a share of max hp.
const FIRE_HERO_DPS := 0.08
const FIRE_ZOMBIE_DPS := 0.2

static var HAZARD := ""
static var WATER: Array[Rect2] = []
static var FIRES: Array[Rect2] = []


## Which hazard a stage's floor has ("" for none). Deterministic per stage.
static func hazard_for_stage(stage: int) -> String:
	if stage <= HANDMADE_UNTIL:
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = stage * 977 + 13
	var chance := 0.8 if basement(stage) > 0 else 0.35 + 0.35 * growth(stage)
	if rng.randf() >= chance:
		return ""
	return HAZARDS[rng.randi() % HAZARDS.size()]


## The zone theme at a point: the floor's hazard (it covers the floor).
static func hazard_at(_pos: Vector2) -> String:
	return HAZARD


static func in_water(p: Vector2) -> bool:
	for r in WATER:
		if r.has_point(p) and (not RuinMap.active() or RuinMap.in_round(r, p)):
			return true
	return false


static func in_fire(p: Vector2) -> bool:
	for r in FIRES:
		if r.has_point(p) and (not RuinMap.active() or RuinMap.in_round(r, p)):
			return true
	return false


## Movement multiplier at a point (water slows).
static func speed_at(p: Vector2) -> float:
	return WATER_SLOW if not WATER.is_empty() and in_water(p) else 1.0


## Flashlight and sight reach multiplier on this floor.
static func reach_mult() -> float:
	return DARK_REACH if HAZARD == "blackout" else 1.0


static func _clear_hazard() -> void:
	HAZARD = ""
	WATER.clear()
	FIRES.clear()


static func _place_hazard(stage: int, forced := "") -> void:
	_clear_hazard()
	HAZARD = forced if forced != "" else hazard_for_stage(stage)
	var rng := RandomNumberGenerator.new()
	rng.seed = stage * 6151 + 7
	if RuinMap.active():
		RuinMap.place_hazard(HAZARD, rng, growth(stage))
		return
	if HAZARD == "flood":
		for i in ROOMS.size():
			if i == START or i == HALL:
				continue
			if rng.randf() < 0.45:
				WATER.append(ROOMS[i].grow(-2.0))
		# A band of the hall too, away from the start.
		var h := ROOMS[HALL]
		var y := rng.randf_range(h.position.y + 60.0, maxf(h.position.y + 60.0, START_SPOT.y - 700.0))
		var hh := minf(rng.randf_range(260, 480), START_SPOT.y - 250.0 - y)
		var band := Rect2(h.position.x, y, h.size.x, hh).intersection(h)
		if hh >= 150.0 and band.size.y >= 150.0:
			WATER.append(band)
	elif HAZARD == "fire":
		var want := 4 + int(6.0 * growth(stage))
		for attempt in want * 8:
			if FIRES.size() >= want:
				break
			var room := 2 + rng.randi() % maxi(ROOMS.size() - 2, 1)
			var c := random_spot(room, rng)
			var sz := Vector2(rng.randf_range(70, 130), rng.randf_range(70, 130)).snapped(Vector2(10, 10))
			var r := Rect2(c - sz / 2.0, sz)
			var ok := c.distance_to(START_SPOT) > 320.0 and room != BOSS_ROOM and ROOMS[room].grow(-10.0).encloses(r)
			for d in DOORS:
				if d != Vector2(-1, -1) and r.grow(90.0).has_point(d):
					ok = false
			for f in FIRES:
				if f.grow(60.0).intersects(r):
					ok = false
			if ok:
				FIRES.append(r)


## Debug: put a given hazard on the current floor.
static func force_hazard(name: String, stage: int) -> void:
	_place_hazard(maxi(stage, HANDMADE_UNTIL + 1), name)


## Switch to a hand-made layout.
static func use_layout(i: int) -> void:
	use_map(i, 1)


static func _apply(l: Dictionary, theme: int) -> void:
	current = theme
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
	BOSS_ROOM = int(l.get("boss_room", room_of(BOSS_SPAWN)))
	YARD = Rect2()
	ENTRANCE = Vector2.INF
	var r0 := ROOMS[START]
	# With no yard (something of the building lies below the entrance
	# room), start just inside the entrance room by its outer wall, not
	# by its door deep into the building.
	START_SPOT = Vector2(r0.get_center().x, r0.end.y - minf(70.0, r0.size.y / 2.0))
	var front := Vector2(r0.get_center().x, r0.end.y)
	# Only when nothing else of the building lies below the entrance room.
	var below_clear := true
	for i in ROOMS.size():
		if i != START and ROOMS[i].intersects(Rect2(front.x - YARD_SIZE.x / 2.0, front.y + 1.0, YARD_SIZE.x, YARD_SIZE.y)):
			below_clear = false
	if below_clear:
		ENTRANCE = front
		YARD = Rect2(front.x - YARD_SIZE.x / 2.0, front.y, YARD_SIZE.x, YARD_SIZE.y)
		SIZE.y = maxf(SIZE.y, YARD.end.y + 20.0)
		# Far enough from the door for the 진지 to spread out in front.
		START_SPOT = front + Vector2(0, 170)
		# Keep the way in clear of furniture.
		var lane := Rect2(front.x - 80.0, front.y - 110.0, 160.0, 110.0)
		var kept: Array = []
		for f in FURNITURE:
			if not (f[1] as Rect2).intersects(lane):
				kept.append(f)
		FURNITURE = kept
	# Real-building plans bring their own pillars, shaped walls and floor
	# marks (parking lines, stair landings); MapDecor adds to them.
	SOLIDS.clear()
	for s in l.get("solids", []):
		SOLIDS.append(s)
	POLYS = (l.get("polys", []) as Array).duplicate(true)
	DECALS = (l.get("decals", []) as Array).duplicate(true)
	RUBBLE.clear()
	REAL = bool(l.get("real", false))
	OUTDOOR = (l.get("outdoor", []) as Array).duplicate()
	_poly_grown.clear()
	# Wide openings between corridor pieces of a generated plan.
	BREACHES = (l.get("links", []) as Array).duplicate(true)
	_build_grid()
	MapDecor.decorate(theme, hash([NAME, ROOMS.size(), SIZE, BOSS_SPAWN, ROOMS.back()]))
	_wall_cache = _build_walls()
	_path_cache.clear()


## Generated floors: furniture that cuts a room off is taken out, and the
## boss is put on a reachable spot of its room.
static func _settle_generated(l: Dictionary) -> void:
	for pass_i in 4:
		var cut: Array[int] = []
		for i in ROOMS.size():
			if not _room_reachable(i):
				cut.append(i)
		if cut.is_empty():
			break
		var keep: Array = []
		for f in FURNITURE:
			var drop := false
			for i in cut:
				# The room and the rooms on the way to it; in the hall only
				# what stands near the doors on the way.
				var k := i
				while k > HALL:
					if int(f[0]) == k and pass_i > 0:
						drop = true
					if int(f[0]) == HALL and PARENTS[k] == HALL and (f[1] as Rect2).grow(200.0).has_point(DOORS[k]):
						drop = true
					# Room-to-room floors: whatever stands by a door on the way.
					if (int(f[0]) == k or int(f[0]) == PARENTS[k]) and (f[1] as Rect2).grow(150.0).has_point(DOORS[k]):
						drop = true
					k = PARENTS[k]
			if not drop:
				keep.append(f)
		if pass_i == 3:
			keep = []
		FURNITURE = keep
		l["furniture"] = keep
		_build_grid()
	if not is_free(BOSS_SPAWN) or room_of(BOSS_SPAWN) != BOSS_ROOM:
		var r := ROOMS[BOSS_ROOM]
		BOSS_SPAWN = _nearest_free(r.get_center())
		if not is_free(BOSS_SPAWN) or room_of(BOSS_SPAWN) != BOSS_ROOM:
			# Small furnished rooms: the free spot nearest the middle.
			var best := INF
			var y := r.position.y + 30.0
			while y < r.end.y - 20.0:
				var x := r.position.x + 30.0
				while x < r.end.x - 20.0:
					var p := Vector2(x, y)
					var d := p.distance_to(r.get_center())
					if d < best and is_free(p) and room_of(p) == BOSS_ROOM:
						best = d
						BOSS_SPAWN = p
					x += 10.0
				y += 10.0


static func _room_reachable(i: int) -> bool:
	var r := ROOMS[i].grow(-20.0)
	var c0 := _cell(r.position)
	var c1 := _cell(r.end)
	for y in range(c0.y, c1.y + 1):
		for x in range(c0.x, c1.x + 1):
			if _cell_free(Vector2i(x, y)) and room_of((Vector2(x, y) + Vector2(0.5, 0.5)) * CELL) == i:
				return true
	return false


static func _ensure() -> void:
	if current < 0:
		use_layout(0)


# --- Rooms -----------------------------------------------------------------

static func room_of(p: Vector2) -> int:
	_ensure()
	if YARD.has_area() and YARD.has_point(p):
		return START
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
	# Crowded room: any free cell of it.
	var cells: Array[Vector2] = []
	var c0 := _cell(ROOMS[room].position)
	var c1 := _cell(ROOMS[room].end)
	for y in range(c0.y, c1.y + 1):
		for x in range(c0.x, c1.x + 1):
			var q := (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL
			if _cell_free(Vector2i(x, y)) and room_of(q) == room and walkable(q):
				cells.append(q)
	if not cells.is_empty():
		return cells[rng.randi() % cells.size()]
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
		if ENTRANCE != Vector2.INF and is_equal_approx(ENTRANCE.y, y):
			gaps.append(Vector2(ENTRANCE.x - DOOR_WIDTH / 2.0, ENTRANCE.x + DOOR_WIDTH / 2.0))
		for b in BREACHES:
			if not b[1] and is_equal_approx(b[0].y, y):
				gaps.append(Vector2(b[0].x - b[2] / 2.0, b[0].x + b[2] / 2.0))
		for s in _cut(_union(hor[y]), gaps):
			out.append(PackedVector2Array([Vector2(s.x, y), Vector2(s.y, y)]))
	for x in ver:
		var gaps: Array = []
		for i in DOORS.size():
			if i != HALL and is_equal_approx(DOORS[i].x, x) and door_vertical(i):
				gaps.append(Vector2(DOORS[i].y - DOOR_WIDTH / 2.0, DOORS[i].y + DOOR_WIDTH / 2.0))
		for b in BREACHES:
			if b[1] and is_equal_approx(b[0].x, x):
				gaps.append(Vector2(b[0].y - b[2] / 2.0, b[0].y + b[2] / 2.0))
		for s in _cut(_union(ver[x]), gaps):
			out.append(PackedVector2Array([Vector2(x, s.x), Vector2(x, s.y)]))
	# Corners cut off the building's outline (CUT_H): the straight walls
	# there are taken out, the cut's slanted or curved side becomes wall.
	var cuts: Array = []
	for pl in POLYS:
		if is_equal_approx(float(pl[1]), CUT_H):
			var g := Geometry2D.offset_polygon(pl[0], 2.0, Geometry2D.JOIN_MITER)
			var gp: PackedVector2Array = g[0] if not g.is_empty() else pl[0]
			var bb := Rect2(gp[0], Vector2.ZERO)
			for q in gp:
				bb = bb.expand(q)
			cuts.append([gp, bb])
	if not cuts.is_empty():
		var clipped: Array[PackedVector2Array] = []
		for seg in out:
			var parts: Array = [seg]
			var sb := Rect2(seg[0], Vector2.ZERO).expand(seg[1])
			for c in cuts:
				if not (c[1] as Rect2).grow(1.0).intersects(sb.grow(1.0)):
					continue
				var next: Array = []
				for part in parts:
					next.append_array(Geometry2D.clip_polyline_with_polygon(part, c[0]))
				parts = next
			for part in parts:
				var pp: PackedVector2Array = part
				for k in pp.size() - 1:
					if pp[k].distance_to(pp[k + 1]) > 1.0:
						clipped.append(PackedVector2Array([pp[k], pp[k + 1]]))
		out = clipped
	for pl in POLYS:
		if float(pl[1]) >= 2.0:
			var pts: PackedVector2Array = pl[0]
			var cut := is_equal_approx(float(pl[1]), CUT_H)
			var rr: Rect2 = ROOMS[int(pl[2])] if cut and int(pl[2]) >= 0 and int(pl[2]) < ROOMS.size() else Rect2()
			for k in pts.size():
				var a := pts[k]
				var b := pts[(k + 1) % pts.size()]
				if cut and _on_border(a, rr) and _on_border(b, rr) and (is_equal_approx(a.x, b.x) or is_equal_approx(a.y, b.y)):
					continue
				out.append(PackedVector2Array([a, b]))
	# Solid blocks inside rooms stop shots and sight on all four sides.
	for r in SOLIDS:
		var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for k in 4:
			out.append(PackedVector2Array([c[k], c[(k + 1) % 4]]))
	return out


## Every doorway as the gap it leaves in the wall: [centre, vertical,
## width]. A door that falls inside or against a wider opening on the same
## wall line is one gap with it, so door posts stand where the wall ends.
static func doorways() -> Array:
	_ensure()
	var doors: Array = []
	for i in DOORS.size():
		if i != HALL:
			doors.append([DOORS[i], door_vertical(i), DOOR_WIDTH])
	if ENTRANCE != Vector2.INF:
		doors.append([ENTRANCE, false, DOOR_WIDTH])
	var gaps := doors + BREACHES
	var out: Array = []
	for d in doors:
		var ax := 1 if d[1] else 0
		var span := Vector2(d[0][ax] - d[2] / 2.0, d[0][ax] + d[2] / 2.0)
		var grew := true
		while grew:
			grew = false
			for g in gaps:
				if g[1] != d[1] or not is_equal_approx(g[0][1 - ax], d[0][1 - ax]):
					continue
				var lo: float = g[0][ax] - g[2] / 2.0
				var hi: float = g[0][ax] + g[2] / 2.0
				# _cut drops wall ends of 1 px or less.
				if lo <= span.y + 1.0 and hi >= span.x - 1.0 and (lo < span.x or hi > span.y):
					span = Vector2(minf(lo, span.x), maxf(hi, span.y))
					grew = true
		var c: Vector2 = d[0]
		c[ax] = (span.x + span.y) / 2.0
		var gap := [c, d[1], span.y - span.x]
		if not gap in out:
			out.append(gap)
	return out


static func _on_border(p: Vector2, r: Rect2) -> bool:
	return r.grow(1.0).has_point(p) and not r.grow(-1.0).has_point(p)


## Walkable gap of a breach (like a doorway).
static func _breach_rect(b: Array) -> Rect2:
	var half := Vector2(24, b[2] / 2.0 - 12.0) if b[1] else Vector2(b[2] / 2.0 - 12.0, 24)
	return Rect2(b[0] - half, half * 2.0)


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
static func _entrance_rect() -> Rect2:
	var half := Vector2(DOOR_WIDTH / 2.0 - 12.0, 24)
	return Rect2(ENTRANCE - half, half * 2.0)


static func _open(p: Vector2) -> bool:
	if RuinMap.active():
		return _cell_free(_cell(p))
	for r in SOLIDS:
		if r.grow(16.0).has_point(p):
			return false
	if _in_poly(p):
		return false
	for b in BREACHES:
		if _breach_rect(b).has_point(p):
			return true
	if YARD.has_area() and (YARD.grow(-16.0).has_point(p) or _entrance_rect().has_point(p)):
		return true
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


## Grown outlines of the shaped blocks (16 px margin like walls).
static func refresh_polys() -> void:
	_poly_grown.clear()
	for pl in POLYS:
		var g := Geometry2D.offset_polygon(pl[0], 16.0, Geometry2D.JOIN_MITER)
		var pts: PackedVector2Array = g[0] if not g.is_empty() else pl[0]
		var bb := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			bb = bb.expand(q)
		_poly_grown.append([pts, bb])


static func _in_poly(p: Vector2) -> bool:
	for g in _poly_grown:
		if (g[1] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, g[0]):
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


## Not inside a wall or a piece of furniture (looser than walkable: what
## the tests hold paths to).
static func passable(p: Vector2) -> bool:
	_ensure()
	if RuinMap.active():
		# The walk grid keeps 13 px or more off things: a few px over the
		# corner of a blocked cell touches nothing.
		for d in [Vector2.ZERO, Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
			if _cell_free(_cell(p + d)):
				return true
		return false
	return _open(p) and not _in_furniture(p, 4.0)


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
	refresh_polys()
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
	# Rasterize instead of testing every point: a lattice of cell corners
	# (step CELL) and of cell centres. A cell is free when it lies inside
	# rooms/doorways (centre and four corners) and doesn't touch any
	# furniture's margin.
	var cw := _cols + 1
	var corners := PackedByteArray()
	corners.resize(cw * (_rows + 1))
	var centres := PackedByteArray()
	centres.resize(_cols * _rows)
	var open_rects: Array[Rect2] = []
	for r in ROOMS:
		open_rects.append(r.grow(-16.0))
	if YARD.has_area():
		open_rects.append(YARD.grow(-16.0))
		open_rects.append(_entrance_rect())
	for i in DOORS.size():
		if i == HALL:
			continue
		var d := DOORS[i]
		var half := Vector2(24, DOOR_WIDTH / 2.0 - 12.0) if door_vertical(i) else Vector2(DOOR_WIDTH / 2.0 - 12.0, 24)
		open_rects.append(Rect2(d - half, half * 2.0))
	for b in BREACHES:
		open_rects.append(_breach_rect(b))
	for r in open_rects:
		_raster(corners, cw, _rows + 1, r, 0.0, 1)
		_raster(centres, _cols, _rows, r, 0.5, 1)
	for r in SOLIDS:
		_raster(corners, cw, _rows + 1, r.grow(16.0), 0.0, 0)
		_raster(centres, _cols, _rows, r.grow(16.0), 0.5, 0)
	for g in _poly_grown:
		var bb: Rect2 = g[1]
		for y in range(maxi(floori(bb.position.y / CELL), 0), mini(ceili(bb.end.y / CELL) + 1, _rows + 1)):
			for x in range(maxi(floori(bb.position.x / CELL), 0), mini(ceili(bb.end.x / CELL) + 1, cw)):
				if Geometry2D.is_point_in_polygon(Vector2(x, y) * CELL, g[0]):
					corners[y * cw + x] = 0
				if x < _cols and y < _rows and Geometry2D.is_point_in_polygon((Vector2(x, y) + Vector2(0.5, 0.5)) * CELL, g[0]):
					centres[y * _cols + x] = 0
	for f in FURNITURE:
		if float(f[2]) < 0.05:
			continue
		# Any cell touching the furniture's 10 px margin is blocked, so a
		# walk through free cells never brushes against it.
		var fr := (f[1] as Rect2).grow(10.0)
		var x0 := maxi(floori(fr.position.x / CELL), 0)
		var x1 := mini(ceili(fr.end.x / CELL) - 1, _cols - 1)
		var y0 := maxi(floori(fr.position.y / CELL), 0)
		var y1 := mini(ceili(fr.end.y / CELL) - 1, _rows - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				centres[y * _cols + x] = 0
	_free = PackedByteArray()
	_free.resize(_cols * _rows)
	for y in _rows:
		for x in _cols:
			if centres[y * _cols + x] == 1 and corners[y * cw + x] == 1 and corners[y * cw + x + 1] == 1 \
					and corners[(y + 1) * cw + x] == 1 and corners[(y + 1) * cw + x + 1] == 1:
				_free[y * _cols + x] = 1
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


## Set every lattice point (i + off) * CELL inside r (Rect2.has_point
## rules) to v.
static func _raster(buf: PackedByteArray, w: int, h: int, r: Rect2, off: float, v: int) -> void:
	var x0 := maxi(ceili(r.position.x / CELL - off), 0)
	var x1 := mini(ceili(r.end.x / CELL - off) - 1, w - 1)
	var y0 := maxi(ceili(r.position.y / CELL - off), 0)
	var y1 := mini(ceili(r.end.y / CELL - off) - 1, h - 1)
	for y in range(y0, y1 + 1):
		var row := y * w
		for x in range(x0, x1 + 1):
			buf[row + x] = v


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / CELL), 0, _cols - 1), clampi(int(p.y / CELL), 0, _rows - 1))


static func _cell_free(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _cols and c.y < _rows and _free[c.y * _cols + c.x] == 1


## Straight walk from a to b stays on free cells: every cell the line
## passes through (grid traversal, both neighbours at exact corners).
static func _grid_clear(a: Vector2, b: Vector2) -> bool:
	var p := a / CELL
	var q := b / CELL
	var c := Vector2i(floori(p.x), floori(p.y))
	var end := Vector2i(floori(q.x), floori(q.y))
	if not _cell_free(c):
		return false
	var d := q - p
	var sx := 1 if d.x > 0 else -1
	var sy := 1 if d.y > 0 else -1
	var tdx := absf(1.0 / d.x) if d.x != 0.0 else INF
	var tdy := absf(1.0 / d.y) if d.y != 0.0 else INF
	var tx := ((floorf(p.x) + 1.0 - p.x) if d.x > 0 else (p.x - floorf(p.x))) * tdx if d.x != 0.0 else INF
	var ty := ((floorf(p.y) + 1.0 - p.y) if d.y > 0 else (p.y - floorf(p.y))) * tdy if d.y != 0.0 else INF
	var guard := 0
	while c != end and guard < 4000:
		guard += 1
		if absf(tx - ty) < 1e-9:
			if not _cell_free(c + Vector2i(sx, 0)) or not _cell_free(c + Vector2i(0, sy)):
				return false
			c += Vector2i(sx, sy)
			tx += tdx
			ty += tdy
		elif tx < ty:
			c.x += sx
			tx += tdx
		else:
			c.y += sy
			ty += tdy
		if tx > 1.0 + 1e-9 and ty > 1.0 + 1e-9 and c != end:
			# Floating error: finish on the end cell.
			return _cell_free(end)
		if not _cell_free(c):
			return false
	return true


static func _nearest_free_cell(c: Vector2i) -> Vector2i:
	if _cell_free(c):
		return c
	for ring in range(1, 40 if RuinMap.active() else 6):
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
	var a := _entry_cell(from)
	var b := _nearest_free_cell(_cell(to))
	var key := Vector4i(a.x, a.y, b.x, b.y)
	var pts: Array
	if _path_cache.has(key):
		pts = _path_cache[key]
	else:
		# Cell centres (get_point_path's offset handling varies by version).
		var raw := PackedVector2Array()
		for id in _grid.get_id_path(a, b, true):
			raw.append((Vector2(id) + Vector2(0.5, 0.5)) * CELL)
		pts = _smooth(raw)
		if _path_cache.size() > 3000:
			_path_cache.clear()
		_path_cache[key] = pts
	# Skip corners the walker can already cut from where it stands.
	var start := 0
	while start + 1 < pts.size() and _grid_clear(from, pts[start + 1]):
		start += 1
	# The path starts at the middle of the cell. From elsewhere in it (or from
	# a blocked one) the first corner may be behind something: go to the middle
	# first, or the walker steps into a blocked cell, is sent back and never
	# gets on (a boss stood still for hours, 2026-12-23).
	if start == 0 and not pts.is_empty() and not _grid_clear(from, pts[0]):
		out.append((Vector2(a) + Vector2(0.5, 0.5)) * CELL)
	for i in range(start, pts.size()):
		out.append(pts[i])
	if out.is_empty() or out.back().distance_to(to) > 1.0:
		out.append(to)
	# Walkers turn to the next point within 6 px of one. Name this one twice
	# while the next is not in the clear, so that they go all the way.
	var off := from.distance_to(out[0])
	if out.size() > 1 and off < 6.5 and off > 0.5 and not _grid_clear(from, out[1]):
		out.insert(0, out[0])
	return out


## The free cell a walker sets out from: its own, or from a blocked one the
## closest that no wall stands in front of.
static func _entry_cell(p: Vector2) -> Vector2i:
	var c := _cell(p)
	if _cell_free(c):
		return c
	var best := Vector2i(-1, -1)
	var best_d := INF
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var n := c + Vector2i(dx, dy)
			var m := (Vector2(n) + Vector2(0.5, 0.5)) * CELL
			if _cell_free(n) and p.distance_to(m) < best_d and line_clear(p, m):
				best_d = p.distance_to(m)
				best = n
	return best if best_d < INF else _nearest_free_cell(c)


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

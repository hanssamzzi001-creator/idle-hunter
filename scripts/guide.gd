extends Node
## First-time guide (이드 chose A + C mixed):
## - a guide quest line under the kill count always shows the next thing to
##   do and its reward; tap it when done to take the reward;
## - menus start locked (캐릭터, 가방, 진지, 미션, 출석) and open one by one
##   along the guide, each with a "새 기능 열림" card; the next guide step
##   then points a finger at the new button.
## After the scripted steps it keeps going with "reach stage N" goals.
##
## References: Supersonic "Optimizing FTUE" (core loop first, one thing at a
## time, early rewards), Game Developer FTUE best practices.
## Saves that already played before the guide existed start fully open.

signal changed
## A feature just opened: show its card.
signal unlocked(feature: String)

const PATH := "user://guide.json"
const FEATURES := ["char", "bag", "camp", "daily", "attend"]

## Feature cards: title, icon (UiKit), text.
const CARDS := {
	"char": ["캐릭터", "person", "레벨이 오르면 포인트가 생겨요.\n화력·체력·명중에 나눠 올리세요."],
	"bag": ["가방", "bag", "좀비와 보스가 떨어뜨린 총·방어구를\n끼고 강화해요. 같은 것 3개로 합성하면\n등급이 올라요."],
	"camp": ["드론", "drone", "드론·실드·전기 충격·미사일을 골드로\n강화해요. 드론이 요원을 따라다녀요."],
	"daily": ["일일 미션", "list", "매일 다섯 가지 미션을 하고\n점수 상자를 열어요. 밤 12시에 새로 바뀌어요."],
	"attend": ["출석", "calendar", "하루 한 번 들어오면 보상을 받아요.\n7일째엔 보스급 장비 상자.\n빠진 날이 있어도 처음으로 안 돌아가요."],
}

## Scripted steps: text, kind of check, goal, reward (Daily reward dict),
## feature it opens when claimed, button the finger points at.
const STEPS := [
	{"text": "스틱을 밀어 움직이기", "check": "move", "goal": 1, "reward": {"hunt": 2}, "point": "stick"},
	{"text": "좀비 %d마리 처치", "check": "kills", "goal": 10, "reward": {"hunt": 3}, "open": "char"},
	{"text": "캐릭터에서 능력치 올리기", "check": "stat", "goal": 1, "reward": {"hunt": 3}, "point": "char"},
	{"text": "첫 보스 처치", "check": "bosses", "goal": 1, "reward": {"box": false}, "open": "bag"},
	{"text": "가방에서 장비 강화하기", "check": "upgrades", "goal": 1, "reward": {"scrap": 10}, "point": "bag"},
	{"text": "스테이지 %s 도달", "check": "stage", "goal": 3, "reward": {"hunt": 5}, "open": "attend"},
	{"text": "출석 보상 받기", "check": "attend", "goal": 1, "reward": {"scrap": 10}, "point": "attend"},
	{"text": "스테이지 %s 도달", "check": "stage", "goal": 4, "reward": {"hunt": 5}, "open": "camp"},
	{"text": "드론 강화하기", "check": "camp", "goal": 1, "reward": {"scrap": 15}, "point": "camp"},
	{"text": "스테이지 %s 도달", "check": "stage", "goal": 5, "reward": {"hunt": 8}, "open": "daily"},
	{"text": "일일 미션 보상 받기", "check": "mission", "goal": 1, "reward": {"box": false}, "point": "daily"},
]

var step := 0
var opened: Array = []
var moved := false
var _ready_cache := false
var _camp_base := -1
## The endless "reach stage N" goal, fixed once set (bug sweep 12-22: it
## moved up with max_stage and could never be reached). 0 = pick a new one.
var _endless_goal := 0
var _t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# SafeFile: main, else finished temp copy, else backup. If none can be
	# read, a player with progress gets everything open (never re-locked).
	var d: Variant = SafeFile.read_json(PATH)
	if d is Dictionary:
		step = maxi(0, int(d.get("step", 0)))
		opened = []
		for f in d.get("opened", []):
			if str(f) in FEATURES or str(f).begins_with("skill:"):
				opened.append(str(f))
		_camp_base = int(d.get("camp_base", -1))
		_endless_goal = int(d.get("endless_goal", 0))
	elif GameState.max_stage > 1 or GameState.level > 1:
		# Played before the guide existed: everything open, endless goals.
		step = STEPS.size()
		opened = FEATURES.duplicate()
		save()
	else:
		save()


func is_open(feature: String) -> bool:
	return feature in opened


func done() -> bool:
	return step >= STEPS.size()


## The current step as a dict (endless "stage" goals after the script).
func current() -> Dictionary:
	if step < STEPS.size():
		return STEPS[step]
	# The next multiple-of-3 stage past the best so far, kept until claimed.
	# Picked again after a rebirth (max_stage starts over below the goal).
	var next := (GameState.max_stage / 3 + 1) * 3 + 1
	if _endless_goal <= 0 or _endless_goal > next:
		_endless_goal = next
		save()
	return {"text": "스테이지 %s 도달", "check": "stage", "goal": _endless_goal, "reward": {"hunt": 10}}


func title() -> String:
	return "가이드 %d" % (step + 1)


func text() -> String:
	var s := current()
	var t: String = s["text"]
	if "%d" in t:
		return t % int(s["goal"])
	if "%s" in t:
		return t % Balance.stage_label(int(s["goal"]))
	return t


## Progress toward the goal (clamped), for "7 / 10".
func progress() -> int:
	var s := current()
	var goal := int(s["goal"])
	var v := 0
	match str(s["check"]):
		"move":
			# Idle players who never touch the stick are not held up.
			v = 1 if moved or GameState.count("kills") >= 15 else 0
		"kills":
			v = GameState.count("kills") - int(_base("kills"))
		"stat":
			v = int(GameState.stats["atk"]) + int(GameState.stats["hp"]) + int(GameState.stats["crit"])
		"bosses":
			v = GameState.count("bosses")
		"upgrades":
			v = GameState.count("upgrades")
		"stage":
			v = GameState.max_stage
		"attend":
			v = 0 if Daily.attend_ready() else 1
		"camp":
			v = 1 if _camp_total() > _camp_base else 0
		"mission":
			v = mini(Daily.claimed.size() + Daily.chests.size(), 1)
	return clampi(v, 0, goal)


func show_count() -> bool:
	return str(current()["check"]) in ["kills"]


func is_ready() -> bool:
	return progress() >= int(current()["goal"])


func reward_text() -> String:
	return Daily.reward_text(current()["reward"])


var _bases := {}


func _base(counter: String) -> int:
	if not _bases.has(counter):
		_bases[counter] = 0
	return _bases[counter]


func _camp_total() -> int:
	var n := 0
	for k in GameState.defenses:
		n += int(GameState.defenses[k])
	return n


func claim() -> String:
	if not is_ready():
		return ""
	var s := current()
	var txt := Daily.grant(s["reward"])
	step += 1
	_endless_goal = 0
	if s.has("open"):
		open_feature(str(s["open"]))
	_on_step_start()
	save()
	changed.emit()
	return txt


func open_feature(f: String) -> void:
	if f in opened:
		return
	opened.append(f)
	save()
	unlocked.emit(f)
	changed.emit()


func _on_step_start() -> void:
	if step < STEPS.size() and STEPS[step]["check"] == "camp":
		_camp_base = _camp_total()


## The stick was used (battle calls this once).
func note_moved() -> void:
	if not moved:
		moved = true
		changed.emit()


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.3:
		return
	_t = 0.0
	var r := is_ready()
	if r != _ready_cache:
		_ready_cache = r
		changed.emit()


func save() -> void:
	SafeFile.write_json(PATH, {"step": step, "opened": opened, "camp_base": _camp_base, "endless_goal": _endless_goal})


## 게임 데이터 초기화: the guide starts over with everything locked.
func reset() -> void:
	step = 0
	opened = []
	moved = false
	_camp_base = -1
	_endless_goal = 0
	save()
	changed.emit()

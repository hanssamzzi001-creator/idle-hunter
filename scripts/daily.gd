extends Node
## 일일 미션 + 출석 (daily missions and the 7-day login calendar).
##
## Missions reset at local midnight: five tasks worth 20 points each, and
## chests at 40 / 70 / 100 points. Progress is read from the lifetime
## record (GameState.count) minus a snapshot taken when the day started,
## plus two counters kept here (skills cast, gear found).
##
## Attendance: one claim a day moves to the next box; a missed day does
## not send it back to day 1 (references: Game Developer "science & craft
## of daily rewards", ironSource "forgiving streak"). Day 7 is the big box.
## Kept in its own file so a rebirth never touches it.

signal changed

const PATH := "user://daily.json"

## id, text, counter, goal. Reward: hunting minutes of gold, or scrap kills.
const MISSIONS := [
	{"id": "kills", "text": "좀비 %d마리 처치", "goal": 200, "reward": {"hunt": 5}},
	{"id": "bosses", "text": "보스 %d번 처치", "goal": 2, "reward": {"scrap": 15}},
	{"id": "upgrades", "text": "장비 강화 %d번", "goal": 3, "reward": {"hunt": 5}},
	{"id": "skills", "text": "스킬 %d번 쓰기", "goal": 10, "reward": {"scrap": 15}},
	{"id": "drops", "text": "장비 %d개 얻기", "goal": 3, "reward": {"hunt": 5}},
]
const MISSION_POINTS := 20
const CHESTS := [
	{"at": 40, "reward": {"hunt": 15}},
	{"at": 70, "reward": {"scrap": 40}},
	{"at": 100, "reward": {"box": true, "hunt": 10}},
]
## Day 1..7 of the attendance loop.
const ATTEND := [
	{"hunt": 10},
	{"scrap": 20},
	{"box": false},
	{"hunt": 20},
	{"scrap": 50},
	{"hunt": 30},
	{"box": true, "scrap": 100},
]

var day := ""
var base := {}
var own := {"skills": 0, "drops": 0}
var claimed: Array = []
var chests: Array = []
var att_count := 0
var att_last := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	GameState.item_dropped.connect(func(_it: Dictionary, kept: bool) -> void:
		if kept:
			note("drops"))
	_roll_day()


static func today() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]


## Seconds until local midnight (the reset timer).
static func seconds_to_reset() -> int:
	var d := Time.get_datetime_dict_from_system()
	return 86400 - (int(d["hour"]) * 3600 + int(d["minute"]) * 60 + int(d["second"]))


func _process(_delta: float) -> void:
	if Engine.get_process_frames() % 120 == 0 and today() != day:
		_roll_day()


func _roll_day() -> void:
	if day == today():
		return
	day = today()
	base = {}
	for k in ["kills", "bosses", "upgrades"]:
		base[k] = GameState.count(k)
	own = {"skills": 0, "drops": 0}
	claimed = []
	chests = []
	save()
	changed.emit()


func note(counter: String) -> void:
	_roll_day()
	own[counter] = int(own.get(counter, 0)) + 1
	save()
	changed.emit()


func progress(m: Dictionary) -> int:
	var id: String = m["id"]
	var v := int(own[id]) if own.has(id) else GameState.count(id) - int(base.get(id, 0))
	return clampi(v, 0, int(m["goal"]))


func mission_done(m: Dictionary) -> bool:
	return progress(m) >= int(m["goal"])


func points() -> int:
	return claimed.size() * MISSION_POINTS


func claim_mission(id: String) -> String:
	for m in MISSIONS:
		if m["id"] == id and mission_done(m) and not id in claimed:
			claimed.append(id)
			var txt := grant(m["reward"])
			save()
			changed.emit()
			return txt
	return ""


func chest_ready(i: int) -> bool:
	return points() >= int(CHESTS[i]["at"]) and not i in chests


func claim_chest(i: int) -> String:
	if not chest_ready(i):
		return ""
	chests.append(i)
	var txt := grant(CHESTS[i]["reward"])
	save()
	changed.emit()
	return txt


## Everything ready to take (missions, then chests).
func claim_all() -> String:
	var got: Array = []
	for m in MISSIONS:
		var t := claim_mission(m["id"])
		if t != "":
			got.append(t)
	for i in CHESTS.size():
		var t := claim_chest(i)
		if t != "":
			got.append(t)
	return "\n".join(got)


func missions_ready() -> int:
	var n := 0
	for m in MISSIONS:
		if mission_done(m) and not m["id"] in claimed:
			n += 1
	for i in CHESTS.size():
		if chest_ready(i):
			n += 1
	return n


# --- Attendance --------------------------------------------------------------

func attend_ready() -> bool:
	return att_last != today()


## 0-based box in the 7-day loop that today's claim takes (or took).
func attend_index() -> int:
	return (att_count - (0 if attend_ready() else 1)) % ATTEND.size()


func claim_attend(mult := 1.0) -> String:
	if not attend_ready():
		return ""
	var r: Dictionary = ATTEND[att_count % ATTEND.size()]
	att_count += 1
	att_last = today()
	var txt := grant(r, mult)
	save()
	changed.emit()
	return txt


# --- Rewards -------------------------------------------------------------------

## What a reward gives at the current stage: gold and exp of N minutes of
## hunting, scrap worth N kills, a gear box (boss box = a boss drop).
func reward_values(r: Dictionary, mult := 1.0) -> Dictionary:
	var out := {}
	if r.has("hunt"):
		var kills := GameState.kills_per_minute() * float(r["hunt"])
		out["gold"] = kills * Balance.kill_gold(GameState.stage) * mult
		out["xp"] = kills * Balance.kill_exp(GameState.stage) * mult
	if r.has("scrap"):
		out["scrap"] = int(ceil(float(r["scrap"]) * Balance.scrap_per_kill(GameState.stage) * mult))
	if r.has("box"):
		out["box"] = bool(r["box"])
	return out


## Short text for a reward card ("사냥 10분치", "고철 +20", "장비 상자").
static func reward_text(r: Dictionary) -> String:
	var parts: Array = []
	if r.has("box"):
		parts.append("보스급 장비 상자" if r["box"] else "장비 상자")
	if r.has("hunt"):
		parts.append("골드 사냥 %d분치" % int(r["hunt"]))
	if r.has("scrap"):
		# The amount actually paid (scaled by stage), not the base number.
		parts.append("고철 +%d" % int(ceil(float(r["scrap"]) * Balance.scrap_per_kill(GameState.stage))))
	return " + ".join(parts)


func grant(r: Dictionary, mult := 1.0) -> String:
	var v := reward_values(r, mult)
	var parts: Array = []
	if v.has("gold"):
		GameState.add_rewards(v["xp"], v["gold"])
		# add_rewards adds the rebirth gold bonus: show what was paid.
		parts.append("골드 +" + Balance.format_num(float(v["gold"]) * (1.0 + GameState.rebirth_bonus("gold"))))
	if v.has("scrap"):
		GameState.scrap += int(v["scrap"])
		parts.append("고철 +%d" % int(v["scrap"]))
	if v.has("box"):
		var n := 2 if mult > 1.0 else 1
		for i in n:
			var it := GameState.random_drop(maxi(GameState.stage, 1), bool(v["box"]))
			GameState.add_item(it)
			parts.append("%s %s" % [Balance.GRADE_LETTERS[int(it["grade"])], GameState.item_name(it)])
	GameState.changed.emit()
	Sfx.play("reward")
	return ", ".join(parts)


# --- Save ------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"day": day, "base": base, "own": own, "claimed": claimed, "chests": chests,
		"att_count": att_count, "att_last": att_last}


func save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict()))


func _load() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary:
		return
	day = str(d.get("day", ""))
	base = d.get("base", {}) if d.get("base") is Dictionary else {}
	if d.get("own") is Dictionary:
		for k in own:
			own[k] = int(d["own"].get(k, 0))
	claimed = d.get("claimed", []) if d.get("claimed") is Array else []
	chests = []
	for c in d.get("chests", []):
		chests.append(int(c))
	att_count = maxi(0, int(d.get("att_count", 0)))
	att_last = str(d.get("att_last", ""))


## 게임 데이터 초기화: start the calendar and today's missions over.
func reset() -> void:
	day = ""
	att_count = 0
	att_last = ""
	_roll_day()

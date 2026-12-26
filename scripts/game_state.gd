extends Node
## Autoload "GameState": the player's progress, derived stats, saving and
## offline rewards. Battle and UI read from here and call its methods.

signal changed
signal leveled_up(new_level: int)
signal weapon_unlocked(key: String)
signal offline_reward_ready(seconds: int, xp_gain: float, gold_gain: float)
## A gun or armor piece dropped into the bag (or was scrapped: bag full).
signal item_dropped(item: Dictionary, kept: bool)
signal record_changed
## The final boss fell for the first time (1st ending).
signal ending_reached
## A rebirth just reset the run.
signal rebirthed
## Auto merge (자동 합성) just merged gear: [{item, from, refund, equipped}].
signal auto_merged(results: Array)

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 2
const AUTOSAVE_SEC := 10.0

var level := 1
var xp := 0.0
var gold := 0.0
var stat_points := 0
var stats := {"atk": 0, "hp": 0, "crit": 0}
var equip := {"weapon": 0, "gloves": 0, "ring": 0, "silencer": 0, "helmet": 0, "shoulder": 0, "armor": 0, "hands": 0, "knee": 0, "boots": 0}
## Defense levels. 0 means not built yet; the wall starts built.
var defenses := {"wall": 1, "turret": 0, "mine": 0, "wire": 0}
## 진지 진형: the picked formation (Balance.FORMATIONS key).
var formation := "front"
## Its cells, "i,j" -> defense kind.
var camp_layout: Dictionary:
	get:
		return Balance.formation_cells(formation)
## Equipped weapon (Balance.WEAPONS key). suit = the armor set type worn
## most (Balance.SETS key); it only picks the survivor's look now.
var weapon := "pistol"
var suit := "assault"
## Worn pieces per set type, refreshed by _sync_equip.
var set_pieces := {"assault": 0, "scout": 0, "heavy": 0}
## Survivor health share (0..1), kept up to date by the battle for the
## heavy set's last-stand bonus.
var hero_hp_frac := 1.0
## Gear items in the bag: {id, kind, type, grade, level, opts: [[stat, grade, value]]}.
## kind is "gun" (type = Balance.WEAPONS key) or an armor slot.
var items: Array = []
## Worn item id per slot ("gun" + Balance.ARMOR_PARTS); -1 = none.
var worn := _no_worn()
## Scrap (고철): zombies drop it; item and part levels cost it.
var scrap := 0
## 자동 합성: three identical items of a grade merge as soon as they meet.
var auto_merge := true
var _next_id := 1
var stage := 1
var max_stage := 1
var kills_in_stage := 0
var auto_boss := true
var last_save_unix := 0

## After a lost boss fight the boss is not retried automatically until the
## survivor has grown stronger than this (attack x health), so the run
## does not loop dying to the same boss.
var retry_power := 0.0
## Lifetime record, kept apart from the run so a future rebirth can keep
## it: kills per codex entry, best grade per gear entry, counters, and
## the achievement tiers already paid out.
var record := _new_record()
## Rebirth (환생): kept through every rebirth like the record. points =
## unspent points, shop = levels bought, count = rebirths done, best =
## best stage of any run, ending = the final boss has fallen once.
var rebirth := _new_rebirth()
## 회수 배낭: floor loot not yet secured (Balance.PACK_*). Gold is already
## multiplied by the rebirth bonus; items are full item dicts without a
## place in the bag yet.
var pack := _new_pack()

signal pack_secured(got: Dictionary)
signal pack_lost(lost: Dictionary)

var pending_offline := {}
var _autosave_timer := 0.0


func _init() -> void:
	_start_kit()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_game()


func _process(delta: float) -> void:
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_SEC:
		save_game()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED:
			save_game()
		NOTIFICATION_APPLICATION_RESUMED:
			check_offline()


# --- Derived stats ---------------------------------------------------------

func attack_power() -> float:
	return Balance.base_attack(level) \
		* (1.0 + Balance.STAT_BONUS_PER_POINT * int(stats["atk"])) \
		* Balance.barrel_mult(int(equip["weapon"])) \
		* gun_power(weapon) \
		* (1.0 + opt("dmg")) \
		* float(suit_info()["dmg"]) \
		* (1.0 + codex_atk_bonus()) \
		* (1.0 + rebirth_bonus("atk"))


## The worn gun's grade and level as a damage multiplier.
func gun_power(key: String) -> float:
	var it := _best_item_of(key)
	return 1.0 if it.is_empty() else Balance.gun_mult(int(it["grade"]), int(it["level"]))


## Grade of the worn gun of this type (else the best one owned).
func gun_grade(key: String) -> int:
	var it := _best_item_of(key)
	return 0 if it.is_empty() else int(it["grade"])


func gun_level(key: String) -> int:
	var it := _best_item_of(key)
	return 0 if it.is_empty() else int(it["level"])


## Strength of the equipped gun's own trait (grows with grade).
func trait_scale() -> float:
	return 1.0 + Balance.TRAIT_PER_GRADE * gun_grade(weapon)


## Damage per second this gun would give, for picking the best one.
func weapon_rating(key: String) -> float:
	return Balance.weapon_pick_mult(key) * gun_power(key)


func item_rating(it: Dictionary) -> float:
	return Balance.weapon_pick_mult(str(it["type"])) * Balance.gun_mult(int(it["grade"]), int(it["level"]))


## Relative firepower of a gun item with its own parts and damage
## option (grade, level, gun type, attack parts, 공격력 option).
func gun_item_power(it: Dictionary) -> float:
	var parts := gun_parts(it)
	var dmg := 0.0
	for o in it.get("opts", []):
		if o[0] == "dmg":
			dmg += float(o[2]) / 100.0
	var rate := 0.0
	var crit := 0.0
	for o in it.get("opts", []):
		if o[0] == "rate":
			rate += float(o[2]) / 100.0
		elif o[0] == "crit":
			crit += float(o[2]) / 100.0
	var reload := Balance.reload_time(str(it["type"]), int(parts["gloves"])) / Balance.reload_time(str(it["type"]))
	var mag := float(Balance.mag_size(str(it["type"]), int(parts["gloves"]))) / float(Balance.mag_size(str(it["type"]), 0))
	# Sustained fire: more rounds and a quicker reload cut the downtime.
	var fire := float(Balance.MAGAZINE[it["type"]][0]) * float(Balance.WEAPONS[it["type"]]["interval"])
	var sustain := (fire + Balance.reload_time(str(it["type"]))) / (fire + Balance.reload_time(str(it["type"])) * reload / mag)
	# 연사 속도 and 헤드샷 options count too (bug hunt 12-26: a +4.4% rate
	# gun lost to a weaker +3.9% damage one).
	return item_rating(it) * Balance.barrel_mult(int(parts["weapon"])) * sustain * (1.0 + dmg) * (1.0 + rate) * (1.0 + crit * (Balance.CRIT_MULT - 1.0))


## 강화 계승 (balance 2026-12-21): a gun taken in hand gets Balance.GUN_CARRY
## of the level and part levels of the gun it replaces, when that is more
## than its own (its own grade caps still hold).
func carried(it: Dictionary) -> Dictionary:
	var cur := worn_item("gun")
	if cur.is_empty() or it.is_empty() or int(cur["id"]) == int(it["id"]):
		return it
	var out := it.duplicate(true)
	out["level"] = clampi(int(floor(int(cur["level"]) * Balance.GUN_CARRY)), int(it["level"]), maxi(item_cap(it), int(it["level"])))
	var mine := gun_parts(it)
	var theirs := gun_parts(cur)
	var parts := {}
	for p in Balance.GUN_PARTS:
		parts[p] = clampi(int(floor(int(theirs[p]) * Balance.GUN_CARRY)), int(mine[p]), maxi(part_cap(it), int(mine[p])))
	out["parts"] = parts
	return out


## Carried levels and part levels are free, so they are recorded on the
## item ("free_lv", "free_scrap", "free_parts") and left out of every scrap
## payback (salvage, merge refund); else taking a gun in hand and breaking
## it down minted scrap (bug hunt 2026-12-22: 11 -> 104 scrap).
func _carry_into(it: Dictionary) -> void:
	var c := carried(it)
	var lv := int(it["level"])
	var to := int(c["level"])
	if to > lv:
		var fs := 0
		for l in range(lv, to):
			fs += Balance.item_scrap(l)
		it["free_lv"] = int(it.get("free_lv", 0)) + to - lv
		it["free_scrap"] = int(it.get("free_scrap", 0)) + fs
	var old := gun_parts(it)
	var gained := 0
	for p in Balance.GUN_PARTS:
		gained += maxi(int(c["parts"][p]) - int(old[p]), 0)
	if gained > 0:
		it["free_parts"] = int(it.get("free_parts", 0)) + gained
	it["level"] = to
	it["parts"] = c["parts"]


func _best_item_of(key: String) -> Dictionary:
	var w := worn_item("gun")
	if not w.is_empty() and str(w["type"]) == key:
		return w
	var best := {}
	for it in items:
		if it["kind"] == "gun" and str(it["type"]) == key and (best.is_empty() or item_rating(it) > item_rating(best)):
			best = it
	return best


# --- Gear items ------------------------------------------------------------

## A new game starts with an F pistol in hand.
func _start_kit() -> void:
	items = []
	worn = _no_worn()
	_next_id = 1
	var p := new_item("gun", "pistol", 0)
	items.append(p)
	worn["gun"] = int(p["id"])
	note_gear(p, false)
	_sync_equip()


static func _no_worn() -> Dictionary:
	var w := {"gun": -1}
	for s in Balance.ARMOR_PARTS:
		w[s] = -1
	return w


## Armor pieces need a set type; "" picks one at random among the open ones.
func new_item(kind: String, type: String, grade: int, lv := 1) -> Dictionary:
	if kind != "gun" and not Balance.SETS.has(type):
		type = random_set()
	var it := {"id": _next_id, "kind": kind, "type": type, "grade": grade, "level": clampi(lv, 1, Balance.item_level_cap(grade)), "opts": []}
	if kind == "gun":
		it["parts"] = _no_parts()
	_next_id += 1
	for n in Balance.OPT_LINES[grade]:
		_add_opt(it)
	return it


static func _no_parts() -> Dictionary:
	var d := {}
	for p in Balance.GUN_PARTS:
		d[p] = 0
	return d


## Part levels of a gun item (each gun has its own barrel, magazine,
## scope and silencer).
static func gun_parts(it: Dictionary) -> Dictionary:
	return it.get("parts", _no_parts()) if it.get("kind", "") == "gun" else _no_parts()


## A random option the item does not have yet, its grade near the item's.
func _add_opt(it: Dictionary) -> void:
	var have := []
	for o in it["opts"]:
		have.append(o[0])
	var pool := []
	for k in Balance.opts_for(it["kind"]):
		if not k in have:
			pool.append(k)
	if pool.is_empty():
		return
	var stat: String = pool[randi() % pool.size()]
	var r := randf()
	var d := -2 if r < 0.15 else -1 if r < 0.45 else 0 if r < 0.85 else 1 if r < 0.97 else 2
	var og := clampi(int(it["grade"]) + d, 0, Balance.GRADE_LETTERS.size() - 1)
	var v := Balance.opt_value(it["kind"], stat, og) * randf_range(0.8, 1.2)
	it["opts"].append([stat, og, snappedf(v, 0.01 if v < 1.0 else 0.1)])


func item_by_id(id: int) -> Dictionary:
	for it in items:
		if int(it["id"]) == id:
			return it
	return {}


func worn_item(slot: String) -> Dictionary:
	return item_by_id(int(worn.get(slot, -1)))


func is_worn(id: int) -> bool:
	return id in worn.values()


static func item_name(it: Dictionary) -> String:
	if it["kind"] == "gun":
		return str(Balance.WEAPONS[it["type"]]["name"])
	return "%s %s" % [armor_set_name(it), Balance.ITEM_NAMES[it["kind"]]]


## "돌격" / "정찰" / "중장갑" for an armor piece ("" for a gun).
static func armor_set_name(it: Dictionary) -> String:
	return str(Balance.SETS[it["type"]]["name"]) if Balance.SETS.has(str(it.get("type", ""))) else ""


## A set type open at the furthest stage reached.
func random_set() -> String:
	var open := []
	for k in Balance.SET_ORDER:
		if max_stage >= int(Balance.SETS[k]["unlock"]):
			open.append(k)
	return open[randi() % open.size()] if not open.is_empty() else "assault"


## Put an item in the bag; a full bag turns it into scrap instead.
func add_item(it: Dictionary) -> bool:
	if items.size() >= Balance.BAG_MAX:
		scrap += Balance.salvage_scrap(int(it["grade"]), int(it["level"]))
		item_dropped.emit(it, false)
		return false
	items.append(it)
	note_gear(it)
	item_dropped.emit(it, true)
	if auto_merge:
		var res := merge_all()
		if not res.is_empty():
			auto_merged.emit(res)
	changed.emit()
	return true


func equip_item(id: int) -> void:
	var it := item_by_id(id)
	if it.is_empty():
		return
	if it["kind"] == "gun":
		_carry_into(it)
		if int(worn.get("gun", -1)) != id:
			gun_hold = Balance.GUN_HOLD_FLOORS
	worn[str(it["kind"])] = id
	_sync_equip()
	_check_retry()
	changed.emit()


## Armor levels feed the old per-slot formulas through equip[]; the gun
## in hand sets the weapon and its own part levels.
func _sync_equip() -> void:
	for k in set_pieces:
		set_pieces[k] = 0
	for s in Balance.ARMOR_PARTS:
		var it := worn_item(s)
		equip[s] = 0 if it.is_empty() else int(it["level"])
		if not it.is_empty() and set_pieces.has(str(it["type"])):
			set_pieces[str(it["type"])] += 1
	# Look: the set worn most (ties keep the current one).
	var best := suit if set_pieces.has(suit) else "assault"
	for k in Balance.SET_ORDER:
		if int(set_pieces[k]) > int(set_pieces[best]):
			best = k
	suit = best
	_set_info = _build_set_info()
	var g := worn_item("gun")
	var parts := gun_parts(g)
	for p in Balance.GUN_PARTS:
		equip[p] = int(parts[p])
	if not g.is_empty():
		weapon = str(g["type"])


## Letter grade of the worn armor piece (-1 when none), for its look.
func armor_grade(slot: String) -> int:
	var it := worn_item(slot)
	return -1 if it.is_empty() else int(it["grade"])


func item_cap(it: Dictionary) -> int:
	return Balance.item_level_cap(int(it["grade"]))


func item_gold_cost(it: Dictionary) -> float:
	return Balance.item_gold(str(it["kind"]), int(it["level"]))


func item_scrap_cost(it: Dictionary) -> int:
	return Balance.item_scrap(int(it["level"]))


func level_item(id: int) -> bool:
	var it := item_by_id(id)
	if it.is_empty() or int(it["level"]) >= item_cap(it):
		return false
	var cost := item_gold_cost(it)
	var need := item_scrap_cost(it)
	if gold < cost or scrap < need:
		return false
	gold -= cost
	scrap -= need
	it["level"] = int(it["level"]) + 1
	bump("upgrades", false)
	_sound("upgrade")
	_sync_equip()
	_check_retry()
	changed.emit()
	return true


static func item_group(it: Dictionary) -> String:
	return "gun" if it["kind"] == "gun" else "armor"


## Can items of this grade still go up one (SSS opens after the ending)?
func grade_can_rise(g: int) -> bool:
	var top := Balance.GRADE_LETTERS.size() - 1
	if g >= top:
		return false
	return g + 1 < top or bool(rebirth["ending"])


## Base plus two materials: the same item (gun type or armor piece) of the
## same grade, below SSS, materials not worn.
func can_merge(base_id: int, mats: Array) -> bool:
	var base := item_by_id(base_id)
	if base.is_empty() or mats.size() != Balance.MERGE_COUNT - 1 or not grade_can_rise(int(base["grade"])):
		return false
	var seen := [base_id]
	for m in mats:
		var it := item_by_id(int(m))
		if it.is_empty() or int(m) in seen or is_worn(int(m)) or gear_entry(it) != gear_entry(base) or int(it["grade"]) != int(base["grade"]):
			return false
		seen.append(int(m))
	return true


## Scrap spent levelling an item past Lv 1, paid back when it is merged away.
static func level_refund(it: Dictionary) -> int:
	var t := 0
	for l in range(1, int(it["level"])):
		t += Balance.item_scrap(l)
	return maxi(t - int(it.get("free_scrap", 0)), 0)


## The base goes up a grade, keeping its options and level: a new option
## line where the grade has room, otherwise one line grows a grade. The
## materials' levels come back as scrap (result "refund").
func merge(base_id: int, mats: Array) -> Dictionary:
	if not can_merge(base_id, mats):
		return {}
	var base := item_by_id(base_id)
	var refund := 0
	for m in mats:
		var mi := item_by_id(int(m))
		if base["kind"] == "gun":
			# The merged gun keeps the best of each part among the three.
			var mp := gun_parts(mi)
			var got := 0
			for p in Balance.GUN_PARTS:
				got += maxi(int(mp[p]) - int(base["parts"][p]), 0)
				base["parts"][p] = maxi(int(base["parts"][p]), int(mp[p]))
			# Parts taken over in a merge were not paid on this gun.
			if got > 0:
				base["free_parts"] = int(base.get("free_parts", 0)) + got
		refund += level_refund(mi)
		items.erase(mi)
	scrap += refund
	base["grade"] = int(base["grade"]) + 1
	var g := int(base["grade"])
	note_gear(base)
	bump("merges")
	var new_line: bool = base["opts"].size() < Balance.OPT_LINES[g]
	if new_line:
		_add_opt(base)
	elif not base["opts"].is_empty():
		var o: Array = base["opts"][randi() % base["opts"].size()]
		var og := mini(int(o[1]) + 1, Balance.GRADE_LETTERS.size() - 1)
		var k := Balance.opt_value(base["kind"], o[0], og) / Balance.opt_value(base["kind"], o[0], int(o[1]))
		o[1] = og
		o[2] = snappedf(float(o[2]) * k, 0.01 if float(o[2]) * k < 1.0 else 0.1)
	_sync_equip()
	_check_retry()
	changed.emit()
	_sound("merge")
	return {"item": base, "from": g - 1, "refund": refund, "new_line": new_line}


## Item ids per (codex entry, grade): "gun:rifle|2" -> [ids].
func merge_counts() -> Dictionary:
	var out := {}
	for it in items:
		var k := gear_entry(it) + "|" + str(it["grade"])
		if not out.has(k):
			out[k] = []
		out[k].append(int(it["id"]))
	return out


## Sets of the same item and grade with enough copies to merge (묶음).
func merge_groups() -> Array:
	var out := []
	var counts := merge_counts()
	for k in counts:
		var ids: Array = counts[k]
		if ids.size() < Balance.MERGE_COUNT or not grade_can_rise(int(item_by_id(int(ids[0]))["grade"])):
			continue
		var worn_n := 0
		for id in ids:
			if is_worn(int(id)):
				worn_n += 1
		out.append({"key": k, "ids": ids, "sets": (ids.size() - worn_n + mini(worn_n, 1)) / Balance.MERGE_COUNT})
	return out


func merge_sets() -> int:
	var n := 0
	for g in merge_groups():
		n += int(g["sets"])
	return n


## The base of a set: the worn one, else the highest level (then most
## options); materials: the two lowest levels.
func _merge_pick(ids: Array) -> Array:
	var list := []
	for id in ids:
		list.append(item_by_id(int(id)))
	list.sort_custom(func(a, b):
		if is_worn(int(a["id"])) != is_worn(int(b["id"])):
			return is_worn(int(a["id"]))
		if int(a["level"]) != int(b["level"]):
			return int(a["level"]) > int(b["level"])
		return a["opts"].size() > b["opts"].size())
	var base := int(list[0]["id"])
	var mats := []
	for i in range(list.size() - 1, 0, -1):
		if mats.size() < Balance.MERGE_COUNT - 1 and not is_worn(int(list[i]["id"])):
			mats.append(int(list[i]["id"]))
	return [base, mats]


## 한 번에 합성: merge every set (and the chains they make), best kept.
## A result better than what is worn in its slot gets put on.
func merge_all() -> Array:
	var out := []
	for _guard in 200:
		var groups := merge_groups()
		var done := false
		for grp in groups:
			if int(grp["sets"]) < 1:
				continue
			var pick := _merge_pick(grp["ids"])
			var r := merge(int(pick[0]), pick[1])
			if r.is_empty():
				continue
			# A chain (C+C+C -> B) folds the earlier lines it used into this one.
			for o in out.duplicate():
				if int(o["item"]["id"]) == int(r["item"]["id"]) or item_by_id(int(o["item"]["id"])).is_empty():
					r["from"] = mini(int(r["from"]), int(o["from"]))
					r["refund"] += int(o["refund"])
					r["new_line"] = bool(r["new_line"]) or bool(o["new_line"])
					out.erase(o)
			out.append(r)
			done = true
			break
		if not done:
			break
	for r in out:
		r["equipped"] = not is_worn(int(r["item"]["id"])) and _wear_if_better(r["item"])
	return out


func _wear_if_better(it: Dictionary) -> bool:
	var id := int(it["id"])
	if is_worn(id):
		return true
	var cur := worn_item(str(it["kind"]))
	var better := cur.is_empty()
	if not better and it["kind"] == "gun":
		better = auto_gun_ok(it, cur) and gun_item_power(carried(it)) * floor_gun_mult(str(it["type"])) > gun_item_power(cur) * floor_gun_mult(str(cur["type"]))
	elif not better:
		better = int(it["grade"]) > int(cur["grade"]) or (int(it["grade"]) == int(cur["grade"]) and int(it["level"]) > int(cur["level"]))
	if better:
		equip_item(id)
	return better


## Scrap back for a gun's upgraded parts when it is broken down.
static func parts_salvage(it: Dictionary) -> int:
	var t := 0
	var parts := gun_parts(it)
	for p in Balance.GUN_PARTS:
		t += int(parts[p])
	return maxi(t - int(it.get("free_parts", 0)), 0) / 2


func salvage(id: int) -> bool:
	var it := item_by_id(id)
	if it.is_empty() or is_worn(id):
		return false
	items.erase(it)
	scrap += Balance.salvage_scrap(int(it["grade"]), maxi(int(it["level"]) - int(it.get("free_lv", 0)), 1)) + parts_salvage(it)
	changed.emit()
	return true


## Summed option of everything worn, as a fraction (12.5% -> 0.125).
func opt(stat: String) -> float:
	var t := 0.0
	for slot in worn:
		var it := worn_item(slot)
		if it.is_empty():
			continue
		for o in it["opts"]:
			if o[0] == stat:
				t += float(o[2]) / 100.0
	return minf(t, float(Balance.OPT_CAPS.get(stat, 99.0)))


func reload_mult() -> float:
	return 1.0 / (1.0 + opt("reload"))


func boss_damage_mult() -> float:
	return 1.0 + opt("boss")


func step_noise_mult() -> float:
	return 1.0 - opt("quiet")


func move_speed_mult() -> float:
	return 1.0 + opt("speed")


## A zombie fell: maybe scrap (items come from bosses and floor loot).
## Returns the scrap gained.
func zombie_drop(at_stage: int, mult := 1.0) -> int:
	var got := 0
	if randf() < Balance.SCRAP_DROP_CHANCE:
		got = roundi(Balance.scrap_per_kill(at_stage) * mult)
		# Scrap is paid at once (balance 2026-12-21): a stuck player must
		# still be able to upgrade; only floor gear rides in the backpack.
		scrap += got
	return got


# --- 회수 배낭 ---------------------------------------------------------------

static func _new_pack() -> Dictionary:
	return {"gold": 0.0, "scrap": 0, "items": []}


func pack_on() -> bool:
	return Balance.pack_active(max_stage)


func pack_empty() -> bool:
	return float(pack["gold"]) <= 0.0 and int(pack["scrap"]) <= 0 and (pack["items"] as Array).is_empty()


## Floor gear: into the backpack once it is on, else straight into the bag.
func loot_item(it: Dictionary) -> void:
	if pack_on():
		(pack["items"] as Array).append(it)
		changed.emit()
	else:
		add_item(it)


## Safe house reached: everything in the backpack becomes the player's.
func secure_pack() -> Dictionary:
	var got := pack.duplicate(true)
	pack = _new_pack()
	gold += float(got["gold"])
	scrap += int(got["scrap"])
	for it in got["items"]:
		add_item(it)
	changed.emit()
	if float(got["gold"]) > 0.0 or int(got["scrap"]) > 0 or not (got["items"] as Array).is_empty():
		pack_secured.emit(got)
	return got


## Down: Balance.PACK_LOSS of the backpack is gone (random items).
func lose_pack() -> Dictionary:
	var lost := {"gold": float(pack["gold"]) * Balance.PACK_LOSS, "scrap": int(floor(int(pack["scrap"]) * Balance.PACK_LOSS)), "items": []}
	pack["gold"] = float(pack["gold"]) - float(lost["gold"])
	pack["scrap"] = int(pack["scrap"]) - int(lost["scrap"])
	var its: Array = pack["items"]
	its.shuffle()
	var n := int(floor(its.size() * Balance.PACK_LOSS))
	for i in n:
		(lost["items"] as Array).append(its.pop_back())
	changed.emit()
	pack_lost.emit(lost)
	return lost


## 층 상성: this floor's main special kind and the gun that counters it
## ("" when the floor is all walkers or no counter gun is owned).
var floor_kind := ""
var floor_counter := ""
## Floors left on which the 상성 swap leaves the gun in hand alone: set when
## a gun is taken in hand by the player or a new gun type comes (bug hunt
## 12-26: the new smg was gone a floor later, no reason shown).
var gun_hold := 0


## Called once a floor's zombies are out: picks the floor's standout kind and
## its counter gun; in idle mode (with the setting on) the hardest-hitting
## gun for this floor is taken in hand.
func set_floor_zombies(zombies: Array, idle: bool) -> void:
	var counts := {}
	for z in zombies:
		if z.is_boss or not Balance.COUNTER.has(str(z.kind)):
			continue
		counts[z.kind] = int(counts.get(z.kind, 0)) + 1
	floor_kind = ""
	floor_counter = ""
	# Weighed by how rare the kind is, so the floor names what stands out
	# (two brutes beat three runners) and the counter guns take turns.
	var best_n := 0.0
	for k in counts:
		var share := maxf(float(Balance.ZOMBIE_KINDS[k]["share"]), 0.1)
		var score := float(counts[k]) / share
		if score > best_n:
			best_n = score
			floor_kind = str(k)
	if floor_kind != "":
		for g in Balance.COUNTER[floor_kind]:
			if weapon_owned(str(g)):
				floor_counter = str(g)
				break
	if gun_hold > 0:
		gun_hold -= 1
	elif idle and Settings.counter_swap:
		_take_floor_gun()


## The gun in the bag that does most on this floor (counter bonus counted,
## levels carried over); kept as is when nothing beats the gun in hand.
func _take_floor_gun() -> void:
	var cur := worn_item("gun")
	if cur.is_empty():
		return
	var best := cur
	var best_p := gun_item_power(cur) * floor_gun_mult(str(cur["type"]))
	for it in items:
		if it["kind"] != "gun" or int(it["id"]) == int(cur["id"]) or not auto_gun_ok(it, cur):
			continue
		var p := gun_item_power(carried(it)) * floor_gun_mult(str(it["type"]))
		# A gun that is not this floor's counter has to be clearly better,
		# so guns of about the same power don't swap back and forth.
		var margin := 1.0001 if str(it["type"]) == floor_counter else Balance.GUN_SWAP_MARGIN
		if p > best_p * margin:
			best = it
			best_p = p
	if best != cur:
		equip_item(int(best["id"]))
		gun_hold = 0


## A gun the game takes in hand by itself (pickup, 상성 swap, new gun type)
## is never of a lower grade than the one in hand (이드 2026-12-26: the
## bag "switched to a lower grade gun"). The player can still pick any.
static func auto_gun_ok(it: Dictionary, cur: Dictionary) -> bool:
	return cur.is_empty() or int(it["grade"]) >= int(cur["grade"])


func floor_gun_mult(gun: String) -> float:
	return Balance.COUNTER_MULT if floor_counter != "" and gun == floor_counter else 1.0


## Extra damage of the gun in hand against a floor zombie (not the boss).
func counter_mult(boss: bool) -> float:
	return 1.0 if boss else floor_gun_mult(weapon)


## Grade of the gun in hand (0 when none).
func gun_grade_worn() -> int:
	var g := worn_item("gun")
	return 0 if g.is_empty() else int(g["grade"])


func random_drop(at_stage: int, boss: bool) -> Dictionary:
	var g := Balance.drop_grade(at_stage, boss, randf())
	if randf() < Balance.GUN_DROP_SHARE:
		var owned := []
		for k in Balance.WEAPON_ORDER:
			if max_stage >= int(Balance.WEAPONS[k]["unlock"]):
				owned.append(k)
		# Half the guns are the type in hand, so merging it stays in reach
		# even with eight types out.
		var held := worn_item("gun")
		var r := randf()
		if not held.is_empty() and r < Balance.GUN_DROP_HELD_SHARE:
			return new_item("gun", str(held["type"]), g)
		# 층 상성: the floor's counter gun also drops more, so the guns
		# that take turns all grow (not only the one in hand).
		if floor_counter != "" and r < Balance.GUN_DROP_HELD_SHARE + Balance.GUN_DROP_COUNTER_SHARE:
			return new_item("gun", floor_counter, g)
		return new_item("gun", owned[randi() % owned.size()], g)
	return new_item(Balance.ARMOR_PARTS[randi() % Balance.ARMOR_PARTS.size()], "", g)


## Damage taken is cut by the vest, ambush hits also by the helmet.
func damage_taken_mult(ambush: bool) -> float:
	var m := 1.0 - Balance.vest_reduction(int(equip["armor"]))
	m *= 1.0 - float(suit_info()["guard"])
	if set_step("heavy") >= 3 and hero_hp_frac <= 0.5:
		m *= 1.0 - Balance.SET_HEAVY_LAST_GUARD
	m *= 1.0 - opt("guard")
	if ambush:
		m *= 1.0 - Balance.helmet_ambush(int(equip["helmet"]))
		m *= 1.0 - opt("ambush")
	return m


## All three armor pieces past the same 10-level step.
func armor_set_tier() -> int:
	var t := 99
	for s in Balance.ARMOR_PARTS:
		t = mini(t, int(equip[s]) / 10)
	return t


func max_hp() -> float:
	var equip_levels := 0
	for s in Balance.DEFENSE_SLOTS:
		equip_levels += int(equip[s])
	return Balance.base_hp(level) \
		* (1.0 + Balance.STAT_BONUS_PER_POINT * int(stats["hp"])) \
		* (1.0 + Balance.EQUIP_BONUS_PER_LEVEL * Balance.ARMOR_LEVEL_SHARE * equip_levels) \
		* (1.0 + Balance.ARMOR_SET_HP_PER_TIER * armor_set_tier()) \
		* float(suit_info()["hp"]) \
		* (1.0 + opt("hp")) \
		* (1.0 + codex_hp_bonus()) \
		* (1.0 + rebirth_bonus("hp"))


func crit_chance() -> float:
	var c := Balance.CRIT_BASE + Balance.CRIT_PER_POINT * int(stats["crit"]) + Balance.SCOPE_CRIT_PER_LEVEL * _part_lv("ring", "ring")
	if weapon == "pistol":
		c += 0.1 * trait_scale()
	c += float(suit_info()["crit"]) + opt("crit")
	return minf(c, Balance.CRIT_CAP)


## Headshot damage multiplier (the pistol's trait raises it).
func crit_mult() -> float:
	if weapon == "pistol":
		return Balance.CRIT_MULT + 0.5 * trait_scale()
	return Balance.CRIT_MULT


## Seconds between shots with the extended magazine.
func fire_interval() -> float:
	return float(weapon_info()["interval"]) / Balance.BASE_RATE_MULT / float(suit_info()["rate"]) / (1.0 + opt("rate"))


## How fast the gun swings onto a target (조준경 part x suit).
func aim_mult() -> float:
	return Balance.scope_aim_mult(_part_lv("ring", "ring")) * float(suit_info()["aim"])


## The worn gun's part level in a slot when the slot does `role` on this
## gun (0 when the slot does something else on it).
func _part_lv(slot: String, role: String) -> int:
	return int(equip[slot]) if Balance.part_role(weapon, slot) == role else 0


## Grenade pistol 신관: blast radius multiplier.
func blast_mult() -> float:
	return 1.0 + minf(Balance.BLAST_PER_LEVEL * _part_lv("ring", "blast"), Balance.BLAST_CAP)


## Highest level a part of this gun can reach: the gun's level cap.
func part_cap(it: Dictionary) -> int:
	return mini(item_cap(it), Balance.EQUIP_MAX_LEVEL) if not it.is_empty() else 0


## Gunshots carry this share of their normal distance.
func shot_noise_mult() -> float:
	return (1.0 - minf(Balance.SILENCER_PER_LEVEL * _part_lv("silencer", "silencer"), Balance.SILENCER_CAP)) * (1.0 - opt("quiet_shot"))


## Bonus steps reached by a set type (0 none, 1 = 2 pieces, 2 = 4, 3 = 6).
func set_step(key: String) -> int:
	return Balance.set_step(int(set_pieces.get(key, 0)))


## The worn sets' always-on bonuses, in the shape the old suits had
## (cached; rebuilt whenever the worn armor changes).
func suit_info() -> Dictionary:
	if _set_info.is_empty():
		_set_info = _build_set_info()
	return _set_info


var _set_info := {}


func _build_set_info() -> Dictionary:
	var a := set_step("assault")
	var sc := set_step("scout")
	var h := set_step("heavy")
	return {
		"rate": 1.0 + (Balance.SET_ASSAULT_RATE if a >= 1 else 0.0),
		"dmg": 1.0 + (Balance.SET_ASSAULT_DMG if a >= 2 else 0.0),
		"noise": (1.0 - (Balance.SET_SCOUT_QUIET if sc >= 1 else 0.0)) * (1.0 + Balance.SET_HEAVY_NOISE_PER_PIECE * int(set_pieces["heavy"])),
		"aim": 1.0 + (Balance.SET_SCOUT_AIM if sc >= 2 else 0.0),
		"crit": Balance.SET_SCOUT_CRIT if sc >= 2 else 0.0,
		"speed": 1.0 + (Balance.SET_SCOUT_SPEED if sc >= 3 else 0.0),
		"guard": Balance.SET_HEAVY_GUARD if h >= 1 else 0.0,
		"hp": 1.0 + (Balance.SET_HEAVY_HP if h >= 2 else 0.0),
	}


## 정찰 6: damage multiplier on a zombie that has not noticed the survivor.
func set_ambush_mult() -> float:
	return Balance.SET_SCOUT_AMBUSH if set_step("scout") >= 3 else 1.0


## 돌격 6: kills set off a short burst of faster fire.
func set_rush() -> bool:
	return set_step("assault") >= 3


func average_hit() -> float:
	return attack_power() * (1.0 + crit_chance() * (crit_mult() - 1.0))


## How far the equipped gun reaches (px on the floor).
func weapon_range() -> float:
	return float(weapon_info()["range"]) * (1.0 + minf(Balance.REACH_PER_LEVEL * _part_lv("ring", "reach"), Balance.REACH_CAP))


func weapon_info() -> Dictionary:
	return Balance.WEAPONS[weapon]


func weapon_owned(key: String) -> bool:
	for it in items:
		if it["kind"] == "gun" and it["type"] == key:
			return true
	return false


## Hold the best gun of this type from the bag.
func equip_weapon(key: String) -> void:
	if not weapon_owned(key) or key == weapon:
		return
	var best := {}
	for it in items:
		if it["kind"] == "gun" and it["type"] == key and (best.is_empty() or item_rating(it) > item_rating(best)):
			best = it
	equip_item(int(best["id"]))


## Survivor damage per second (the turret and wire scale with it).
func hero_dps() -> float:
	return average_hit() / Balance.ATTACK_INTERVAL * Balance.weapon_dps_mult(weapon) * float(weapon_info()["interval"]) / fire_interval()


func kills_per_minute() -> float:
	var w := weapon_info()
	var per_shot := average_hit() * Balance.shot_mult(weapon) * int(w["pellets"])
	var hits := ceilf(Balance.monster_hp(stage) / per_shot)
	var seconds := hits * fire_interval() + Balance.WALK_TIME_EST
	return 60.0 / seconds


func boss_ready() -> bool:
	return kills_in_stage >= Balance.KILLS_PER_STAGE


# --- Progress --------------------------------------------------------------

## 전투력: damage per shot with headshots, scaled by the gun type and fire
## rate in hand (bug hunt 12-26: pistol and smg showed the same number and a
## rate option counted for nothing), times health.
func power() -> float:
	var shots := float(weapon_info()["interval"]) / fire_interval() / Balance.BASE_RATE_MULT
	return average_hit() * Balance.weapon_pick_mult(weapon) * shots * max_hp()


func _check_retry() -> void:
	if not auto_boss and retry_power > 0.0 and power() > retry_power * 1.0001:
		auto_boss = true
		retry_power = 0.0


func add_rewards(xp_gain: float, gold_gain: float, _to_pack := false) -> void:
	xp += xp_gain * (1.0 + rebirth_bonus("exp"))
	# Gold is paid at once even on backpack floors (balance 2026-12-21):
	# holding it until a safe house froze all upgrades while stuck.
	gold += gold_gain * (1.0 + rebirth_bonus("gold"))
	while xp >= Balance.exp_to_next(level):
		xp -= Balance.exp_to_next(level)
		level += 1
		stat_points += Balance.STAT_POINTS_PER_LEVEL
		leveled_up.emit(level)
	_check_retry()
	changed.emit()


func register_kill() -> void:
	kills_in_stage = mini(kills_in_stage + 1, Balance.KILLS_PER_STAGE)
	changed.emit()


func boss_cleared() -> void:
	loot_item(random_drop(stage, true))
	var secure := Balance.is_safe_house(stage)
	var first_ending: bool = stage == Balance.FINAL_STAGE and not bool(rebirth["ending"])
	if first_ending:
		rebirth["ending"] = true
	stage += 1
	if stage > max_stage:
		max_stage = stage
		# A new gun type is the chapter boss's drop, a grade below the gun
		# in hand (an F one at first) so it can catch up; hold it when it
		# is already stronger than the gun in hand.
		for key in Balance.WEAPON_ORDER:
			if int(Balance.WEAPONS[key]["unlock"]) == max_stage and not weapon_owned(key):
				var it := new_item("gun", key, maxi(0, gun_grade_worn() - Balance.NEW_GUN_GRADE_BEHIND))
				items.append(it)
				note_gear(it)
				if auto_gun_ok(it, worn_item("gun")) and gun_item_power(carried(it)) >= gun_item_power(worn_item("gun")):
					equip_item(int(it["id"]))
				weapon_unlocked.emit(key)
	kills_in_stage = 0
	auto_boss = true
	rebirth["best"] = maxi(int(rebirth["best"]), max_stage)
	if secure or not pack_on():
		secure_pack()
	changed.emit()
	save_game()
	if first_ending:
		ending_reached.emit()


func boss_failed() -> void:
	auto_boss = false
	retry_power = power()
	changed.emit()


## The survivor died: fall back one stage and start its kill count over.
func retreat_stage() -> void:
	bump("deaths")
	stage = maxi(1, stage - 1)
	kills_in_stage = 0
	auto_boss = false
	retry_power = power()
	changed.emit()
	save_game()


func defense_unlocked(key: String) -> bool:
	return max_stage >= int(Balance.DEFENSE_UNLOCK[key])


func defense_cost(key: String) -> float:
	return Balance.defense_cost(key, int(defenses[key]))


func formation_unlocked(key: String) -> bool:
	return max_stage >= int(Balance.FORMATIONS[key]["from"])


func set_formation(key: String) -> bool:
	if not Balance.FORMATIONS.has(key) or not formation_unlocked(key):
		return false
	if formation != key:
		formation = key
		changed.emit()
	return true


func upgrade_defense(key: String) -> bool:
	if not defenses.has(key) or not defense_unlocked(key):
		return false
	var cost := defense_cost(key)
	if gold < cost:
		return false
	gold -= cost
	defenses[key] = int(defenses[key]) + 1
	_sound("upgrade")
	if retry_power > 0.0:
		auto_boss = true
		retry_power = 0.0
	changed.emit()
	return true


func request_boss() -> void:
	auto_boss = true
	retry_power = 0.0
	changed.emit()


func spend_stat(key: String) -> bool:
	if stat_points <= 0 or not stats.has(key):
		return false
	stats[key] = int(stats[key]) + 1
	stat_points -= 1
	_check_retry()
	changed.emit()
	return true


## Gold for the next level of a part (on the gun in hand, or gun item id).
func upgrade_cost(slot: String, id := -1) -> float:
	return Balance.equip_cost(_part_level(slot, id))


## Scrap the next level of a gun part needs.
func upgrade_scrap_cost(slot: String, id := -1) -> int:
	return Balance.part_scrap(_part_level(slot, id))


func _part_level(slot: String, id: int) -> int:
	if slot in Balance.GUN_PARTS:
		return int(gun_parts(item_by_id(id) if id >= 0 else worn_item("gun"))[slot])
	return int(equip.get(slot, 0))


## Gun parts level with gold and scrap, on the gun in hand; an armor slot
## levels its worn item.
func upgrade_equip(slot: String) -> bool:
	if slot in Balance.ARMOR_PARTS:
		return level_item(int(worn[slot]))
	return upgrade_part(int(worn["gun"]), slot)


## One level of a part on this gun item (worn or in the bag).
func upgrade_part(id: int, slot: String) -> bool:
	var it := item_by_id(id)
	if it.is_empty() or it["kind"] != "gun" or not slot in Balance.GUN_PARTS:
		return false
	var lv := int(gun_parts(it)[slot])
	if lv >= part_cap(it):
		return false
	var cost := upgrade_cost(slot, id)
	var need := upgrade_scrap_cost(slot, id)
	if gold < cost or scrap < need:
		return false
	gold -= cost
	scrap -= need
	if not it.has("parts"):
		it["parts"] = _no_parts()
	it["parts"][slot] = lv + 1
	bump("upgrades", false)
	_sound("upgrade")
	_sync_equip()
	_check_retry()
	changed.emit()
	return true


# --- Record: codex and achievements -----------------------------------------

static func _new_record() -> Dictionary:
	return {"kills": {}, "gear": {}, "count": {}, "claimed": {}}


func _load_record(raw: Variant) -> void:
	record = _new_record()
	if raw is Dictionary:
		for sec in ["kills", "count", "claimed"]:
			var src: Variant = raw.get(sec, {})
			if src is Dictionary:
				for k in src:
					record[sec][str(k)] = maxi(0, int(src[k]))
		var gsrc: Variant = raw.get("gear", {})
		if gsrc is Dictionary:
			for k in gsrc:
				if str(k) in Balance.CODEX_GEAR:
					record["gear"][str(k)] = clampi(int(gsrc[k]), 0, Balance.GRADE_LETTERS.size() - 1)
	# Gear already in the bag counts as found (saves from before the codex).
	for it in items:
		note_gear(it, false)


## A kill for the codex: a floor zombie kind, or a boss.
func record_kill(entry: String) -> void:
	var before := found_zombies()
	record["kills"][entry] = int(record["kills"].get(entry, 0)) + 1
	if entry.begins_with("boss_"):
		bump("bosses", false)
	else:
		bump("kills", false)
	if found_zombies() != before:
		changed.emit()
	record_changed.emit()


func bump(counter: String, notify := true) -> void:
	record["count"][counter] = int(record["count"].get(counter, 0)) + 1
	if notify:
		record_changed.emit()


func count(counter: String) -> int:
	return int(record["count"].get(counter, 0))


static func gear_entry(it: Dictionary) -> String:
	return "gun:" + str(it["type"]) if it.get("kind", "") == "gun" else str(it.get("kind", ""))


## Remember the best grade seen for this item's codex entry.
func note_gear(it: Dictionary, notify := true) -> void:
	var e := gear_entry(it)
	if not e in Balance.CODEX_GEAR:
		return
	var g := int(it["grade"])
	if not record["gear"].has(e) or int(record["gear"][e]) < g:
		record["gear"][e] = g
		if notify:
			record_changed.emit()


func codex_kills(entry: String) -> int:
	return int(record["kills"].get(entry, 0))


func found_zombies() -> int:
	var n := 0
	for e in Balance.CODEX_ZOMBIES:
		if codex_kills(e) > 0:
			n += 1
	return n


func codex_stars_total() -> int:
	var n := 0
	for e in Balance.CODEX_ZOMBIES:
		n += Balance.codex_stars(e, codex_kills(e))
	return n


func codex_grade_steps() -> int:
	var n := 0
	for e in record["gear"]:
		n += int(record["gear"][e]) + 1
	return n


func codex_atk_bonus() -> float:
	return Balance.CODEX_ATK_PER_STAR * codex_stars_total()


func codex_hp_bonus() -> float:
	return Balance.CODEX_HP_PER_GRADE * codex_grade_steps()


func best_grade_found() -> int:
	var g := -1
	for e in record["gear"]:
		g = maxi(g, int(record["gear"][e]))
	return g


## Where an achievement's stat stands now.
func achievement_value(a: Dictionary) -> int:
	match str(a["stat"]):
		"stage":
			return max_stage
		"level":
			return level
		"grade":
			return best_grade_found()
		"found":
			return found_zombies()
		_:
			return count(str(a["stat"]))


func achievement_claimed(a: Dictionary) -> int:
	return int(record["claimed"].get(str(a["id"]), 0))


## Tiers reached but not paid out yet.
func achievement_ready(a: Dictionary) -> int:
	var v := achievement_value(a)
	var n := 0
	for t in a["tiers"]:
		if v >= int(t):
			n += 1
	return maxi(0, n - achievement_claimed(a))


func achievements_ready() -> int:
	var n := 0
	for a in Balance.ACHIEVEMENTS:
		n += achievement_ready(a)
	return n


## Pay out every reached tier of one achievement; returns the scrap paid.
func claim_achievement(id: String) -> int:
	var paid := 0
	for a in Balance.ACHIEVEMENTS:
		if a["id"] != id:
			continue
		while achievement_ready(a) > 0:
			var t := achievement_claimed(a)
			paid += int(a["scrap"][t])
			record["claimed"][id] = t + 1
	if paid > 0:
		scrap += paid
		changed.emit()
		save_game()
	return paid


func claim_all_achievements() -> int:
	var paid := 0
	for a in Balance.ACHIEVEMENTS:
		paid += claim_achievement(str(a["id"]))
	return paid


# --- Offline rewards -------------------------------------------------------

func offline_reward(seconds: int) -> Dictionary:
	var secs := clampi(seconds, 0, Balance.OFFLINE_MAX_SEC)
	var kills := kills_per_minute() * secs / 60.0 * Balance.OFFLINE_EFFICIENCY
	return {
		"seconds": secs,
		"xp": kills * Balance.kill_exp(stage),
		"gold": kills * Balance.kill_gold(stage),
		"scrap": int(kills * Balance.SCRAP_DROP_CHANCE * Balance.scrap_per_kill(stage)),
	}


## Called by the UI once it is listening, and again when the app resumes.
func check_offline() -> void:
	if last_save_unix <= 0:
		return
	# Game clock, not the phone's: moving the clock forward and back only
	# borrows time (see GameClock).
	var now := GameClock.now()
	var elapsed := maxi(0, now - last_save_unix)
	if elapsed < Balance.OFFLINE_MIN_SEC and pending_offline.is_empty():
		return
	# An unclaimed reward is kept and grows; it is never replaced by a
	# shorter one, and it is saved so quitting with the popup open keeps it.
	var total := elapsed + int(pending_offline.get("seconds", 0))
	pending_offline = offline_reward(total)
	last_save_unix = now
	save_game()
	offline_reward_ready.emit(int(pending_offline["seconds"]), pending_offline["xp"], pending_offline["gold"])


func claim_offline(multiplier: float) -> void:
	if pending_offline.is_empty():
		return
	var reward := pending_offline
	pending_offline = {}
	scrap += int(float(reward.get("scrap", 0)) * multiplier)
	add_rewards(reward["xp"] * multiplier, reward["gold"] * multiplier)
	save_game()


# --- Save / load -----------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"level": level,
		"xp": xp,
		"gold": gold,
		"stat_points": stat_points,
		"stats": stats,
		"equip": equip,
		"defenses": defenses,
		"formation": formation,
		"items": items,
		"worn": worn,
		"scrap": scrap,
		"auto_merge": auto_merge,
		"next_id": _next_id,
		"weapon": weapon,
		"stage": stage,
		"max_stage": max_stage,
		"kills_in_stage": kills_in_stage,
		"auto_boss": auto_boss,
		"retry_power": retry_power,
		"last_save_unix": last_save_unix,
		"pending_offline": pending_offline,
		"record": record,
		"rebirth": rebirth,
		"pack": pack,
	}


func from_dict(d: Dictionary) -> void:
	level = maxi(1, int(d.get("level", 1)))
	xp = float(d.get("xp", 0.0))
	gold = float(d.get("gold", 0.0))
	stat_points = int(d.get("stat_points", 0))
	var saved_stats: Dictionary = d.get("stats", {})
	for k in stats.keys():
		stats[k] = int(saved_stats.get(k, 0))
	var saved_equip: Dictionary = d.get("equip", {})
	for k in equip.keys():
		equip[k] = int(saved_equip.get(k, 0))
	var saved_def: Dictionary = d.get("defenses", {})
	for k in defenses.keys():
		defenses[k] = int(saved_def.get(k, defenses[k]))
	defenses["wall"] = maxi(1, int(defenses["wall"]))
	formation = str(d.get("formation", "front"))
	if not Balance.FORMATIONS.has(formation):
		formation = "front"
	stage = maxi(1, int(d.get("stage", 1)))
	max_stage = maxi(stage, int(d.get("max_stage", stage)))
	scrap = maxi(0, int(d.get("scrap", int(d.get("cores", 0)) * 10)))
	# Old saves picked a suit; their armor pieces become that set.
	var old_suit := str(d.get("suit", "assault"))
	_load_items(d, old_suit if Balance.SETS.has(old_suit) else "assault")
	kills_in_stage = clampi(int(d.get("kills_in_stage", 0)), 0, Balance.KILLS_PER_STAGE)
	auto_boss = bool(d.get("auto_boss", true))
	auto_merge = bool(d.get("auto_merge", true))
	retry_power = float(d.get("retry_power", 0.0))
	last_save_unix = int(d.get("last_save_unix", 0))
	var po: Variant = d.get("pending_offline", {})
	pending_offline = po if po is Dictionary and (po as Dictionary).has("seconds") else {}
	_load_record(d.get("record", {}))
	_load_rebirth(d.get("rebirth", {}))
	pack = _new_pack()
	var sp: Variant = d.get("pack", {})
	if sp is Dictionary:
		pack["gold"] = maxf(0.0, float(sp.get("gold", 0.0)))
		pack["scrap"] = maxi(0, int(sp.get("scrap", 0)))
		for it in sp.get("items", []):
			if it is Dictionary and it.has("kind") and it.has("grade"):
				it["id"] = _next_id
				_next_id += 1
				(pack["items"] as Array).append(it)


## Items from the save; an older save's guns and armor levels become items.
func _load_items(d: Dictionary, old_set := "assault") -> void:
	items = []
	worn = _no_worn()
	_next_id = maxi(1, int(d.get("next_id", 1)))
	var top := Balance.GRADE_LETTERS.size() - 1
	# Saves from before per-gun parts kept one shared set: every gun keeps it.
	var shared := {}
	for p in Balance.GUN_PARTS:
		shared[p] = clampi(int(equip.get(p, 0)), 0, Balance.EQUIP_MAX_LEVEL)
	var saved: Variant = d.get("items", null)
	if saved is Array:
		for raw in saved:
			if not raw is Dictionary or not raw.get("kind", "") in Balance.ITEM_KINDS:
				continue
			var kind := str(raw["kind"])
			if kind == "gun" and not Balance.WEAPONS.has(str(raw.get("type", ""))):
				continue
			var g := clampi(int(raw.get("grade", 0)), 0, top)
			var typ := str(raw.get("type", ""))
			if kind != "gun" and not Balance.SETS.has(typ):
				typ = old_set
			var it := {"id": int(raw.get("id", 0)), "kind": kind, "type": typ, "grade": g,
				"level": clampi(int(raw.get("level", 1)), 1, Balance.item_level_cap(g)), "opts": []}
			for o in raw.get("opts", []):
				if o is Array and o.size() == 3 and Balance.opts_for(kind).has(str(o[0])):
					it["opts"].append([str(o[0]), clampi(int(o[1]), 0, top), float(o[2])])
			if kind == "gun":
				var rp: Variant = raw.get("parts", null)
				it["parts"] = shared.duplicate()
				if rp is Dictionary:
					for p in Balance.GUN_PARTS:
						it["parts"][p] = clampi(int(rp.get(p, 0)), 0, Balance.EQUIP_MAX_LEVEL)
				for k in ["free_lv", "free_scrap", "free_parts"]:
					if raw.has(k):
						it[k] = maxi(int(raw[k]), 0)
			items.append(it)
			_next_id = maxi(_next_id, int(it["id"]) + 1)
		var w: Dictionary = d.get("worn", {})
		for slot in worn:
			var id := int(w.get(slot, -1))
			var it := item_by_id(id)
			if not it.is_empty() and str(it["kind"]) == slot:
				worn[slot] = id
	else:
		# Version 1: per-gun [grade, level] and armor slot levels.
		var old_guns: Dictionary = d.get("guns", {})
		for k in Balance.WEAPON_ORDER:
			if max_stage >= int(Balance.WEAPONS[k]["unlock"]):
				var g0: Variant = old_guns.get(k, [0, 0])
				var gg := clampi(int(g0[0]) if g0 is Array and g0.size() == 2 else 0, 0, top)
				var ll := int(g0[1]) if g0 is Array and g0.size() == 2 else 0
				var it := new_item("gun", k, gg, gg * 10 + maxi(ll, 1))
				it["parts"] = shared.duplicate()
				items.append(it)
				if k == str(d.get("weapon", "pistol")):
					worn["gun"] = int(it["id"])
		var old_equip: Dictionary = d.get("equip", {})
		for slot in Balance.ARMOR_PARTS:
			var lv := int(old_equip.get(slot, 0))
			if lv > 0:
				var it := new_item(slot, old_set, Balance.equip_grade(mini(lv, Balance.EQUIP_MAX_LEVEL)), lv)
				items.append(it)
				worn[slot] = int(it["id"])
	if worn_item("gun").is_empty():
		var any := {}
		for it in items:
			if it["kind"] == "gun":
				any = it
				break
		if any.is_empty():
			any = new_item("gun", "pistol", 0)
			any["parts"] = shared.duplicate()
			items.append(any)
		worn["gun"] = int(any["id"])
	_sync_equip()


func save_game() -> void:
	_autosave_timer = 0.0
	if pending_offline.is_empty():
		last_save_unix = GameClock.now()
	# Temp file + swap + one backup: a crash mid-save can't wipe progress.
	SafeFile.write_json(SAVE_PATH, to_dict())
	GameClock.flush()


func load_game() -> void:
	if not SafeFile.exists(SAVE_PATH):
		return
	# Main file, else a finished temp copy, else the backup.
	var parsed: Variant = SafeFile.read_json(SAVE_PATH)
	if parsed is Dictionary:
		from_dict(parsed)
		GameClock.note_seen(last_save_unix)
	else:
		push_warning("Save file unreadable, starting fresh")


# --- Rebirth (환생) --------------------------------------------------------------

static func _new_rebirth() -> Dictionary:
	var shop := {}
	for k in Balance.REBIRTH_ORDER:
		shop[k] = 0
	return {"points": 0, "count": 0, "best": 0, "ending": false, "shop": shop}


func _load_rebirth(raw: Variant) -> void:
	rebirth = _new_rebirth()
	if raw is Dictionary:
		rebirth["points"] = maxi(0, int(raw.get("points", 0)))
		rebirth["count"] = maxi(0, int(raw.get("count", 0)))
		rebirth["best"] = maxi(0, int(raw.get("best", 0)))
		rebirth["ending"] = bool(raw.get("ending", false))
		var sh: Variant = raw.get("shop", {})
		if sh is Dictionary:
			for k in Balance.REBIRTH_ORDER:
				rebirth["shop"][k] = clampi(int(sh.get(k, 0)), 0, maxi(rebirth_max(k), 0) if rebirth_max(k) > 0 else 1 << 20)
	rebirth["best"] = maxi(int(rebirth["best"]), max_stage)


func rebirth_level(key: String) -> int:
	return int(rebirth["shop"].get(key, 0))


## Effect of a shop entry at its bought level (0.3 = +30%, 10 = 10 stages).
func rebirth_bonus(key: String) -> float:
	return float(Balance.REBIRTH_SHOP[key]["per"]) * rebirth_level(key)


## Highest level a shop entry can reach now (0 = no cap).
func rebirth_max(key: String) -> int:
	if key == "start":
		var best := maxi(int(rebirth["best"]), max_stage)
		return maxi(0, (best / 2 - 1) / int(Balance.REBIRTH_SHOP["start"]["per"]))
	return int(Balance.REBIRTH_SHOP[key]["max"])


func rebirth_at_max(key: String) -> bool:
	var m := rebirth_max(key)
	return (m > 0 or key == "start") and rebirth_level(key) >= m


func can_buy_rebirth(key: String) -> bool:
	return not rebirth_at_max(key) and int(rebirth["points"]) >= Balance.rebirth_cost(key, rebirth_level(key))


func buy_rebirth(key: String) -> bool:
	if not Balance.REBIRTH_SHOP.has(key) or not can_buy_rebirth(key):
		return false
	rebirth["points"] = int(rebirth["points"]) - Balance.rebirth_cost(key, rebirth_level(key))
	rebirth["shop"][key] = rebirth_level(key) + 1
	_check_retry()
	changed.emit()
	save_game()
	return true


func can_rebirth() -> bool:
	return max_stage >= Balance.REBIRTH_FROM


func rebirth_gain() -> int:
	return Balance.rebirth_points(max_stage)


## Skill cooldowns are this share of their base length.
func skill_cd_mult() -> float:
	return 1.0 - rebirth_bonus("cd")


## The stage a new run starts on.
func start_stage() -> int:
	return 1 + int(rebirth_bonus("start"))


## Items the 보관함 carries into the next run: the worn gun first, then
## worn armor and the rest of the bag, best grade first.
func kept_items() -> Array:
	var n := rebirth_level("keep")
	if n <= 0:
		return []
	var order := []
	for it in items:
		var w := 1 if is_worn(int(it["id"])) else 0
		var g := 1 if it["kind"] == "gun" else 0
		order.append([-w, -g, -int(it["grade"]), -int(it["level"]), int(it["id"])])
	order.sort()
	var out := []
	for o in order.slice(0, n):
		out.append(item_by_id(int(o[4])))
	return out


## Start over with the points of this run: the record, rebirth shop and
## ending stay; stage, level, gold, scrap, gear and defenses reset. Kept
## items keep grade and options; their level and parts start over.
## Points the last rebirth gave (for the "환생 완료" card).
var last_rebirth_gain := 0


func do_rebirth() -> bool:
	if not can_rebirth():
		return false
	var keep := []
	for it in kept_items():
		var k: Dictionary = it.duplicate(true)
		k["level"] = 1
		# Levels and parts start over, so nothing on them is a free carry now.
		for f in ["free_lv", "free_scrap", "free_parts"]:
			k.erase(f)
		if k["kind"] == "gun":
			k["parts"] = _no_parts()
		keep.append(k)
	last_rebirth_gain = rebirth_gain()
	rebirth["points"] = int(rebirth["points"]) + last_rebirth_gain
	rebirth["count"] = int(rebirth["count"]) + 1
	rebirth["best"] = maxi(int(rebirth["best"]), max_stage)
	bump("rebirths")
	level = 1
	xp = 0.0
	gold = 0.0
	stat_points = 0
	for k in stats:
		stats[k] = 0
	for k in equip:
		equip[k] = 0
	var camp := rebirth_level("camp")
	defenses = {"wall": 1 + camp, "turret": camp, "mine": camp, "wire": camp}
	weapon = "pistol"
	suit = "assault"
	scrap = 0
	pack = _new_pack()
	stage = start_stage()
	max_stage = stage
	kills_in_stage = 0
	auto_boss = true
	retry_power = 0.0
	_start_kit()
	for k in keep:
		k["id"] = _next_id
		_next_id += 1
		items.append(k)
		var slot := str(k["kind"])
		var cur := worn_item(slot)
		if cur.is_empty() or item_rating(k) >= item_rating(cur):
			worn[slot] = int(k["id"])
	_sync_equip()
	changed.emit()
	rebirthed.emit()
	save_game()
	return true


## A menu sound (강화, 합성). Found by path: tests load this without the
## Sfx autoload.
func _sound(key: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var sfx := tree.root.get_node_or_null("Sfx") if tree else null
	if sfx:
		sfx.play(key)

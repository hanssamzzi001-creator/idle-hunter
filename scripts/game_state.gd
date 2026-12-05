extends Node
## Autoload "GameState": the player's progress, derived stats, saving and
## offline rewards. Battle and UI read from here and call its methods.

signal changed
signal leveled_up(new_level: int)
signal weapon_unlocked(key: String)
signal offline_reward_ready(seconds: int, xp_gain: float, gold_gain: float)

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1
const AUTOSAVE_SEC := 10.0

var level := 1
var xp := 0.0
var gold := 0.0
var stat_points := 0
var stats := {"atk": 0, "hp": 0, "crit": 0}
var equip := {"weapon": 0, "gloves": 0, "ring": 0, "silencer": 0, "helmet": 0, "armor": 0, "boots": 0}
## Defense levels. 0 means not built yet; the wall starts built.
var defenses := {"wall": 1, "turret": 0, "mine": 0, "wire": 0}
## Equipped weapon (Balance.WEAPONS key) and suit (Balance.SUITS key).
var weapon := "pistol"
var suit := "assault"
var stage := 1
var max_stage := 1
var kills_in_stage := 0
var auto_boss := true
var last_save_unix := 0

## After a lost boss fight the boss is not retried automatically until the
## survivor has grown stronger than this (attack x health), so the run
## does not loop dying to the same boss.
var retry_power := 0.0

var pending_offline := {}
var _autosave_timer := 0.0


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
	var equip_levels := 0
	for s in Balance.ATTACK_SLOTS:
		equip_levels += int(equip[s])
	return Balance.base_attack(level) \
		* (1.0 + Balance.STAT_BONUS_PER_POINT * int(stats["atk"])) \
		* (1.0 + Balance.EQUIP_BONUS_PER_LEVEL * equip_levels)


func max_hp() -> float:
	var equip_levels := 0
	for s in Balance.DEFENSE_SLOTS:
		equip_levels += int(equip[s])
	return Balance.base_hp(level) \
		* (1.0 + Balance.STAT_BONUS_PER_POINT * int(stats["hp"])) \
		* (1.0 + Balance.EQUIP_BONUS_PER_LEVEL * equip_levels) \
		* float(Balance.SUITS[suit]["hp"])


func crit_chance() -> float:
	var c := Balance.CRIT_BASE + Balance.CRIT_PER_POINT * int(stats["crit"]) + Balance.SCOPE_CRIT_PER_LEVEL * int(equip["ring"])
	return minf(c, Balance.CRIT_CAP)


## Seconds between shots with the extended magazine.
func fire_interval() -> float:
	var faster := minf(Balance.MAG_RATE_PER_LEVEL * int(equip["gloves"]), Balance.MAG_RATE_CAP)
	return float(weapon_info()["interval"]) * (1.0 - faster)


## Gunshots carry this share of their normal distance.
func shot_noise_mult() -> float:
	return 1.0 - minf(Balance.SILENCER_PER_LEVEL * int(equip["silencer"]), Balance.SILENCER_CAP)


func suit_info() -> Dictionary:
	return Balance.SUITS[suit]


func suit_owned(key: String) -> bool:
	return max_stage >= int(Balance.SUITS[key]["unlock"])


func equip_suit(key: String) -> void:
	if suit_owned(key) and key != suit:
		suit = key
		changed.emit()


func average_hit() -> float:
	return attack_power() * (1.0 + crit_chance() * (Balance.CRIT_MULT - 1.0))


## How far the equipped gun reaches (px on the floor).
func weapon_range() -> float:
	return float(weapon_info()["range"])


func weapon_info() -> Dictionary:
	return Balance.WEAPONS[weapon]


func weapon_owned(key: String) -> bool:
	return max_stage >= int(Balance.WEAPONS[key]["unlock"])


func equip_weapon(key: String) -> void:
	if weapon_owned(key) and key != weapon:
		weapon = key
		changed.emit()


## Survivor damage per second (the turret and wire scale with it).
func hero_dps() -> float:
	return average_hit() / Balance.ATTACK_INTERVAL * Balance.weapon_dps_mult(weapon) * float(weapon_info()["interval"]) / fire_interval()


func kills_per_minute() -> float:
	var w := weapon_info()
	var per_shot := average_hit() * float(w["dmg"]) * int(w["pellets"])
	var hits := ceilf(Balance.monster_hp(stage) / per_shot)
	var seconds := hits * fire_interval() + Balance.WALK_TIME_EST
	return 60.0 / seconds


func boss_ready() -> bool:
	return kills_in_stage >= Balance.KILLS_PER_STAGE


# --- Progress --------------------------------------------------------------

func power() -> float:
	return attack_power() * max_hp()


func _check_retry() -> void:
	if not auto_boss and retry_power > 0.0 and power() > retry_power * 1.0001:
		auto_boss = true
		retry_power = 0.0


func add_rewards(xp_gain: float, gold_gain: float) -> void:
	xp += xp_gain
	gold += gold_gain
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
	stage += 1
	if stage > max_stage:
		max_stage = stage
		# A new gun is the chapter boss's drop; switch to it right away.
		for key in Balance.WEAPON_ORDER:
			if int(Balance.WEAPONS[key]["unlock"]) == max_stage:
				weapon = key
				weapon_unlocked.emit(key)
	kills_in_stage = 0
	auto_boss = true
	changed.emit()
	save_game()


func boss_failed() -> void:
	auto_boss = false
	retry_power = power()
	changed.emit()


## The survivor died: fall back one stage and start its kill count over.
func retreat_stage() -> void:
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


func upgrade_defense(key: String) -> bool:
	if not defenses.has(key) or not defense_unlocked(key):
		return false
	var cost := defense_cost(key)
	if gold < cost:
		return false
	gold -= cost
	defenses[key] = int(defenses[key]) + 1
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


func upgrade_cost(slot: String) -> float:
	return Balance.equip_cost(int(equip[slot]))


func upgrade_equip(slot: String) -> bool:
	if not equip.has(slot):
		return false
	var cost := upgrade_cost(slot)
	if gold < cost:
		return false
	gold -= cost
	equip[slot] = int(equip[slot]) + 1
	_check_retry()
	changed.emit()
	return true


# --- Offline rewards -------------------------------------------------------

func offline_reward(seconds: int) -> Dictionary:
	var secs := clampi(seconds, 0, Balance.OFFLINE_MAX_SEC)
	var kills := kills_per_minute() * secs / 60.0 * Balance.OFFLINE_EFFICIENCY
	return {
		"seconds": secs,
		"xp": kills * Balance.kill_exp(stage),
		"gold": kills * Balance.kill_gold(stage),
	}


## Called by the UI once it is listening, and again when the app resumes.
func check_offline() -> void:
	if last_save_unix <= 0:
		return
	var now := int(Time.get_unix_time_from_system())
	var elapsed := now - last_save_unix
	if elapsed < Balance.OFFLINE_MIN_SEC:
		return
	pending_offline = offline_reward(elapsed)
	last_save_unix = now
	offline_reward_ready.emit(int(pending_offline["seconds"]), pending_offline["xp"], pending_offline["gold"])


func claim_offline(multiplier: float) -> void:
	if pending_offline.is_empty():
		return
	var reward := pending_offline
	pending_offline = {}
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
		"weapon": weapon,
		"suit": suit,
		"stage": stage,
		"max_stage": max_stage,
		"kills_in_stage": kills_in_stage,
		"auto_boss": auto_boss,
		"retry_power": retry_power,
		"last_save_unix": last_save_unix,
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
	stage = maxi(1, int(d.get("stage", 1)))
	max_stage = maxi(stage, int(d.get("max_stage", stage)))
	suit = str(d.get("suit", "assault"))
	if not Balance.SUITS.has(suit) or not suit_owned(suit):
		suit = "assault"
	weapon = str(d.get("weapon", "pistol"))
	if not Balance.WEAPONS.has(weapon) or not weapon_owned(weapon):
		weapon = "pistol"
	kills_in_stage = clampi(int(d.get("kills_in_stage", 0)), 0, Balance.KILLS_PER_STAGE)
	auto_boss = bool(d.get("auto_boss", true))
	retry_power = float(d.get("retry_power", 0.0))
	last_save_unix = int(d.get("last_save_unix", 0))


func save_game() -> void:
	_autosave_timer = 0.0
	if pending_offline.is_empty():
		last_save_unix = int(Time.get_unix_time_from_system())
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Save failed: %s" % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(to_dict()))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		from_dict(parsed)
	else:
		push_warning("Save file unreadable, starting fresh")

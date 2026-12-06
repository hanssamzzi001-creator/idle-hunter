extends SceneTree
## Headless checks for formulas and progression logic.
## Run: godot --headless --path . -s res://tests/run_tests.gd

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_format()
	_test_curves()
	_test_progress()
	_test_offline()
	_test_save_roundtrip()
	_test_defenses()
	_test_retreat()
	_test_weapons()
	_test_ambush()
	_test_gun_grades()
	_test_zone_specials()
	_test_agent_skills()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + what)


func _new_state() -> Node:
	return load("res://scripts/game_state.gd").new()


func _test_format() -> void:
	check(Balance.format_num(0) == "0", "format 0")
	check(Balance.format_num(9999) == "9999", "format 9999")
	check(Balance.format_num(12000) == "1.2만", "format 1.2만: " + Balance.format_num(12000))
	check(Balance.format_num(350000000) == "3.5억", "format 3.5억: " + Balance.format_num(350000000))
	check(Balance.format_num(20000) == "2만", "format 2만: " + Balance.format_num(20000))
	check(Balance.format_num(1.5e12) == "1.5조", "format 1.5조")
	check(Balance.stage_label(1) == "1-1", "stage 1-1")
	check(Balance.stage_label(11) == "2-1", "stage 2-1")
	check(Balance.stage_label(10) == "1-10", "stage 1-10")


func _test_curves() -> void:
	check(is_equal_approx(Balance.exp_to_next(1), 100.0), "exp L1")
	check(Balance.exp_to_next(50) > Balance.exp_to_next(49), "exp grows")
	check(is_equal_approx(Balance.monster_hp(1), 25.0 * 0.55), "monster hp s1 (early ramp)")
	check(is_equal_approx(Balance.early_ramp(4), 1.0), "early ramp ends at stage 4")
	check(is_equal_approx(Balance.boss_hp(1), 250.0 * 0.55), "boss hp s1")
	# A hero who has spent their points and gold (as the auto-play
	# simulation does) should beat the early stage bosses in time.
	for s in [1, 5, 10]:
		var st := _new_state()
		st.level = s + 2
		st.stats["atk"] = 2 * (s + 1)
		st.stats["hp"] = s + 1
		for slot in st.equip.keys():
			st.equip[slot] = s
		var time_to_kill: float = ceilf(Balance.boss_hp(s) * float(Balance.boss_type(s)["hp"]) / st.average_hit()) * Balance.ATTACK_INTERVAL
		var wall_hp: float = st.max_hp() * Balance.wall_hp_ratio(1)
		var time_to_die: float = (st.max_hp() + wall_hp) / (Balance.boss_damage(s) * float(Balance.boss_type(s)["atk"])) * Balance.BOSS_ATTACK_INTERVAL
		check(time_to_kill < Balance.BOSS_TIME_LIMIT, "boss %d killable in time (%.1fs)" % [s, time_to_kill])
		check(time_to_kill < time_to_die, "boss %d: hero survives (%.1f < %.1f)" % [s, time_to_kill, time_to_die])
		st.free()


func _test_progress() -> void:
	var st := _new_state()
	st.add_rewards(150.0, 10.0)
	check(st.level == 2, "level up once at 100 xp (level=%d)" % st.level)
	check(is_equal_approx(st.xp, 50.0), "xp carried over")
	check(st.stat_points == Balance.STAT_POINTS_PER_LEVEL, "stat points granted")
	var atk_before: float = st.attack_power()
	check(st.spend_stat("atk"), "spend stat")
	check(st.attack_power() > atk_before, "atk stat raises attack")
	check(not st.upgrade_equip("weapon"), "upgrade blocked without gold")
	st.gold = 1000.0
	check(st.upgrade_equip("weapon"), "upgrade with gold")
	check(st.equip["weapon"] == 1, "weapon level 1")
	check(st.gold < 1000.0, "gold spent")
	for i in Balance.KILLS_PER_STAGE + 3:
		st.register_kill()
	check(st.kills_in_stage == Balance.KILLS_PER_STAGE, "kills capped")
	check(st.boss_ready(), "boss ready")
	st.boss_failed()
	check(not st.auto_boss, "auto boss off after fail")
	st.request_boss()
	check(st.auto_boss, "auto boss on after request")
	st.free()


func _test_offline() -> void:
	var st := _new_state()
	var day: Dictionary = st.offline_reward(24 * 3600)
	var cap: Dictionary = st.offline_reward(Balance.OFFLINE_MAX_SEC)
	check(is_equal_approx(day["xp"], cap["xp"]), "offline capped at max hours")
	check(day["seconds"] == Balance.OFFLINE_MAX_SEC, "offline seconds capped")
	var none: Dictionary = st.offline_reward(-50)
	check(none["xp"] == 0.0, "negative elapsed gives nothing")
	st.free()


func _test_save_roundtrip() -> void:
	var a := _new_state()
	a.level = 7
	a.gold = 1234.5
	a.stage = 13
	a.equip["armor"] = 4
	a.stats["crit"] = 2
	var b := _new_state()
	b.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	check(b.level == 7 and b.stage == 13, "roundtrip level/stage")
	check(is_equal_approx(b.gold, 1234.5), "roundtrip gold")
	check(b.equip["armor"] == 4 and b.stats["crit"] == 2, "roundtrip equip/stats")
	a.free()
	b.free()


func _test_defenses() -> void:
	var st := _new_state()
	check(st.defenses["wall"] == 1, "wall starts built")
	check(not st.defense_unlocked("turret"), "turret locked at start")
	st.gold = 1e9
	check(not st.upgrade_defense("turret"), "locked defense cannot be built")
	check(st.upgrade_defense("wall"), "wall upgrade")
	check(st.defenses["wall"] == 2, "wall level 2")
	st.max_stage = int(Balance.DEFENSE_UNLOCK["turret"])
	check(st.defense_unlocked("turret"), "turret unlocks at its stage")
	check(st.upgrade_defense("turret"), "turret built")
	check(Balance.wire_slow(1000) <= 0.65, "wire slow capped at 65%")
	check(Balance.zombie_kind_for(1, 0.0) == "walker", "only walkers on stage 1")
	check(Balance.zombie_kind_for(10, 0.0) == "runner", "runners from stage 10")
	check(Balance.zombie_kind_for(30, 0.05) == "brute", "brutes from stage 30")
	check(Balance.zombie_kind_for(30, 0.99) == "walker", "walkers stay the main kind")
	var b := _new_state()
	b.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(b.defenses["wall"] == 2 and b.defenses["turret"] == 1, "defenses saved")
	check(Balance.boss_type(1) != Balance.boss_type(2), "boss types alternate")
	st.free()
	b.free()


func _test_retreat() -> void:
	var st := _new_state()
	st.stage = 5
	st.max_stage = 5
	st.kills_in_stage = 7
	st.retreat_stage()
	check(st.stage == 4 and st.kills_in_stage == 0, "death drops one stage")
	check(not st.auto_boss, "no auto retry right after retreat")
	st.stat_points = 1
	st.spend_stat("atk")
	check(st.auto_boss, "auto retry resumes once stronger")
	st.stage = 1
	st.retreat_stage()
	check(st.stage == 1, "stage never below 1")
	st.free()


func _test_ambush() -> void:
	check(Balance.WEAPONS["rifle"]["range"] > Balance.WEAPONS["pistol"]["range"], "rifle reaches further than pistol")
	check(Balance.WEAPONS["shotgun"]["range"] < Balance.WEAPONS["smg"]["range"], "shotgun is shortest")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for room in FloorMap.ROOMS.size():
		for i in 5:
			var p := FloorMap.hiding_spot(room, rng)
			if FloorMap.room_of(p) != room or not FloorMap.walkable(p):
				check(false, "hiding spot inside room %d: %s" % [room, p])
				return
	check(true, "hiding spots stay inside their rooms")


func _test_weapons() -> void:
	var prev := 0.0
	for key in Balance.WEAPON_ORDER:
		var m := Balance.weapon_dps_mult(key)
		check(m >= prev, "later weapon not weaker: " + key)
		prev = m
	var st := _new_state()
	check(st.weapon == "pistol", "start with pistol")
	st.equip_weapon("rifle")
	check(st.weapon == "pistol", "locked weapon cannot be equipped")
	st.stage = 5
	st.max_stage = 5
	st.boss_cleared()
	check(st.weapon == "smg" and st.weapon_owned("smg"), "boss of 1-5 gives the SMG")
	st.equip_weapon("pistol")
	check(st.weapon == "pistol", "switch back to pistol")
	var b := _new_state()
	b.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(b.weapon == "pistol" and b.weapon_owned("smg"), "weapon saved")
	check(Balance.armor_tier(0) == 0 and Balance.armor_tier(1) == 1 and Balance.armor_tier(25) == 3, "armor tiers")
	st.free()
	b.free()


func _test_zone_specials() -> void:
	check(Balance.zombie_kind_for(50, 0.1, "fire") == "burner", "fire floor: burner in the special share")
	check(Balance.zombie_kind_for(50, 0.1, "flood") == "bloater", "flood floor: bloater")
	check(Balance.zombie_kind_for(50, 0.1, "blackout") == "shadow", "blackout floor: shadow")
	check(Balance.zombie_kind_for(50, 0.1) != "burner", "no theme: no specials")
	var counts := {}
	for i in 1000:
		var k := Balance.zombie_kind_for(50, i / 1000.0, "fire")
		counts[k] = counts.get(k, 0) + 1
	check(absi(int(counts.get("burner", 0)) - 250) <= 2, "a quarter of a fire floor burns (%s)" % counts)
	check(counts.has("runner") and counts.has("brute"), "the rest still mixes runners and brutes")
	check(Balance.zombie_fireproof("burner") and not Balance.zombie_fireproof("walker"), "burners don't burn")


func _test_agent_skills() -> void:
	check(Balance.AGENT_SKILL_ORDER.size() == 4, "four agent skills")
	var last := 0
	for k in Balance.AGENT_SKILL_ORDER:
		var d: Dictionary = Balance.AGENT_SKILLS[k]
		check(float(d["cd"]) > 0.0 and int(d["unlock"]) >= last, "%s: cooldown set, unlocks in order" % k)
		last = int(d["unlock"])
	check(int(Balance.AGENT_SKILLS["grenade"]["unlock"]) == 1, "grenade ready from the start")
	check(Balance.FOCUS_RATE > 1.0 and Balance.AID_HEAL > 0.0 and Balance.DECOY_TIME > 0.0, "skill effects positive")
	check(Balance.MINE_SPOTS >= 1 and Balance.MINE_REARM > 0.0, "mines re-arm on their spots")


func _test_gun_grades() -> void:
	var st := _new_state()
	st.gold = 1e12
	var base: float = st.attack_power()
	check(st.upgrade_gun("pistol"), "gun level up")
	check(st.attack_power() > base, "gun level raises firepower")
	check(not st.upgrade_gun("rifle"), "locked gun cannot be upgraded")
	for i in 9:
		st.upgrade_gun("pistol")
	check(st.gun_level("pistol") == 10 and st.gun_promoting("pistol"), "grade full at level 10")
	check(not st.upgrade_gun("pistol"), "promotion needs cores")
	st.cores = Balance.GUN_PROMO_CORES[0]
	check(st.upgrade_gun("pistol"), "promoted with cores")
	check(st.gun_grade("pistol") == 1 and st.gun_level("pistol") == 0 and st.cores == 0, "grade 1, cores spent")
	st.equip["weapon"] = 10
	check(st.upgrade_core_cost("weapon") == Balance.PART_CORES_PER_TIER, "part level 10 needs cores")
	check(not st.upgrade_equip("weapon"), "part step blocked without cores")
	var cores_before: int = st.cores
	st.stage = 25
	st.boss_cleared()
	check(st.cores == cores_before + Balance.boss_cores(25), "boss drops cores")
	var b := _new_state()
	b.from_dict(st.to_dict())
	check(b.gun_grade("pistol") == 1 and b.cores == st.cores, "guns and cores saved")
	st.equip["armor"] = 1000
	check(st.damage_taken_mult(false) >= 1.0 - Balance.VEST_REDUCTION_CAP - 0.0001, "vest capped")
	check(Balance.vest_reduction(90) > Balance.vest_reduction(40), "vest keeps growing to SSS")
	check(Balance.equip_grade(1) == 0 and Balance.equip_grade(10) == 0 and Balance.equip_grade(11) == 1 and Balance.equip_grade(90) == 8, "letter grade per 10 levels")
	check(Balance.equip_grade_label(34) == "C등급 4단계", "grade label")
	var cap := _new_state()
	cap.gold = 1e30
	cap.cores = 100000
	cap.equip["armor"] = Balance.EQUIP_MAX_LEVEL
	check(not cap.upgrade_equip("armor"), "SSS 10 is the top")
	cap.free()

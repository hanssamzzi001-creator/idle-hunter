extends SceneTree
## Headless checks for formulas and progression logic.
## Run: godot --headless --path . -s res://tests/run_tests.gd

var _failures := 0
var _checks := 0


func _initialize() -> void:
	GameClock.persist = false
	GameClock.reset()
	_test_format()
	_test_curves()
	_test_progress()
	_test_offline()
	_test_save_roundtrip()
	_test_defenses()
	_test_camp_board()
	_test_retreat()
	_test_weapons()
	_test_new_guns()
	_test_ambush()
	_test_layouts()
	_test_ruins()
	_test_walkers()
	_test_map_deck()
	_test_gun_grades()
	_test_gun_parts()
	_test_record()
	_test_merge_all()
	_test_part_roles()
	_test_zone_specials()
	_test_agent_skills()
	_test_magazine()
	_test_rebirth()
	_test_one_hand_layout()
	_test_armor_sets()
	_test_retention()
	_test_stakes()
	_test_gun_carry()
	_test_floor_counter()
	_test_curve_shape()
	_test_cover_reach()
	_test_safe_save()
	_test_game_clock()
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
	check(not st.upgrade_equip("weapon"), "part upgrade needs scrap too")
	st.scrap = 5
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
	# An unclaimed reward is kept and grows, and survives a save/load.
	st.stage = 20
	st.last_save_unix = int(Time.get_unix_time_from_system()) - 3600
	st.check_offline()
	var first: float = st.pending_offline.get("gold", 0.0)
	st.check_offline()
	check(float(st.pending_offline.get("gold", 0.0)) >= first and first > 0.0, "unclaimed offline reward is not replaced")
	var back := _new_state()
	back.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(int(back.pending_offline.get("seconds", 0)) == int(st.pending_offline["seconds"]), "unclaimed offline reward is saved")
	back.free()
	st.free()


func _test_save_roundtrip() -> void:
	var a := _new_state()
	a.level = 7
	a.gold = 1234.5
	a.stage = 13
	var vest: Dictionary = a.new_item("armor", "", 1, 14)
	a.items.append(vest)
	a.equip_item(int(vest["id"]))
	a.stats["crit"] = 2
	var b := _new_state()
	b.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	check(b.level == 7 and b.stage == 13, "roundtrip level/stage")
	check(is_equal_approx(b.gold, 1234.5), "roundtrip gold")
	check(b.equip["armor"] == 14 and b.stats["crit"] == 2, "roundtrip worn vest/stats")
	var same: bool = b.items.size() == a.items.size()
	var bo: Array = b.worn_item("armor")["opts"]
	for n in vest["opts"].size():
		same = same and bo[n][0] == vest["opts"][n][0] and int(bo[n][1]) == int(vest["opts"][n][1]) and absf(float(bo[n][2]) - float(vest["opts"][n][2])) < 0.001
	check(same, "roundtrip items and options")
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
	# Zombie variety: each new kind shows up from its stage, inside the
	# balance thread's limits, and walkers still come at the end.
	for key in Balance.FLOOR_KINDS:
		var k: Dictionary = Balance.ZOMBIE_KINDS[key]
		var from := int(k["from"])
		var seen_before := false
		var seen_after := false
		for i in 1000:
			if Balance.zombie_kind_for(from - 1, i / 1000.0) == key:
				seen_before = true
			if Balance.zombie_kind_for(from, i / 1000.0) == key:
				seen_after = true
		check(not seen_before and seen_after, "%s comes from stage %d" % [key, from])
		var hp := float(k["hp"])
		check(hp >= 0.5 and hp <= 4.0 and float(k["speed"]) >= 0.6 and float(k["speed"]) <= 1.9 \
				and hp * float(k["speed"]) <= 2.8 and float(k["dmg"]) >= 0.8 and float(k["dmg"]) <= 2.0 \
				and (key == "brute" or absf(float(k["reward"]) - maxf(1.0, hp * 0.65)) < 0.02) and float(k["share"]) <= 0.25, "%s within balance limits" % key)
	var walkers := 0
	for i in 1000:
		if Balance.zombie_kind_for(100, i / 1000.0) == "walker":
			walkers += 1
	check(walkers >= 100, "walkers still come late (%d / 1000)" % walkers)
	check(Balance.elite_chance(34) == 0.0 and Balance.elite_chance(35) > 0.0 and Balance.elite_chance(200) <= 0.1, "elite chance 0 -> 10%")
	check(Balance.CODEX_ZOMBIES.size() == 16, "codex lists 16 zombies")
	var b := _new_state()
	b.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(b.defenses["wall"] == 2 and b.defenses["turret"] == 1, "defenses saved")
	check(Balance.boss_type(1) != Balance.boss_type(2), "boss types alternate")
	st.free()
	b.free()


func _test_camp_board() -> void:
	var st := _new_state()
	check(st.formation == "front", "front formation at start")
	check(Balance.formation_count(st.formation, "wall") == 3, "front formation has three wall pieces")
	check(not st.set_formation("ring"), "ring locked at start")
	for key in Balance.FORMATION_ORDER:
		var cells: Dictionary = Balance.formation_cells(key)
		check(not cells.has("%d,%d" % [Balance.CAMP_HERO.x, Balance.CAMP_HERO.y]), "no piece on the survivor " + key)
		for c in cells:
			check(Balance.DEFENSES.has(str(cells[c])), "known kind in " + key)
	st.max_stage = 20
	check(st.set_formation("ring"), "ring at stage 20")
	var b := _new_state()
	b.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(b.formation == "ring", "formation saved")
	check(Balance.formation_count("mines", "mine") == 5, "mine field has five mines")
	check(Balance.defense_next_look("turret", 6) == 10 and Balance.defense_next_look("wall", 6) == 20, "next look")
	check([1, 5, 10, 20, 40].map(func(l): return Balance.drone_count(l)) == [1, 1, 2, 2, 3] and Balance.drone_count(0) == 0, "drone count by grade")
	for f in Balance.FORMATION_ORDER:
		for l in [1, 10, 40]:
			var total := Balance.drone_fire_share(f, l) * Balance.drone_count(l)
			check(is_equal_approx(total, float(Balance.formation_count(f, "turret"))), "drones keep %s fire at Lv.%d" % [f, l])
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
	for li in FloorMap.layout_count():
		FloorMap.use_layout(li)
		for room in FloorMap.ROOMS.size():
			for i in 5:
				var p := FloorMap.hiding_spot(room, rng)
				if FloorMap.room_of(p) != room or not FloorMap.walkable(p):
					check(false, "hiding spot inside room %d of %s: %s" % [room, FloorMap.NAME, p])
					return
	check(true, "hiding spots stay inside their rooms")
	FloorMap.use_layout(0)


## Every building: rooms don't overlap, doors sit on the wall shared with
## their parent room, furniture stays inside its room, and every room
## (and the boss's spawn) can be walked to from the start.
func _test_layouts() -> void:
	check(FloorMap.layout_count() >= 5, "several map layouts")
	var rr := RandomNumberGenerator.new()
	rr.seed = 11
	var seen := {}
	var repeat := false
	for k in 60:
		var nxt := FloorMap.random_layout(rr)
		repeat = repeat or nxt == FloorMap.current
		seen[nxt] = true
		FloorMap.use_layout(nxt)
	check(not repeat and seen.size() == FloorMap.layout_count(), "random next map, never the same twice in a row")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	MapDeck.persist = false
	var maps: Array = []
	for li in FloorMap.layout_count():
		maps.append(Vector2i(li, 1))
	for st in [11, 23, 37, 50, 61, 90]:
		for li in FloorMap.layout_count():
			maps.append(Vector2i(li, st))
	# Every card of the deck, small and large, a few draws each.
	for id in MapDeck.ids():
		var c := MapDeck.info(id)
		var at: Array = [maxi(3, int(c["from"])), 26, 48] if c["above"] else []
		if c["below"]:
			at += [52, 90]
		for st in at:
			for salt in [1, 2]:
				maps.append([id, st, salt])
	var biggest := 0.0
	for m in maps:
		var t0 := Time.get_ticks_msec()
		var card := m is Array
		var stage: int = m[1] if card else m.y
		if card:
			FloorMap.use_card({"id": m[0], "salt": m[2], "look": MapDeck.info(m[0])["looks"][0], "light": "noon"}, stage)
		else:
			FloorMap.use_map(m.x, m.y)
		var ms := Time.get_ticks_msec() - t0
		var n := "%s(st %d%s)" % [FloorMap.NAME, stage, " " + str(m[0]) + "#" + str(m[2]) if card else ""]
		var rooms := FloorMap.ROOMS
		var screens := FloorMap.SIZE.x * FloorMap.SIZE.y / (720.0 * 1280.0)
		biggest = maxf(biggest, screens)
		var ok := true
		for i in rooms.size():
			for j in range(i + 1, rooms.size()):
				if rooms[i].intersection(rooms[j]).get_area() > 0.5:
					check(false, "%s: rooms %d and %d overlap" % [n, i, j])
					ok = false
		for i in rooms.size():
			if i == FloorMap.HALL:
				continue
			var d := FloorMap.DOORS[i]
			var par := rooms[FloorMap.PARENTS[i]]
			var on_room := rooms[i].grow(0.5).has_point(d) and not rooms[i].grow(-0.5).has_point(d)
			var on_par := par.grow(0.5).has_point(d) and not par.grow(-0.5).has_point(d)
			var dv := FloorMap.door_vertical(i)
			var along := Vector2(0, FloorMap.DOOR_WIDTH / 2.0) if dv else Vector2(FloorMap.DOOR_WIDTH / 2.0, 0)
			var span_ok := rooms[i].grow(0.5).has_point(d - along) and rooms[i].grow(0.5).has_point(d + along) \
					and par.grow(0.5).has_point(d - along) and par.grow(0.5).has_point(d + along)
			if not (on_room and on_par and span_ok):
				check(false, "%s: door of %s not on a shared wall" % [n, FloorMap.ROOM_NAMES[i]])
				ok = false
		for f in FloorMap.FURNITURE:
			if not rooms[int(f[0])].encloses(f[1]):
				check(false, "%s: furniture %s outside room %d" % [n, f[1], f[0]])
				ok = false
		# Door posts touch the wall on both sides (some stood loose inside a
		# wide opening).
		for g in FloorMap.doorways():
			for sgn in [-1.0, 1.0]:
				var e: Vector2 = g[0] + (Vector2(0, 1) if g[1] else Vector2(1, 0)) * sgn * (float(g[2]) / 2.0 + 3.0)
				if not FloorMap.walls().any(func(w: PackedVector2Array) -> bool: return e.distance_to(Geometry2D.get_closest_point_to_segment(e, w[0], w[1])) < 4.0):
					check(false, "%s: door post off the wall at %s" % [n, e])
					ok = false
		var outside := FloorMap.YARD.has_area() and FloorMap.YARD.has_point(FloorMap.START_SPOT)
		check((outside or FloorMap.room_of(FloorMap.START_SPOT) == FloorMap.HALL) and FloorMap.walkable(FloorMap.START_SPOT), "%s: start spot in the yard (or hall)" % n)
		if outside:
			check(FloorMap.path(FloorMap.START_SPOT, FloorMap.ROOMS[FloorMap.HALL].get_center()).size() > 0 and FloorMap.walkable(FloorMap.ENTRANCE + Vector2(0, -30)), "%s: front door leads in" % n)
		check(FloorMap.is_free(FloorMap.BOSS_SPAWN), "%s: boss spawn is free" % n)
		for hz in ["", "flood", "fire", "blackout"]:
			if hz != "":
				FloorMap.force_hazard(hz, stage)
			if FloorMap.in_fire(FloorMap.START_SPOT) or FloorMap.in_water(FloorMap.START_SPOT) or FloorMap.in_fire(FloorMap.BOSS_SPAWN):
				check(false, "%s: %s hazard on the start or boss spot" % [n, hz])
				ok = false
			for f in FloorMap.FIRES:
				for d in FloorMap.DOORS:
					if d != Vector2(-1, -1) and f.grow(60.0).has_point(d):
						check(false, "%s: fire in a doorway" % n)
						ok = false
		print("  %s: %d rooms, %.1f screens, %d furniture, %d walls, %d ms, %d boxed-in cells" % [n, rooms.size(), screens, FloorMap.FURNITURE.size(), FloorMap.walls().size(), ms, FloorMap.pocket_cells])
		check(FloorMap.START_SPOT.y > FloorMap.SIZE.y * 0.5 or FloorMap.SIZE.y < 1300.0, "%s: start near the bottom" % n)
		var targets: Array[Vector2] = [FloorMap.BOSS_SPAWN]
		for i in rooms.size():
			targets.append(FloorMap.random_spot(i, rng))
		for t in targets:
			var way := FloorMap.path(FloorMap.START_SPOT, t)
			var at := FloorMap.START_SPOT
			var walked := true
			for w in way:
				var steps := int(at.distance_to(w) / 6.0) + 1
				for k in steps + 1:
					if not FloorMap.passable(at.lerp(w, float(k) / steps)):
						walked = false
				at = w
			if not walked or at.distance_to(t) > 1.0:
				check(false, "%s: no clear walk from the start to %s (room %s)" % [n, t, FloorMap.ROOM_NAMES[FloorMap.room_of(t)]])
				ok = false
				break
		check(ok, "%s layout is consistent" % n)
		if card and int(MapDeck.info(m[0])["plan"]) == Blueprints.PLAN:
			# 이드 2026-12-13: no big open lot with small rooms stuck to it.
			var total := 0.0
			var top := 0.0
			for r in rooms:
				total += r.get_area()
				top = maxf(top, r.get_area())
			check(top / total <= 0.2, "%s: no room over a fifth of the floor (%.2f)" % [n, top / total])
			check(rooms.size() >= 9, "%s: has %d rooms" % [n, rooms.size()])
	check(biggest <= 10.0, "largest map stays within ~9 screens (%.1f)" % biggest)
	FloorMap.use_layout(0)


## Bombed-out buildings: every way they come down, on every ground, small,
## large and below ground. The start is open, the boss has room at the far
## end, every zone zombies are put in can be walked to, and no two pieces of
## the building lie over each other.
func _test_ruins() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var kinds: Array = RuinMap.KINDS.keys()
	var n := 0
	var worst_ms := 0
	var least := 1.0
	for shape in RuinMap.SHAPES:
		for site in RuinMap.SITES:
			for stage in [1, 18, 48, 70]:
				var salt: int = n * 37 + stage
				var card := {"id": MapDeck.RUIN, "shape": shape, "kind": kinds[n % kinds.size()], "site": site, "salt": salt, "look": "", "light": "noon"}
				n += 1
				var t0 := Time.get_ticks_msec()
				FloorMap.use_card(card, stage)
				worst_ms = maxi(worst_ms, Time.get_ticks_msec() - t0)
				var what := "ruin %s/%s/%s salt %d stage %d" % [shape, card["kind"], site, salt, stage]
				var bad := _ruin_fault(rng, stage)
				if bad != "":
					check(false, "%s: %s" % [what, bad])
				var open := 0
				for f in FloorMap._free:
					open += f
				least = minf(least, float(open) / FloorMap._free.size())
	check(n == RuinMap.SHAPES.size() * RuinMap.SITES.size() * 4, "ruins: %d floors laid out" % n)
	print("  ruins: %d floors, slowest %d ms, least open %.0f%%" % [n, worst_ms, least * 100.0])
	# This one had a hair-thin spur in a floor (bug hunt, 2026-12-23).
	FloorMap.use_card({"id": MapDeck.RUIN, "shape": "breach", "kind": "works", "site": "yard", "salt": 22052, "look": "", "light": "noon"}, 64)
	check(_ruin_fault(rng, 64) == "", "ruins: breach/works/yard 22052 can be filled")
	# The same card is the same floor again.
	var c := {"id": MapDeck.RUIN, "shape": "breach", "kind": "home", "site": "road", "salt": 9, "look": "", "light": "noon"}
	FloorMap.use_card(c, 20)
	var one := [FloorMap.BOSS_SPAWN, FloorMap.walls().duplicate(true), FloorMap._free.duplicate()]
	FloorMap.use_layout(0)
	check(not RuinMap.active(), "ruins: other maps are not ruins")
	check(FloorMap.use_card(c, 20) and one == [FloorMap.BOSS_SPAWN, FloorMap.walls(), FloorMap._free], "ruins: a card always gives the same floor")
	check(not FloorMap.use_card(c, 20), "ruins: the floor being searched is kept")
	FloorMap.use_layout(0)


func _ruin_fault(rng: RandomNumberGenerator, stage: int) -> String:
	if FloorMap.SIZE.x * FloorMap.SIZE.y > FloorMap.MAX_SCREENS * 720.0 * 1280.0:
		return "larger than six screens"
	for d in 16:
		if not FloorMap.is_free(FloorMap.START_SPOT + Vector2.from_angle(TAU * d / 16.0) * 60.0):
			return "something stands on the start"
	if not FloorMap.is_free(FloorMap.BOSS_SPAWN) or FloorMap.BOSS_SPAWN.distance_to(FloorMap.START_SPOT) < FloorMap.SIZE.y * 0.4:
		return "boss spot %s" % FloorMap.BOSS_SPAWN
	var zones := 0
	var targets: Array[Vector2] = [FloorMap.BOSS_SPAWN]
	for i in FloorMap.ROOMS.size():
		if FloorMap.ROOM_WEIGHTS[i] > 0:
			zones += 1
			targets.append(FloorMap.random_spot(i, rng))
			targets.append(FloorMap.hiding_spot(i, rng))
	if zones < 12:
		return "only %d zones can be reached" % zones
	for t in targets:
		if not FloorMap.is_free(t):
			return "zombie spot %s is not free" % t
		var at := FloorMap.START_SPOT
		for w in FloorMap.path(at, t):
			var steps := int(at.distance_to(w) / 8.0) + 1
			for k in steps + 1:
				if not FloorMap.passable(at.lerp(w, float(k) / steps)):
					return "no clear walk to %s" % t
			at = w
		if at.distance_to(t) > 1.0:
			return "path stops short of %s" % t
	var fl: Array = RuinMap._pieces
	for i in fl.size():
		for j in i:
			for q in Geometry2D.intersect_polygons(fl[i], fl[j]):
				if q.size() > 2:
					return "pieces %d and %d overlap" % [i, j]
	for f in RuinMap.spec["floors"]:
		if Geometry2D.triangulate_polygon(f["pts"]).is_empty():
			return "a floor outline cannot be filled"
	for q in RuinMap.spec["props"]:
		if q["b"] < 20.0:
			continue
		for w in FloorMap.walls():
			if (q["p"] as Vector2).distance_to(Geometry2D.get_closest_point_to_segment(q["p"], w[0], w[1])) < 20.0:
				return "%s stands in a wall" % q["m"]
	for hz in ["flood", "fire", "blackout"]:
		FloorMap.force_hazard(hz, stage)
		if FloorMap.in_fire(FloorMap.START_SPOT) or FloorMap.in_water(FloorMap.START_SPOT) or FloorMap.in_fire(FloorMap.BOSS_SPAWN):
			return "%s on the start or boss spot" % hz
	return ""


## Walkers get where they are going by the rule zombies follow in Battle
## (toward the first point, the second within 6 px of it). A boss once swung
## between two cells for ever on ruin 29433 (bug hunt, 2026-12-23).
func _test_walkers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var kinds: Array = RuinMap.KINDS.keys()
	var cards: Array = [[{"id": MapDeck.RUIN, "shape": "pancake", "kind": "police", "site": "road", "salt": 29433, "look": "", "light": "noon"}, 55]]
	for i in 60:
		cards.append([{"id": MapDeck.RUIN, "shape": RuinMap.SHAPES[i % RuinMap.SHAPES.size()], "kind": kinds[i % kinds.size()],
				"site": RuinMap.SITES[i % RuinMap.SITES.size()], "salt": i * 7919, "look": "", "light": "noon"}, [10, 30, 50, 70][i % 4]])
	var walks := 0
	var lost := 0
	for c in cards:
		FloorMap.use_card(c[0], c[1])
		var from: Array[Vector2] = [FloorMap.BOSS_SPAWN]
		for i in FloorMap.ROOMS.size():
			if FloorMap.ROOM_WEIGHTS[i] > 0 and rng.randf() < 0.4:
				# Pushed about by the crowd, also a little into things.
				from.append(FloorMap.random_spot(i, rng) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 25.0))
		for p in from:
			walks += 1
			if not _walks_to(p, FloorMap.START_SPOT, rng.randf_range(1.0, 6.0)):
				lost += 1
				print("  lost: %s from %s" % [FloorMap.key, p])
	check(lost == 0, "ruins: %d of %d walkers never reached the survivor" % [lost, walks])
	FloorMap.use_layout(0)


func _walks_to(p: Vector2, dest: Vector2, step: float) -> bool:
	for i in int(9000.0 / step):
		var way := FloorMap.path(p, dest)
		var goal := way[1] if way.size() > 1 and p.distance_to(way[0]) < 6.0 else way[0]
		if way.size() == 1 and p.distance_to(goal) <= 47.0:
			return true
		p = p.move_toward(goal, step)
	return false


## The deck: 100 floors dealt a few times over. The way a building came
## down, what it was, its ground and its light stay away for a while, and a
## floor being searched keeps its map.
func _test_map_deck() -> void:
	MapDeck.persist = false
	MapDeck._loaded = true
	var nights := 0
	for run in 20:
		MapDeck.recent = []
		MapDeck.last_stage = -1
		MapDeck.last_card = {}
		var r := RandomNumberGenerator.new()
		r.seed = run
		var seen: Array = []
		for st in range(1, 101):
			var c: Dictionary = MapDeck.deal(st, r)
			if MapDeck.deal(st, r) != c:
				check(false, "deck: stage %d keeps its map" % st)
				return
			if not MapDeck._valid(c) or not MapLook.LIGHT.has(c["light"]) or (c["light"] == "lamps") != (st > FloorMap.GROW_UNTIL):
				check(false, "deck: card %s on stage %d" % [c, st])
				return
			for rule in [["shape", MapDeck.KEEP_SHAPE], ["kind", MapDeck.KEEP_KIND], ["site", 2], ["light", 1 if st <= FloorMap.GROW_UNTIL else 0]]:
				for q in seen.slice(maxi(seen.size() - int(rule[1]), 0)):
					if q[rule[0]] == c[rule[0]]:
						check(false, "deck: %s %s came back too soon (stage %d)" % [rule[0], c[rule[0]], st])
						return
			seen.append(c)
			nights += int(c["light"] == MapDeck.NIGHT)
	var share := nights / (20.0 * FloorMap.GROW_UNTIL)
	check(share > 0.27 and share < 0.4, "deck: about one floor in three is at night (%.2f)" % share)
	print("  deck: %.0f%% of floors above ground at night" % (share * 100.0))
	check(true, "deck: 20 runs to stage 100, no map kind comes back soon")
	for id in MapDeck.ids():
		for l in MapDeck.info(id)["looks"]:
			check(MapLook.LOOKS.has(l), "look %s exists" % l)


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
	check(Balance.AGENT_SKILL_ORDER.size() == 5, "five agent skills")
	var last := 0
	for k in Balance.AGENT_SKILL_ORDER:
		var d: Dictionary = Balance.AGENT_SKILLS[k]
		check(float(d["cd"]) > 0.0 and int(d["unlock"]) >= last, "%s: cooldown set, unlocks in order" % k)
		last = int(d["unlock"])
	check(int(Balance.AGENT_SKILLS["grenade"]["unlock"]) == 1, "grenade ready from the start")
	check(Balance.FOCUS_RATE > 1.0 and Balance.AID_HEAL > 0.0 and Balance.DECOY_TIME > 0.0, "skill effects positive")
	check(Balance.MINE_SPOTS >= 1 and Balance.MINE_REARM > 0.0, "mines re-arm on their spots")


func _test_new_guns() -> void:
	for g in ["lmg", "sniper", "flame", "gl"]:
		check(Balance.WEAPON_ORDER.has(g) and Balance.AIM_TURN.has(g) and Balance.GUN_NOISE.has(g), "%s is a full gun" % g)
		var w: Dictionary = Balance.WEAPONS[g]
		var mag := Balance.mag_size(g, 0)
		# Real fire: the next round leaves once both the interval and the
		# reload have passed.
		var cycle := (mag - 1) * float(w["interval"]) + maxf(Balance.reload_time(g), float(w["interval"]))
		var real := Balance.shot_mult(g) * mag / cycle
		var nominal := float(w["dmg"]) / float(w["interval"])
		check(absf(real / nominal - 1.0) < 0.25, "%s: round damage matches its listed damage per second (%.2f vs %.2f)" % [g, real, nominal])
	check(not Balance.WEAPONS.has("crossbow"), "crossbow was dropped (이드)")
	check(Balance.WEAPONS["sniper"]["range"] > Balance.WEAPONS["rifle"]["range"], "sniper reaches furthest")
	check(Balance.WEAPONS["flame"]["range"] < Balance.WEAPONS["shotgun"]["range"], "flamethrower is shortest")
	check(Balance.AIM_TURN["sniper"] < Balance.AIM_TURN["rifle"] and Balance.AIM_TURN["lmg"] < Balance.AIM_TURN["rifle"], "sniper and LMG swing slowly")
	check(Balance.part_role("gl", "ring") == "blast" and Balance.part_role("rifle", "silencer") == "silencer", "grenade pistol 3rd part is the fuse")
	check(Balance.part_name("flame", "ring") == "분사관" and Balance.part_name("pistol", "ring") == "조준경", "part names per gun")
	var st := _new_state()
	st.equip["silencer"] = 10
	st.equip["ring"] = 10
	st.weapon = "flame"
	check(st.weapon_range() > float(Balance.WEAPONS["flame"]["range"]) and st.aim_mult() == float(st.suit_info()["aim"]), "flame nozzle part adds reach, not aim")
	st.weapon = "gl"
	check(st.blast_mult() > 1.09, "fuse part widens the blast")
	st.weapon = "rifle"
	check(st.blast_mult() == 1.0, "other guns keep the usual parts")


func _test_magazine() -> void:
	for g in Balance.WEAPONS:
		check(Balance.MAGAZINE.has(g), "%s has a magazine" % g)
		if Balance.WEAPONS[g].has("shot"):
			# Bolt / single-shot guns: one round's damage is given outright.
			check(Balance.mag_size(g, 0) >= 1 and Balance.reload_time(g) > 0.5 and Balance.shot_mult(g) > 0.0, "%s: magazine, reload and round damage" % g)
			continue
		check(Balance.mag_size(g, 0) >= 6 and Balance.reload_time(g) > 0.5, "%s: real magazine and reload" % g)
		check(Balance.mag_size(g, 90) > Balance.mag_size(g, 0), "%s: extended magazine part holds more" % g)
		check(Balance.mag_comp(g) > 1.0 and Balance.mag_comp(g) < 1.35, "%s: reload downtime made up in damage" % g)


func _test_gun_grades() -> void:
	var st := _new_state()
	check(st.items.size() == 1 and st.worn_item("gun")["type"] == "pistol", "start with an F pistol")
	check(st.worn_item("gun")["opts"].size() == Balance.OPT_LINES[0], "F has one option line")
	st.gold = 1e12
	var gun_id := int(st.worn["gun"])
	var base: float = st.attack_power()
	check(not st.level_item(gun_id), "gun level needs scrap")
	st.scrap = 100000
	check(st.level_item(gun_id), "gun level up")
	check(st.attack_power() > base or st.opt("dmg") < 0.0, "gun level raises firepower")
	for i in 20:
		st.level_item(gun_id)
	check(st.worn_item("gun")["level"] == Balance.item_level_cap(0), "level stops at the grade cap")
	# Merge three F guns into an E gun that keeps the base's options.
	var a: Dictionary = st.new_item("gun", "pistol", 0)
	var b: Dictionary = st.new_item("helmet", "", 0)
	var c: Dictionary = st.new_item("gun", "pistol", 0)
	var d: Dictionary = st.new_item("gun", "pistol", 1)
	for it in [a, b, c, d]:
		st.items.append(it)
	var before: Array = st.worn_item("gun")["opts"].duplicate(true)
	check(not st.can_merge(gun_id, [int(a["id"]), int(b["id"])]), "gun and armor do not merge")
	check(not st.can_merge(gun_id, [int(a["id"]), int(d["id"])]), "different grades do not merge")
	check(not st.can_merge(gun_id, [int(a["id"]), gun_id]), "base is not its own material")
	check(st.can_merge(gun_id, [int(a["id"]), int(c["id"])]), "same grade merges")
	var out: Dictionary = st.merge(gun_id, [int(a["id"]), int(c["id"])])["item"]
	check(int(out["grade"]) == 1 and st.item_by_id(int(a["id"])).is_empty(), "merged to E, materials used")
	check(out["opts"].size() == Balance.OPT_LINES[1] and out["opts"][0][0] == before[0][0], "E keeps the option (F and E both 1 line)")
	check(int(out["level"]) == Balance.item_level_cap(0) and st.item_cap(out) == Balance.item_level_cap(1), "level kept, cap raised")
	var e: Dictionary = st.new_item("gun", "pistol", 1)
	var f: Dictionary = st.new_item("gun", "pistol", 1)
	var sm: Dictionary = st.new_item("gun", "smg", 1)
	st.items.append(e)
	st.items.append(f)
	st.items.append(sm)
	check(not st.can_merge(gun_id, [int(sm["id"]), int(d["id"])]), "a pistol and an smg do not merge")
	st.merge(gun_id, [int(e["id"]), int(d["id"])])
	st.items.erase(sm)
	check(st.worn_item("gun")["opts"].size() == Balance.OPT_LINES[2], "D adds a second option line")
	check(not st.salvage(gun_id), "worn gun cannot be scrapped")
	var s0: int = st.scrap
	check(st.salvage(int(f["id"])) and st.scrap > s0, "scrapping gives scrap")
	# Options feed the stats.
	var h: Dictionary = st.new_item("armor", "", 3)
	h["opts"] = [["hp", 3, 10.0], ["guard", 3, 6.0]]
	st.items.append(h)
	var hp0: float = st.max_hp()
	var dm0: float = st.damage_taken_mult(false)
	st.equip_item(int(h["id"]))
	check(st.equip["armor"] == 1 and st.max_hp() > hp0 * 1.09, "vest option raises health")
	check(st.damage_taken_mult(false) < dm0, "guard option cuts damage")
	# Boss drops an item; a full bag turns drops into scrap.
	var n: int = st.items.size()
	st.stage = 25
	st.boss_cleared()
	check(st.items.size() == n + 1, "boss drops an item")
	while st.items.size() < Balance.BAG_MAX:
		st.items.append(st.new_item("boots", "", 0))
	s0 = st.scrap
	check(not st.add_item(st.new_item("boots", "", 0)) and st.scrap > s0, "full bag scraps the drop")
	for it in st.items:
		st.note_gear(it)  # items appended by hand above skip the codex
	var b2 := _new_state()
	b2.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(b2.items.size() == st.items.size() and b2.worn["gun"] == st.worn["gun"] and b2.scrap == st.scrap, "items, worn and scrap saved")
	check(is_equal_approx(b2.max_hp(), st.max_hp()), "same health after load")
	# An old save's guns and armor levels become items.
	var old := _new_state()
	old.from_dict({"max_stage": 12, "stage": 12, "weapon": "smg", "guns": {"pistol": [0, 3], "smg": [1, 4], "rifle": [0, 0], "shotgun": [0, 0]},
		"equip": {"armor": 15, "helmet": 3}, "cores": 4})
	check(old.weapon == "smg" and old.worn_item("gun")["grade"] == 1 and old.worn_item("gun")["level"] == 14, "old gun becomes an item")
	check(old.equip["armor"] == 15 and old.armor_grade("armor") == 1 and old.scrap == 40, "old armor and cores carried over")
	check(Balance.drop_grade(1, false, 0.0) == 0 and Balance.drop_grade(61, true, 0.5) == 4 and Balance.drop_grade(61, true, 0.95) == 5, "drop grades follow the floor")
	check(Balance.drop_grade(61, false, 0.2) == 3 and Balance.drop_grade(61, false, 0.9) == 4, "mostly the floor grade or one below")
	var zd := _new_state()
	var n_items: int = zd.items.size()
	for i in 400:
		zd.zombie_drop(20)
	check(zd.items.size() == n_items, "zombies drop no items (only scrap)")
	check(Balance.vest_reduction(90) > Balance.vest_reduction(40), "vest keeps growing to SSS")
	check(Balance.equip_grade(1) == 0 and Balance.equip_grade(11) == 1 and Balance.equip_grade(90) == 8, "letter grade per 10 levels")
	st.free()
	b2.free()
	old.free()


## One-hand HUD: the fixed stick sits bottom right, and the skill fan
## around it stays on screen, clear of the stick's grab circle and of
## each other.
func _test_gun_parts() -> void:
	var st := _new_state()
	st.gold = 1e12
	st.scrap = 100000
	var p_id := int(st.worn["gun"])
	var r: Dictionary = st.new_item("gun", "rifle", 0)
	st.items.append(r)
	check(st.upgrade_equip("gloves") and st.upgrade_equip("gloves"), "part levels on the gun in hand")
	check(int(st.equip["gloves"]) == 2 and int(st.gun_parts(st.item_by_id(p_id))["gloves"]) == 2, "equip mirrors the worn gun's parts")
	check(int(st.gun_parts(r)["gloves"]) == 0, "other guns keep their own parts")
	st.equip_item(int(r["id"]))
	check(int(st.equip["gloves"]) == 1, "switching guns switches parts (90% carried)")
	check(st.upgrade_part(p_id, "silencer"), "a bag gun's part can be upgraded")
	check(int(st.equip["silencer"]) == 0 and int(st.gun_parts(st.item_by_id(p_id))["silencer"]) == 1, "bag upgrade leaves the gun in hand alone")
	# Merge keeps the best part levels of the three.
	var a: Dictionary = st.new_item("gun", "rifle", 0)
	var b: Dictionary = st.new_item("gun", "rifle", 0)
	a["parts"]["ring"] = 5
	b["parts"]["weapon"] = 3
	st.items.append(a)
	st.items.append(b)
	st.merge(int(r["id"]), [int(a["id"]), int(b["id"])])
	check(int(st.equip["ring"]) == 5 and int(st.equip["weapon"]) == 3, "merge keeps the best parts")
	# Salvage gives scrap back for parts.
	var s0 := int(st.scrap)
	var it: Dictionary = st.item_by_id(p_id)
	st.salvage(p_id)
	check(int(st.scrap) - s0 == Balance.salvage_scrap(int(it["grade"]), int(it["level"])) + 1, "salvage refunds part scrap")
	# Round trip, and an old save with shared parts gives them to every gun.
	var st2 := _new_state()
	st2.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(int(st2.equip["ring"]) == 5, "parts survive save")
	var d: Dictionary = JSON.parse_string(JSON.stringify(st.to_dict()))
	for raw in d["items"]:
		raw.erase("parts")
	d["equip"]["silencer"] = 7
	var st3 := _new_state()
	st3.from_dict(d)
	var all7 := true
	for g in st3.items:
		if g["kind"] == "gun" and int(st3.gun_parts(g)["silencer"]) != 7:
			all7 = false
	check(all7, "old shared parts go to every gun")
	st.free()
	st2.free()
	st3.free()


func _test_part_roles() -> void:
	var st := _new_state()
	st.gold = 1e12
	st.scrap = 1000000
	var gid := int(st.worn["gun"])
	var a0: float = st.attack_power()
	var m0 := Balance.mag_size("pistol", 0)
	var aim0: float = st.aim_mult()
	check(st.upgrade_part(gid, "gloves"), "magazine levels")
	check(is_equal_approx(st.attack_power(), a0), "magazine does not add damage")
	check(st.upgrade_part(gid, "weapon"), "barrel levels")
	check(st.attack_power() > a0 * 1.1, "barrel raises damage")
	check(Balance.reload_time("pistol", 10) < Balance.reload_time("pistol", 0) and Balance.mag_size("pistol", 10) > m0, "magazine: more rounds, quicker reload")
	check(st.upgrade_part(gid, "ring") and st.aim_mult() > aim0, "scope speeds up aiming")
	for i in 30:
		st.upgrade_part(gid, "silencer")
	check(int(st.gun_parts(st.item_by_id(gid))["silencer"]) == Balance.item_level_cap(0), "an F gun's parts stop at its level cap")
	st.free()


func _test_merge_all() -> void:
	var st := _new_state()
	st.auto_merge = false
	var pid := int(st.worn["gun"])
	# Two more F pistols and two F smgs, plus helmet+vest+boots F.
	var p2: Dictionary = st.new_item("gun", "pistol", 0)
	var p3: Dictionary = st.new_item("gun", "pistol", 0, 6)
	var s1: Dictionary = st.new_item("gun", "smg", 0)
	var s2: Dictionary = st.new_item("gun", "smg", 0)
	st.items.append_array([p2, p3, s1, s2])
	for k in ["helmet", "armor", "boots"]:
		st.items.append(st.new_item(k, "", 0))
	check(st.merge_sets() == 1, "one set: the pistols (smg x2, mixed armor do not count)")
	var sc0 := int(st.scrap)
	var res: Array = st.merge_all()
	check(res.size() == 1 and int(res[0]["item"]["id"]) == pid and int(res[0]["item"]["grade"]) == 1, "worn pistol is the base and goes to E")
	check(int(st.worn["gun"]) == pid, "worn gun stays worn")
	check(int(res[0]["refund"]) == st.level_refund(p3) and int(st.scrap) - sc0 == int(res[0]["refund"]) and int(res[0]["refund"]) > 0, "material levels come back as scrap")
	check(st.merge_sets() == 0, "nothing left to merge")
	# Chain: six F rifles + an E rifle become one D rifle line.
	for i in 6:
		st.items.append(st.new_item("gun", "rifle", 0))
	st.items.append(st.new_item("gun", "rifle", 1))
	var n0: int = st.items.size()
	res = st.merge_all()
	check(res.size() == 1 and int(res[0]["from"]) == 0 and int(res[0]["item"]["grade"]) == 2, "F x6 + E chain into one D: " + str(res.size()))
	check(st.items.size() == n0 - 6, "six rifles used")
	check(bool(res[0]["equipped"]) and int(st.worn["gun"]) == int(res[0]["item"]["id"]), "a stronger result is put on")
	# Auto merge on drop.
	st.auto_merge = true
	var got := []
	st.auto_merged.connect(func(r: Array) -> void: got.append_array(r))
	st.add_item(st.new_item("boots", "", 0))
	st.add_item(st.new_item("boots", "", 0))
	check(got.size() == 1 and str(got[0]["item"]["kind"]) == "boots" and int(got[0]["item"]["grade"]) == 1, "auto merge fires when the third boots drop")
	var st2 := _new_state()
	st.auto_merge = false
	st2.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(not st2.auto_merge, "auto merge switch is saved")
	st.free()
	st2.free()


func _test_record() -> void:
	var st := _new_state()
	var atk0: float = st.attack_power()
	check(st.found_zombies() == 0 and st.codex_atk_bonus() == 0.0, "codex starts empty")
	st.record_kill("walker")
	check(st.found_zombies() == 1 and Balance.codex_stars("walker", 1) == 1, "first kill finds the kind")
	check(st.attack_power() > atk0, "codex stars raise firepower")
	for i in 49:
		st.record_kill("walker")
	check(Balance.codex_stars("walker", st.codex_kills("walker")) == 2, "50 kills = second star")
	st.record_kill("boss_tank")
	check(st.count("bosses") == 1 and st.count("kills") == 50, "boss and zombie kills counted apart")
	# Gear entries keep the best grade, even after the item is gone.
	var hp0: float = st.max_hp()
	var it: Dictionary = st.new_item("gun", "smg", 3)
	st.add_item(it)
	check(int(st.record["gear"]["gun:smg"]) == 3 and st.max_hp() > hp0, "found gear grade raises health")
	st.salvage(int(it["id"]))
	check(int(st.record["gear"]["gun:smg"]) == 3, "codex keeps gear after salvage")
	# Achievements: tiers pay scrap once.
	var a: Dictionary = Balance.ACHIEVEMENTS[0]
	for i in 50:
		st.record_kill("runner")
	check(st.achievement_ready(a) == 1, "100 kills reaches the first tier")
	var s0: int = st.scrap
	check(st.claim_achievement("kills") == int(a["scrap"][0]) and st.scrap == s0 + int(a["scrap"][0]), "claim pays scrap")
	check(st.achievement_ready(a) == 0 and st.claim_achievement("kills") == 0, "a tier pays once")
	# The record survives a save.
	var b := _new_state()
	b.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	check(b.codex_kills("runner") == 50 and b.achievement_claimed(a) == 1 and is_equal_approx(b.attack_power(), st.attack_power()), "record saved")
	st.free()
	b.free()


func _test_one_hand_layout() -> void:
	var c := UiKit.STICK_CENTER
	var r := UiKit.SKILL_D / 2.0
	check(c.x > 360.0 and c.y > 1000.0, "stick is in the bottom right")
	check(c.x + UiKit.STICK_BASE <= 720.0 and c.y + UiKit.STICK_BASE <= 1280.0, "stick fits on screen")
	var ok := true
	for n in [4, 5]:
		ok = ok and _fan_ok(UiKit.skill_fan(n), c, r)
	check(ok, "skill fan (4 or 5) clears the stick and stays on screen")


func _fan_ok(spots: Array, c: Vector2, r: float) -> bool:
	var ok := true
	for i in spots.size():
		var p: Vector2 = spots[i]
		if p.distance_to(c) - r < UiKit.STICK_GRAB or p.x < r or p.y + r > 1280.0:
			ok = false
		for j in i:
			if p.distance_to(spots[j]) < UiKit.SKILL_D:
				ok = false
	return ok


func _test_curve_shape() -> void:
	check(Balance.wave_size(Balance.WAVE_FROM - 1) == 0 and Balance.wave_size(1) == 0, "no zombie waves on the first floors")
	check(Balance.wave_size(Balance.WAVE_FROM) > Balance.wake_pack(Balance.WAVE_FROM) and Balance.wave_size(Balance.WAVE_TO) <= Balance.WAVE_MAX, "waves are bigger than a wake pack, capped")
	check(Balance.wave_size(Balance.WAVE_TO + 1) == 0, "waves stop after WAVE_TO")
	check(Balance.early_hump(1) == 0.0 and Balance.early_hump(Balance.EARLY_HUMP_FROM) == 0.0 and Balance.early_hump(Balance.EARLY_HUMP_TO) == 0.0 and Balance.early_hump(Balance.EARLY_HUMP_FROM + 1) > 0.0, "고비 구간 only inside its floors")
	check(Balance.early_hump(22) > Balance.early_hump(10) and Balance.early_hump(22) <= Balance.EARLY_HUMP, "고비 구간 peaks in the middle")
	check(Balance.late_ease(Balance.LATE_EASE_FROM) == 1.0 and Balance.late_ease(Balance.LATE_EASE_FROM + 1) < 1.0, "late ease starts after LATE_EASE_FROM")
	check(absf(Balance.late_ease(Balance.FINAL_STAGE) - pow(0.95, 20)) < 0.005, "late ease leaves stage 100 where it was")
	check(Balance.late_ease(110) > Balance.late_ease(Balance.FINAL_STAGE) and Balance.late_ease(150) == 1.0, "late ease winds back after the ending")
	check(Balance.weapon_pick_mult("gl") < Balance.weapon_pick_mult("sniper") * Balance.COUNTER_MULT and is_equal_approx(Balance.weapon_pick_mult("pistol"), Balance.weapon_dps_mult("pistol")), "a counter sniper out-rates the grenade launcher in gun picks")
	check(Balance.monster_hp(Balance.FINAL_STAGE + 1) > Balance.monster_hp(Balance.FINAL_STAGE), "enemies still grow past the ending")


func _test_rebirth() -> void:
	check(Balance.rebirth_points(59) == 0, "no points before stage 60")
	check(Balance.rebirth_points(60) == 36 and Balance.rebirth_points(100) == 100, "points (stage/10)^2")
	check(Balance.rebirth_cost("atk", 0) == 1 and Balance.rebirth_cost("atk", 10) == 2, "pct cost 1 then 2")
	check(Balance.rebirth_cost("keep", 0) == 15 and Balance.rebirth_cost("keep", 1) == 30, "keep cost")
	check(is_equal_approx(Balance.boss_hp(Balance.FINAL_STAGE) / Balance.boss_hp(99), 1.13 * (1.0 + 99 / 20.0) / (1.0 + 98 / 20.0) * 1.02 * Balance.LATE_EASE * Balance.FINAL_BOSS_HP), "final boss x2")
	check(Balance.monster_hp(50) < Balance.boss_hp(50) / Balance.BOSS_HP_MULT, "mobs grow slower than bosses")
	var st = _new_state()
	st.max_stage = 50
	check(not st.can_rebirth(), "no rebirth at 50")
	st.stage = 100
	st.max_stage = 100
	st.level = 70
	st.gold = 1.0e9
	st.scrap = 500
	st.defenses = {"wall": 9, "turret": 5, "mine": 5, "wire": 5}
	var gun = st.new_item("gun", "rifle", 7, 75)
	gun["parts"]["weapon"] = 40
	st.items.append(gun)
	st.equip_item(int(gun["id"]))
	# SSS merge needs the ending.
	var a = st.new_item("gun", "smg", 7)
	var b = st.new_item("gun", "smg", 7)
	var c = st.new_item("gun", "smg", 7)
	st.items.append_array([a, b, c])
	check(not st.can_merge(int(a["id"]), [int(b["id"]), int(c["id"])]), "no SSS before the ending")
	st.rebirth["ending"] = true
	check(st.can_merge(int(a["id"]), [int(b["id"]), int(c["id"])]), "SSS after the ending")
	st.rebirth["points"] = 20
	check(st.buy_rebirth("keep"), "buy keep")
	check(int(st.rebirth["points"]) == 5, "keep cost paid")
	check(st.buy_rebirth("camp") and st.buy_rebirth("cd"), "buy camp and cd")
	check(is_equal_approx(st.skill_cd_mult(), 0.98), "cd -2%")
	var atk0: float = st.attack_power()
	st.rebirth["shop"]["atk"] = 3
	check(is_equal_approx(st.attack_power() / atk0, 1.3), "atk +30%")
	var xp0: float = st.xp
	st.level = 70
	st.rebirth["shop"]["gold"] = 2
	var g0: float = st.gold
	st.add_rewards(0.0, 100.0)
	check(is_equal_approx(st.gold - g0, 120.0), "gold +20%")
	check(st.do_rebirth(), "rebirth at 100")
	check(int(st.rebirth["points"]) == 3 + 100, "points added: %d" % int(st.rebirth["points"]))
	check(st.stage == 1 and st.max_stage == 1 and st.level == 1 and st.gold == 0.0 and st.scrap == 0, "run reset")
	check(int(st.rebirth["count"]) == 1 and int(st.rebirth["best"]) == 100 and st.rebirth["ending"], "rebirth record kept")
	check(st.defenses == {"wall": 2, "turret": 1, "mine": 1, "wire": 1}, "camp start levels")
	var kept = st.worn_item("gun")
	check(kept["type"] == "rifle" and int(kept["grade"]) == 7 and int(kept["level"]) == 1 and int(kept["parts"]["weapon"]) == 0, "kept gun: grade stays, level and parts reset")
	check(st.items.size() == 2, "start pistol + kept gun")
	check(st.rebirth_max("start") == 9, "start cap = half best: %d" % st.rebirth_max("start"))
	st.rebirth["shop"]["start"] = 2
	check(st.start_stage() == 11, "start +10")
	var d: Dictionary = st.to_dict()
	var st2 = _new_state()
	st2.from_dict(JSON.parse_string(JSON.stringify(d)))
	check(int(st2.rebirth["points"]) == 103 and st2.rebirth_level("keep") == 1 and st2.rebirth["ending"], "rebirth saved")
	st.free()
	st2.free()


## Six armor pieces, set types and their 2/4/6 bonuses; old saves keep
## their suit as the armor set.
func _test_armor_sets() -> void:
	var st := _new_state()
	st.max_stage = 30
	st._start_kit()
	check(st.worn.size() == 1 + Balance.ARMOR_PARTS.size() and Balance.ARMOR_PARTS.size() == 6, "six armor slots")
	var r: Dictionary = st.random_drop(30, false)
	if r["kind"] != "gun":
		check(Balance.SETS.has(str(r["type"])), "dropped armor has a set type")
	var hp0: float = st.max_hp()
	var rate0: float = st.fire_interval()
	var a0: float = st.attack_power()
	# Two assault pieces: faster fire only.
	for s in ["helmet", "shoulder"]:
		var it: Dictionary = st.new_item(s, "assault", 0)
		it["opts"] = []
		st.items.append(it)
		st.equip_item(int(it["id"]))
	check(st.set_step("assault") == 1 and st.fire_interval() < rate0 and is_equal_approx(st.attack_power(), a0), "assault 2: rate, not damage")
	for s in ["armor", "hands"]:
		var it: Dictionary = st.new_item(s, "assault", 0)
		it["opts"] = []
		st.items.append(it)
		st.equip_item(int(it["id"]))
	check(st.set_step("assault") == 2 and st.attack_power() > a0 * 1.09 and not st.set_rush(), "assault 4: damage")
	for s in ["knee", "boots"]:
		var it: Dictionary = st.new_item(s, "assault", 0)
		it["opts"] = []
		st.items.append(it)
		st.equip_item(int(it["id"]))
	check(st.set_rush() and st.suit == "assault", "assault 6: rush on kills")
	# Swap to six heavy pieces: guard, health, louder steps, last stand.
	for s in Balance.ARMOR_PARTS:
		var it: Dictionary = st.new_item(s, "heavy", 0)
		it["opts"] = []
		st.items.append(it)
		st.equip_item(int(it["id"]))
	check(st.suit == "heavy" and st.set_step("assault") == 0, "heavy worn most sets the look")
	check(st.max_hp() > hp0 * 1.19 and float(st.suit_info()["noise"]) > 1.29, "heavy: health up, footsteps louder")
	st.hero_hp_frac = 1.0
	var full: float = st.damage_taken_mult(false)
	st.hero_hp_frac = 0.4
	check(st.damage_taken_mult(false) < full * 0.76, "heavy 6: less damage when low")
	# Scout 2+2+2 mix: each set its first step.
	var mix := {"helmet": "scout", "shoulder": "scout", "armor": "heavy", "hands": "heavy", "knee": "assault", "boots": "assault"}
	for s in mix:
		var it: Dictionary = st.new_item(s, mix[s], 0)
		it["opts"] = []
		st.items.append(it)
		st.equip_item(int(it["id"]))
	check(st.set_step("scout") == 1 and st.set_step("heavy") == 1 and st.set_step("assault") == 1, "2+2+2 mix")
	check(is_equal_approx(st.set_ambush_mult(), 1.0) and float(st.suit_info()["aim"]) == 1.0, "scout 2 only: no aim/ambush yet")
	# Old save: armor without a type takes the saved suit.
	var old := _new_state()
	old.from_dict({"version": 2, "max_stage": 20, "suit": "scout", "items": [{"id": 1, "kind": "gun", "type": "pistol", "grade": 0, "level": 1},
		{"id": 2, "kind": "helmet", "type": "", "grade": 1, "level": 3}], "worn": {"gun": 1, "helmet": 2}})
	check(str(old.worn_item("helmet")["type"]) == "scout" and old.set_pieces["scout"] == 1, "old suit becomes the armor set")
	# Merge ignores set type (same piece, same grade); base keeps its set.
	var b2: Dictionary = st.new_item("knee", "scout", 0)
	var m1: Dictionary = st.new_item("knee", "heavy", 0)
	var m2: Dictionary = st.new_item("knee", "assault", 0)
	for it in [b2, m1, m2]:
		st.items.append(it)
	check(st.can_merge(int(b2["id"]), [int(m1["id"]), int(m2["id"])]), "knees of any set merge")
	st.merge(int(b2["id"]), [int(m1["id"]), int(m2["id"])])
	check(str(b2["type"]) == "scout" and int(b2["grade"]) == 1, "merged knee keeps its set")
	st.free()
	old.free()


## Guide steps, feature unlocks, daily missions and attendance (autoloads).
func _test_retention() -> void:
	var gs: Node = root.get_node("GameState")
	var guide: Node = root.get_node("Guide")
	var daily: Node = root.get_node("Daily")
	guide.reset()
	check(not guide.is_open("bag") and not guide.is_open("char"), "guide: menus start locked")
	check(guide.text() == "스틱을 밀어 움직이기", "guide: first step is moving")
	check(not guide.is_ready() and guide.claim() == "", "guide: not ready before moving")
	guide.note_moved()
	var gold0: float = gs.gold
	check(guide.is_ready() and guide.claim() != "" and gs.gold > gold0, "guide: move step pays gold")
	for i in 10:
		gs.record_kill("walker")
	check(guide.is_ready(), "guide: 10 kills done")
	guide.claim()
	check(guide.is_open("char"), "guide: kills step opens 캐릭터")
	# Walk every scripted step with its goal faked.
	var guard := 0
	while not guide.done() and guard < 40:
		guard += 1
		var s: Dictionary = guide.current()
		match str(s["check"]):
			"stat":
				gs.stats["atk"] = int(gs.stats["atk"]) + 1
			"bosses":
				gs.record_kill("boss_tank")
			"upgrades":
				gs.bump("upgrades")
			"stage":
				gs.max_stage = maxi(gs.max_stage, int(s["goal"]))
			"attend":
				daily.claim_attend()
			"camp":
				gs.defenses["wall"] = int(gs.defenses["wall"]) + 1
			"mission":
				daily.claimed.append("kills")
		guide.claim()
	check(guide.done(), "guide: all scripted steps can be finished (%d)" % guide.step)
	for f in guide.FEATURES:
		check(guide.is_open(f), "guide: %s open after the script" % f)
	check(int(guide.current()["goal"]) > gs.max_stage, "guide: endless stage goal ahead of the best stage")
	# Daily missions: points, chests, reset per day.
	daily.day = ""
	daily._roll_day()
	check(daily.points() == 0 and daily.missions_ready() == 0, "daily: fresh day empty")
	for i in 200:
		gs.record_kill("walker")
	check(daily.mission_done(daily.MISSIONS[0]), "daily: 200 kills counted from the day's start")
	check(daily.claim_mission("kills") != "" and daily.points() == 20, "daily: mission pays 20 points")
	check(daily.claim_mission("kills") == "", "daily: no double claim")
	daily.claimed.append("bosses")
	check(daily.chest_ready(0) and daily.claim_chest(0) != "" and not daily.chest_ready(0), "daily: 40-point chest once")
	# Attendance: one claim a day, a missed day does not reset the loop.
	daily.att_count = 3
	daily.att_last = "2000-01-01"
	check(daily.attend_ready() and daily.attend_index() == 3, "attend: day 4 next after a gap")
	gs.auto_merge = false  # a gear box that completes a merge set would shrink the bag
	var n0: int = gs.items.size()
	daily.att_count = 2
	daily.claim_attend()
	check(gs.items.size() == n0 + 1 or n0 >= Balance.BAG_MAX, "attend: day 3 gives a gear box")
	gs.auto_merge = true
	check(not daily.attend_ready() and daily.claim_attend() == "", "attend: once a day")
	daily.reset()
	guide.reset()


func _test_gun_carry() -> void:
	var st := _new_state()
	var old: Dictionary = st.worn_item("gun")
	old["grade"] = 3
	old["level"] = 30
	old["parts"] = {"weapon": 30, "gloves": 20, "ring": 10, "silencer": 0}
	var nw: Dictionary = st.new_item("gun", "sniper", 2)
	st.items.append(nw)
	var c: Dictionary = st.carried(nw)
	check(int(c["level"]) == 27 and int(nw["level"]) == 1, "a gun shows 90% of the level of the gun in hand")
	check(int(c["parts"]["weapon"]) == mini(27, st.part_cap(nw)) and int(c["parts"]["silencer"]) == 0, "parts carry 90% too, up to its cap")
	st.equip_item(int(nw["id"]))
	check(int(nw["level"]) == 27 and int(old["level"]) == 30, "taking it in hand keeps the old gun as it was")
	# Carried levels are free: breaking the gun down pays only what was paid.
	st.equip_item(int(old["id"]))
	var plain: Dictionary = st.new_item("gun", "sniper", 2)
	st.items.append(plain)
	st.scrap = 0
	st.salvage(int(plain["id"]))
	var base_scrap: int = st.scrap
	st.scrap = 0
	st.salvage(int(nw["id"]))
	check(st.scrap == base_scrap, "salvaging a gun only held once pays no carried levels")
	var ids := []
	for i in 3:
		var m: Dictionary = st.new_item("gun", "rifle", 2)
		st.items.append(m)
		ids.append(int(m["id"]))
		st.equip_item(int(m["id"]))
		st.equip_item(int(old["id"]))
	var r: Dictionary = st.merge(ids[0], [ids[1], ids[2]])
	check(int(r.get("refund", -1)) == 0, "merging guns held once refunds no carried levels")
	var keep: Dictionary = st.item_by_id(ids[0])
	keep["level"] = int(keep["level"]) + 2
	check(st.level_refund(keep) == Balance.item_scrap(int(keep["level"]) - 2) + Balance.item_scrap(int(keep["level"]) - 1), "levels bought after the carry still refund")
	st.max_stage = Balance.FINAL_STAGE
	var reborn: bool = st.do_rebirth()
	var leftover := false
	for it in st.items:
		leftover = leftover or it.has("free_lv") or it.has("free_scrap") or it.has("free_parts")
	check(reborn and not leftover, "rebirth clears the free carry marks with the levels")
	st.free()


class FakeZ:
	var kind := "walker"
	var is_boss := false
	func _init(k: String, b := false) -> void:
		kind = k
		is_boss = b


func _test_floor_counter() -> void:
	var st := _new_state()
	var p: Dictionary = st.worn_item("gun")
	p["level"] = 10
	var smg: Dictionary = st.new_item("gun", "smg", int(p["grade"]))
	st.items.append(smg)
	var zs := [FakeZ.new("walker"), FakeZ.new("runner"), FakeZ.new("runner"), FakeZ.new("crawler"), FakeZ.new("brute", true)]
	st.set_floor_zombies(zs, false)
	check(st.floor_kind == "runner" and st.floor_counter == "smg", "the floor's main kind names its counter gun")
	st.set_floor_zombies([FakeZ.new("runner"), FakeZ.new("runner"), FakeZ.new("runner"), FakeZ.new("brute"), FakeZ.new("brute")], false)
	check(st.floor_kind == "brute", "a rare kind stands out over a common one")
	st.set_floor_zombies(zs, false)
	check(st.weapon == "pistol", "no swap outside idle mode")
	st.set_floor_zombies(zs, true)
	check(st.weapon == "smg" and is_equal_approx(st.counter_mult(false), Balance.COUNTER_MULT) and st.counter_mult(true) == 1.0, "idle takes the counter gun; bonus not on the boss")
	st.set_floor_zombies([FakeZ.new("walker")], false)
	check(st.floor_counter == "" and st.counter_mult(false) == 1.0, "walker floors have no counter")
	st.set_floor_zombies([FakeZ.new("brute")], false)
	check(st.floor_counter == "", "no counter when no counter gun is owned")
	# 이드 12-26: an automatic swap never takes a lower grade gun.
	var hi := _new_state()
	var hp: Dictionary = hi.worn_item("gun")
	hp["grade"] = 5
	hp["level"] = 40
	var low: Dictionary = hi.new_item("gun", "smg", 2)
	hi.items.append(low)
	hi.set_floor_zombies(zs, true)
	check(hi.weapon == "pistol", "idle counter swap keeps a higher grade gun in hand")
	var low2: Dictionary = hi.new_item("gun", "rifle", 1, 30)
	hi.items.append(low2)
	check(not hi._wear_if_better(low2) and hi.weapon == "pistol", "a lower grade pickup is not worn by itself")
	hi.equip_item(int(low["id"]))
	check(hi.weapon == "smg", "the player can still hold a lower grade gun")
	hi.free()
	st.free()


func _test_stakes() -> void:
	check(not Balance.pack_active(10) and Balance.pack_active(11), "backpack opens with chapter 2")
	check(Balance.is_cross_stage(13) and Balance.is_cross_stage(17) and not Balance.is_cross_stage(15), "crossroads at x-3 and x-7")
	check(Balance.is_siege_stage(20) and not Balance.is_siege_stage(10) and not Balance.is_siege_stage(Balance.FINAL_STAGE), "siege on x-10 from chapter 2, not the final boss")
	check(Balance.to_safe_house(13) == 2 and Balance.to_safe_house(15) == 0, "floors to the safe house")
	var st := _new_state()
	st.stage = 12
	st.max_stage = 12
	var g0: float = st.gold
	st.add_rewards(0.0, 100.0, true)
	check(st.gold > g0 + 99.0 and float(st.pack["gold"]) == 0.0, "kill gold is paid at once, not into the backpack")
	st.loot_item(st.new_item("helmet", "", 2))
	st.loot_item(st.new_item("armor", "", 2))
	check((st.pack["items"] as Array).size() == 2, "floor gear waits in the backpack")
	var lost: Dictionary = st.lose_pack()
	check((lost["items"] as Array).size() == 1 and (st.pack["items"] as Array).size() == 1, "a fall loses half of the backpack gear")
	var n0: int = st.items.size()
	st.secure_pack()
	check(st.pack_empty() and st.items.size() == n0 + 1, "safe house moves the backpack gear into the bag")
	st.loot_item(st.new_item("boots", "", 1))
	var d: Dictionary = st.to_dict()
	var st2 := _new_state()
	st2.from_dict(d)
	check((st2.pack["items"] as Array).size() == 1, "backpack is saved")
	st.stage = 15
	st.boss_cleared()
	check(st.pack_empty() and st.stage == 16, "beating the x-5 boss secures the backpack")
	st.loot_item(st.new_item("boots", "", 1))
	st.boss_cleared()
	check(not st.pack_empty(), "other bosses keep it in the backpack")
	var low := _new_state()
	low.add_rewards(0.0, 10.0, true)
	check(low.pack_empty() and low.gold >= 10.0, "first chapter pays straight into the bag")
	st.free()
	st2.free()
	low.free()


## The cover only pulls zombies close to it (a far zombie in the same strip
## used to flip between two paths forever: idle soft-lock 2026-12-21).
func _test_cover_reach() -> void:
	check(Balance.cover_blocks(Vector2(10, -60), 30.0), "cover blocks a zombie right in front")
	check(not Balance.cover_blocks(Vector2(10, -1570), 30.0), "cover ignores a far zombie in its strip")
	check(not Balance.cover_blocks(Vector2(10, 40), 30.0), "cover ignores a zombie behind it")
	check(not Balance.cover_blocks(Vector2(60, -60), 30.0), "cover ignores a zombie beside it")


## A save killed half-way must never wipe progress (2026-12-26 출시 준비).
func _test_safe_save() -> void:
	var p := "user://test_safe.json"
	SafeFile.remove(p)
	check(SafeFile.read_json(p) == null, "no save -> nothing to read")
	check(SafeFile.write_json(p, {"v": 1}), "first save writes")
	check(SafeFile.write_json(p, {"v": 2}), "second save writes")
	check(int(SafeFile.read_json(p)["v"]) == 2, "reads the newest save")
	check(not FileAccess.file_exists(p + SafeFile.TMP), "no temp file left after a save")
	check(int(JSON.parse_string(FileAccess.get_file_as_string(p + SafeFile.BAK))["v"]) == 1, "previous save kept as backup")
	# App killed while writing the main file: half a file on disk.
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string("{\"v\": 3, \"ite")
	f.close()
	check(int(SafeFile.read_json(p)["v"]) == 1, "broken main file falls back to the backup")
	# Killed after the temp copy finished but before the swap.
	DirAccess.remove_absolute(p)
	var t := FileAccess.open(p + SafeFile.TMP, FileAccess.WRITE)
	t.store_string(JSON.stringify({"v": 4}))
	t.close()
	check(SafeFile.exists(p) and int(SafeFile.read_json(p)["v"]) == 4, "finished temp copy is used when the main file is gone")
	check(SafeFile.write_json(p, {"v": 5}) and int(SafeFile.read_json(p)["v"]) == 5, "saving again recovers cleanly")
	# An old-style save (plain file, no backup) still loads.
	SafeFile.remove(p)
	var o := FileAccess.open(p, FileAccess.WRITE)
	o.store_string(JSON.stringify({"v": 9}))
	o.close()
	check(int(SafeFile.read_json(p)["v"]) == 9, "old save file loads as before")
	SafeFile.remove(p)
	# Whole game state through the safe file.
	var a := _new_state()
	a.level = 11
	a.gold = 777.0
	check(SafeFile.write_json(p, a.to_dict()), "game state saves through SafeFile")
	var b := _new_state()
	b.from_dict(SafeFile.read_json(p))
	check(b.level == 11 and is_equal_approx(b.gold, 777.0), "game state loads back through SafeFile")
	SafeFile.remove(p)
	a.free()
	b.free()


## Moving the phone clock forward and back only borrows time.
func _test_game_clock() -> void:
	var t0 := 1_800_000_000
	GameClock.reset()
	GameClock.fake_system = t0
	check(GameClock.now() == t0, "clock follows the phone normally")
	GameClock.fake_system = t0 + 600
	check(GameClock.now() == t0 + 600, "clock moves forward with the phone")
	# Player sets the phone 12 h ahead, collects, then sets it back.
	GameClock.fake_system = t0 + 600 + 12 * 3600
	var ahead := GameClock.now()
	GameClock.fake_system = t0 + 700
	check(GameClock.now() == ahead, "clock never goes backwards")
	check(GameClock.debt() == ahead - (t0 + 700), "rollback shows as debt")
	# Real time passes: game time stays frozen until the debt is used up.
	GameClock.fake_system = t0 + 700 + 6 * 3600
	check(GameClock.now() == ahead, "no new time while the debt lasts")
	GameClock.fake_system = t0 + 600 + 12 * 3600 + 100
	check(GameClock.now() == t0 + 700 + 12 * 3600 and GameClock.debt() == 0, "time runs again once the debt is used up")
	# Offline reward: forward+back pays nothing more.
	GameClock.reset()
	GameClock.fake_system = t0
	var st := _new_state()
	st.stage = 20
	st.last_save_unix = GameClock.now()
	GameClock.fake_system = t0 + 12 * 3600
	st.check_offline()
	var paid: float = float(st.pending_offline.get("gold", 0.0))
	st.claim_offline(1.0)
	GameClock.fake_system = t0 + 60
	st.check_offline()
	check(paid > 0.0 and st.pending_offline.is_empty(), "rolled-back clock gives no offline reward")
	GameClock.fake_system = t0 + 6 * 3600
	st.check_offline()
	check(st.pending_offline.is_empty(), "the borrowed hours are not paid twice")
	# Honest phone with a wrong clock: held at most a day.
	GameClock.reset()
	GameClock.fake_system = t0 + 5 * 86400
	GameClock.now()
	GameClock.fake_system = t0
	check(GameClock.now() == t0 + GameClock.MAX_FREEZE, "a big rollback freezes the game at most a day")
	GameClock.fake_system = t0 + GameClock.MAX_FREEZE + 60
	check(GameClock.now() == t0 + GameClock.MAX_FREEZE + 60, "time runs again a day later")
	# Old save with a time ahead of the phone (moved before this fix).
	GameClock.reset()
	GameClock.fake_system = t0
	GameClock.note_seen(t0 + 3600)
	check(GameClock.now() == t0 + 3600 and GameClock.debt() == 3600, "old save time ahead of the phone becomes debt")
	# Daily dates use the game clock.
	GameClock.reset()
	GameClock.fake_system = t0
	var daily: Node = root.get_node("Daily")
	var d1: String = daily.today()
	GameClock.fake_system = t0 + 3 * 86400
	var d3: String = daily.today()
	GameClock.fake_system = t0 + 3 * 86400 - 20 * 3600
	check(d1 != d3 and daily.today() == d3, "daily date does not go back when the clock does")
	st.free()
	GameClock.fake_system = -1
	GameClock.reset()

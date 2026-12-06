class_name Battle
extends Node2D
## A dark apartment floor, searched room by room. The survivor sneaks
## from room to room with a flashlight; zombies shuffle around their own
## rooms until they hear the survivor (a slow walk is quiet, gunshots are
## loud) and then charge. When a fight starts the survivor sets up the
## gear bought with gold: a portable barricade toward the threat, barbed
## wire in front of it, the auto turret beside them and mines thrown
## ahead. Clearing every zombie on the floor brings out the floor's boss;
## beating it opens the next floor. If the survivor falls, the run drops
## back one stage.

signal boss_started
signal boss_updated(boss_ratio: float, hero_ratio: float, time_left: float)
signal boss_ended(cleared: bool)
signal hero_down
signal mine_exploded(at: Vector2)

## Draw bodies and props in 3D (BattleView3D); the 2D field keeps the
## logic and overlays (bars, numbers, tracers). Set before adding a Battle.
static var use_3d := false

const AREA_TOP := 110.0
const AREA_BOTTOM := 1280.0  # the battle runs to the bottom edge; the HUD floats over it
## The movement stick appears wherever the thumb lands in this band
## (below the top bars, above the bottom button row).
const STICK_TOP := AREA_TOP + 40.0
const STICK_BOTTOM := 1160.0
## A lurking zombie springs when the survivor comes this close.
const AMBUSH_RANGE := 150.0
## Sneaking speed (px/s) and how far that is heard; gunshots carry further.
const SNEAK_SPEED := 55.0
const STEP_NOISE := 95.0
const SHOT_NOISE := 230.0
## Through a wall, sound carries only this share of the distance.
const WALL_DAMPING := 0.5
const SIGHT_RANGE := 320.0
## Direct control: a full push on the stick runs, which is fast but loud.
const RUN_SPEED := 130.0
const RUN_NOISE_MULT := 2.5
const STICK_RADIUS := 70.0
const STICK_RUN_FROM := 0.6
## After letting go, idle mode takes over again after this long.
const MANUAL_TIMEOUT := 5.0
const FIGHT_COOLDOWN := 1.2


## The 3D view, when use_3d is on.
var view: BattleView3D
var hero: Hero
var wall: Wall
var wire: BarbedWire
var turret: Turret
var in_boss := false
var boss: Zombie = null
## Rooms the survivor has walked into on this floor.
var visited := {}

var _entities: Node2D
var _ground_fx: Node2D
var _fx_layer: Node2D
var _attack_timer := 0.0
## Defense skills: seconds until each can be cast again, and how long
## the timed ones (wire, turret) stay set up.
var skill_cd := {"wall": 0.0, "wire": 0.0, "turret": 0.0, "mine": 0.0}
var skill_left := {"wire": 0.0, "turret": 0.0}
signal skill_cast(key: String)
var _boss_delay := 0.0
var _boss_time := 0.0
var _hero_hp := 1.0
var _hero_hp_max := 1.0
var _shake := 0.0
var _target: Zombie = null
var _spawn_count := 0
var _route: Array[Vector2] = []
var _search_i := 0
var _fighting := false
var _calm := 0.0
var _threat_dir := Vector2.UP
var _reset_delay := 0.0
var _farming := false
## Top-left world pixel of the screen; the view follows the survivor.
var scroll := Vector2.ZERO
## World-space 2D layers (ground marks, entities, effects) move by -scroll.
var _world2d: Node2D
var _tour: Array[Vector2] = []
## Direct control: on while the player steers (or locked on with the button).
var manual := false
var manual_locked := false
var stick := Vector2.ZERO
var _stick_origin := Vector2.ZERO
var _touching := false
var _manual_idle := 0.0
var _stick_draw: Node2D
var _range_ring: Node2D
## True while the laser sight lies on the target (the gun may fire).
var aim_locked := false
## The zombie the gun is swinging toward this frame (null: none in sight).
var aim_subject: Zombie = null
var _rng := RandomNumberGenerator.new()
## The stage the current building was picked for.
var _map_stage := -1
var _wake_timer := 2.0
## Idle mode: a pack of the floor's zombies notices the survivor this often
## (Balance.WAKE_PACK at a time), so a few arrive together.
const WAKE_INTERVAL := 5.0


func _ready() -> void:
	_rng.randomize()
	_world2d = Node2D.new()
	add_child(_world2d)
	_ground_fx = Node2D.new()
	_world2d.add_child(_ground_fx)
	wire = BarbedWire.new()
	_world2d.add_child(wire)
	_range_ring = Node2D.new()
	_range_ring.draw.connect(_draw_range)
	# The range circle is no longer shown (이드: keep the field clean).
	_range_ring.visible = false
	_world2d.add_child(_range_ring)
	_entities = Node2D.new()
	_entities.y_sort_enabled = true
	_world2d.add_child(_entities)

	wall = Wall.new()
	_entities.add_child(wall)
	wall.broke.connect(_on_wall_broke)
	turret = Turret.new()
	_entities.add_child(turret)
	hero = Hero.new()
	hero.scale = Vector2.ONE * 1.25
	hero.position = FloorMap.START_SPOT
	_entities.add_child(hero)

	_fx_layer = Node2D.new()
	_world2d.add_child(_fx_layer)
	_stick_draw = Node2D.new()
	_stick_draw.draw.connect(_draw_stick)
	# Drawn over the bottom control bar, and not shaken with the field.
	_stick_draw.top_level = true
	_stick_draw.z_index = 10
	add_child(_stick_draw)

	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	_sync_defenses()
	wall.refill()
	GameState.changed.connect(_sync_defenses)
	GameState.weapon_unlocked.connect(func(key: String) -> void:
		DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 380)), "새 무기 획득: " + str(Balance.WEAPONS[key]["name"]) + ("" if GameState.weapon == key else " (가방에서 장착)"), Color("ff5a60"), true))
	_pack_gear()
	# Debug: "-- stage N" starts on that stage (map size checks).
	var dargs := OS.get_cmdline_user_args()
	if "stage" in dargs:
		GameState.stage = int(dargs[dargs.find("stage") + 1])
		GameState.max_stage = maxi(GameState.max_stage, GameState.stage)
	_new_floor()
	# Debug: "-- tour" walks the survivor through every room (screenshots).
	if "tour" in OS.get_cmdline_user_args():
		for i in range(2, FloorMap.ROOMS.size()) + [0]:
			_tour.append(FloorMap.random_spot(i, _rng))
		manual = true
		manual_locked = true
	if use_3d:
		view = BattleView3D.new(self)
		add_child(view)
		move_child(view, 0)
		add_child(view.overlay)
		move_child(view.overlay, 1)


func _sync_defenses() -> void:
	var new_max := GameState.max_hp()
	if not is_equal_approx(new_max, _hero_hp_max):
		_hero_hp = _hero_hp / _hero_hp_max * new_max
		_hero_hp_max = new_max
	wall.setup(int(GameState.defenses["wall"]), _hero_hp_max)
	wire.level = int(GameState.defenses["wire"])
	wire.queue_redraw()
	turret.level = int(GameState.defenses["turret"])


## Survivor damage per second, used to scale turret and wire (balance v2).
func _hero_dps() -> float:
	return GameState.hero_dps()


func _draw() -> void:
	if use_3d:
		return
	draw_rect(Rect2(0, AREA_TOP, 720, AREA_BOTTOM - AREA_TOP), Color("16161a"))
	for i in FloorMap.ROOMS.size():
		var r := FloorMap.ROOMS[i]
		draw_rect(r.grow(-3.0), Color("3a3a40") if visited.has(i) else Color("222226"))


# --- Floor -----------------------------------------------------------------

## A fresh floor: dark rooms, zombies placed in them, survivor at the door.
func _new_floor() -> void:
	for z in _zombies():
		z.retreat()
	for m in _mines():
		m.queue_free()
	# Each new stage is searched in a random building (never the one just
	# searched); searching the same stage again keeps it. Past stage 50
	# the run goes down basement floors: one building per chapter, a new
	# layout on every floor.
	var theme := FloorMap.current
	var stage := GameState.stage
	if theme < 0 or stage != _map_stage:
		var same_building := FloorMap.basement(stage) > 1 and _map_stage > 0 \
				and Balance.chapter(stage) == Balance.chapter(_map_stage) and FloorMap.basement(_map_stage) > 0
		if not same_building:
			theme = FloorMap.random_layout(_rng)
	_map_stage = stage
	var args := OS.get_cmdline_user_args()
	if "layout" in args:
		theme = int(args[args.find("layout") + 1])
	var new_map := FloorMap.use_map(theme, stage)
	if new_map and "hazard" in args:
		FloorMap.force_hazard(args[args.find("hazard") + 1], stage)
	if new_map and view:
		view.rebuild_floor()
	if new_map:
		_tour.clear()  # debug tour spots belong to the old building
	visited = {FloorMap.START: true}
	hero.position = FloorMap.START_SPOT
	# Debug: "-- hazard <id>" also starts the survivor next to one.
	if "hazard" in OS.get_cmdline_user_args():
		var zs: Array = FloorMap.FIRES if not FloorMap.FIRES.is_empty() else FloorMap.WATER
		if not zs.is_empty():
			var r: Rect2 = zs[0]
			hero.position = FloorMap._nearest_free(r.get_center() + Vector2(r.size.x / 2.0 + 70.0, 0))
	if _world2d:
		_follow(0.0, true)
	_search_i = 0
	_route.clear()
	_fighting = false
	_pack_gear()
	_threat_dir = Vector2.UP
	_wake_timer = 2.0
	if "tour" in OS.get_cmdline_user_args():
		_wake_timer = 9999.0
	_target = null
	var count := Balance.KILLS_PER_STAGE - GameState.kills_in_stage
	# Boss on hold: the floor is searched again for rewards (farming).
	_farming = count <= 0
	if _farming:
		count = Balance.KILLS_PER_STAGE
	var pool: Array[int] = []
	for room in FloorMap.ROOM_WEIGHTS.size():
		for k in FloorMap.ROOM_WEIGHTS[room]:
			pool.append(room)
	pool.shuffle()
	if new_map and _fx_layer:
		var hz := ""
		if FloorMap.HAZARD != "":
			hz = " · " + str(FloorMap.HAZARD_NAMES[FloorMap.HAZARD])
		DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 470)), FloorMap.NAME + hz + " 수색 시작", Color("ff8a6a") if hz != "" else Color("e8e8e8"), true)
	for i in count:
		var room: int = pool[i % pool.size()]
		var lurk := _rng.randf() < Balance.LURK_SHARE
		var z := _spawn_zombie(false, FloorMap.hiding_spot(room, _rng) if lurk else FloorMap.random_spot(room, _rng))
		z.home_room = room
		z.lurking = lurk or z.kind == "shadow"
	_kind_tip()
	queue_redraw()


## The first floor a new zombie kind appears on says how to answer it.
func _kind_tip() -> void:
	for key in Balance.ZOMBIE_KIND_ORDER:
		var k: Dictionary = Balance.ZOMBIE_KINDS[key]
		if k.has("tip") and int(k["from"]) > 0 and GameState.stage == int(k["from"]):
			DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 420)), "%s 등장 · %s" % [k["name"], k["tip"]], Color("ff8a8e"), true)
	# Zone specials: told once per run, the first floor they show up on.
	for z in _zombies():
		if Balance.THEME_SPECIAL.values().has(z.kind) and not _told_kinds.has(z.kind):
			_told_kinds[z.kind] = true
			var k: Dictionary = Balance.ZOMBIE_KINDS[z.kind]
			DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 420)), "%s 등장 · %s" % [k["name"], k["tip"]], Color("ff8a8e"), true)
			return


var _told_kinds := {}


## A screen point (for announcements) in world pixels.
func _scr(p: Vector2) -> Vector2:
	return p + scroll


## Keep the survivor a little below the middle of the battle area.
func _follow(delta: float, snap := false) -> void:
	var want := hero.position - Vector2(360, 640)
	want.x = clampf(want.x, -20.0, FloorMap.SIZE.x - 700.0)
	want.y = clampf(want.y, -AREA_TOP - 20.0, FloorMap.SIZE.y - AREA_BOTTOM + 20.0)
	scroll = want if snap else scroll.lerp(want, minf(delta * 4.0, 1.0))
	_world2d.position = -scroll


func _process(delta: float) -> void:
	_update_shake(delta)
	_follow(delta)
	_range_ring.queue_redraw()
	if in_boss:
		_process_boss(delta)
	_process_floor(delta)
	_process_zombies(delta)
	_process_wire(delta)
	_process_hazards(delta)
	_process_turret(delta)
	_process_mines(delta)
	_process_skills(delta)
	_process_hero(delta)


func _wake_zombies(delta: float) -> void:
	if manual or in_boss:
		return
	var sleeping: Array[Zombie] = []
	var awake := 0
	for z in _zombies():
		if z.is_alert():
			awake += 1
		else:
			sleeping.append(z)
	if sleeping.is_empty():
		return
	# Sooner when nothing is coming.
	_wake_timer -= delta * (2.0 if awake == 0 else 1.0)
	if _wake_timer <= 0.0:
		_wake_timer = WAKE_INTERVAL * _rng.randf_range(0.8, 1.2)
		sleeping.shuffle()
		for i in mini(Balance.wake_pack(GameState.stage), sleeping.size()):
			_alert(sleeping[i])


func _process_floor(delta: float) -> void:
	_wake_zombies(delta)
	if _boss_delay > 0.0:
		_boss_delay -= delta
		if _boss_delay <= 0.0:
			_start_boss()
		return
	if _farming and GameState.auto_boss and not in_boss:
		# "보스 도전" pressed while farming: the boss comes now.
		_farming = false
		for z in _zombies():
			if not z.is_alert():
				z.retreat()
	if in_boss or not _zombies().is_empty():
		return
	if _reset_delay > 0.0:
		_reset_delay -= delta
		if _reset_delay <= 0.0:
			_new_floor()
		return
	if GameState.boss_ready() and GameState.auto_boss:
		_boss_delay = 0.8
		DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 300)), "보스 좀비 등장!", Color("ff6b70"), true)
	elif not GameState.boss_ready() or not GameState.auto_boss:
		# Floor searched (or the boss is on hold): search it again.
		DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 330)), "다음 수색", Color("e8e8e8"), true)
		_reset_delay = 1.5


# --- Zombies ---------------------------------------------------------------

## Every zombie on the field, including dying or leaving ones.
func all_zombies() -> Array[Zombie]:
	var out: Array[Zombie] = []
	for c in _entities.get_children():
		if c is Zombie:
			out.append(c)
	return out


func zombies() -> Array[Zombie]:
	return _zombies()


func mines() -> Array[Mine]:
	return _mines()


func _zombies() -> Array[Zombie]:
	var out: Array[Zombie] = []
	for c in _entities.get_children():
		if c is Zombie and c.alive:
			out.append(c)
	return out


## The zone theme at a floor point ("blackout", "flood", "fire" or "").
## The map side fills this in (FloorMap.hazard_at).
func _zone_theme(pos: Vector2) -> String:
	return debug_theme if debug_theme != "" else FloorMap.hazard_at(pos)


## Debug arg `theme=fire` etc.: every floor gets that theme's specials.
static var debug_theme := _arg_theme()


static func _arg_theme() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("theme="):
			return a.substr(6)
	return ""


func _spawn_zombie(as_boss: bool, at: Vector2) -> Zombie:
	var stage := GameState.stage
	var kind := ""
	if not as_boss:
		kind = Balance.zombie_kind_for(stage, _rng.randf(), _zone_theme(at))
	var hp := Balance.monster_hp(stage) * Balance.ZOMBIE_HP_MULT * float(Balance.ZOMBIE_KINDS.get(kind, {"hp": 1.0})["hp"])
	if as_boss:
		var bt := Balance.boss_type(stage)
		hp = Balance.boss_hp(stage) * float(bt["hp"])
		kind = bt["name"]
	var z := Zombie.new()
	_spawn_count += 1
	z.setup(hp, as_boss, _spawn_count, kind)
	z.position = at
	if as_boss:
		z.attack_interval = Balance.BOSS_ATTACK_INTERVAL
		z.home_room = FloorMap.room_of(at)
	z.attacked.connect(_on_zombie_attack.bind(z))
	_entities.add_child(z)
	if as_boss:
		z.alert()
	return z


## How far a sound made at `from` reaches a zombie at `to`.
func _heard(from: Vector2, to: Vector2, loudness: float) -> bool:
	var reach := loudness
	if FloorMap.room_of(from) != FloorMap.room_of(to):
		reach *= WALL_DAMPING
	return from.distance_to(to) <= reach


## Quieter with better boots (전투화).
func step_noise() -> float:
	return STEP_NOISE / (1.0 + 0.03 * int(GameState.equip["boots"])) * float(GameState.suit_info()["noise"])


func _process_zombies(_delta: float) -> void:
	var moving := hero.running
	for z in _zombies():
		z.target_hint = hero.position
		if not z.is_alert():
			if z.lurking and z.position.distance_to(hero.position) < AMBUSH_RANGE \
					and (FloorMap.room_of(z.position) == FloorMap.room_of(hero.position) or z.position.distance_to(hero.position) < 80.0):
				_alert(z)
			elif moving and _heard(hero.position, z.position, _footstep_noise()):
				_alert(z)
			else:
				continue
		# Charge: through the doors, up to the cover if it is in the way,
		# otherwise straight at the survivor.
		var dest := hero.position
		z.reach = 34.0 * (1.4 if z.is_boss else 1.0)
		if wall.blocks(z.position):
			dest = wall.front_point(z.position)
			z.reach = 8.0
		var way := FloorMap.path(z.position, dest)
		z.goal = way[0]
		if way.size() > 1:
			z.reach = 0.0
			if z.position.distance_to(way[0]) < 6.0:
				z.goal = way[1]


func _alert(z: Zombie) -> void:
	if z.is_alert():
		return
	var ambush := z.lurking
	z.alert()
	if ambush:
		DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -60), "크아악!", Color("ff3a40"), true)
		if z.position.distance_to(hero.position) < 400.0:
			_shake = maxf(_shake, 6.0)
	else:
		DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -50), "!", Color("ff3a40"), true)


func _on_zombie_attack(z: Zombie) -> void:
	if not z.alive:
		return
	var dmg := Balance.zombie_damage(GameState.stage) * Balance.ZOMBIE_DMG_MULT * float(Balance.ZOMBIE_KINDS[z.kind]["dmg"])
	if z.is_boss:
		dmg = Balance.boss_damage(GameState.stage) * float(Balance.boss_type(GameState.stage)["atk"])
	if wall.deployed and not wall.broken and z.position.distance_to(wall.front_point(z.position)) < 20.0:
		wall.take_damage(dmg * z.wall_mult)
		return
	if wall.deployed and not wall.broken:
		# Fighting from behind standing cover.
		dmg *= 1.0 - Balance.WALL_COVER_REDUCTION
	dmg *= GameState.damage_taken_mult(z.lunge > 0.0)
	_hero_hp -= dmg
	hero.hurt()
	_shake = maxf(_shake, 5.0)
	DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -60), Balance.format_num(dmg), Color("ff6b6b"))
	if _hero_hp <= 0.0:
		_on_hero_down()


func _on_wall_broke() -> void:
	DamagePopup.spawn(_fx_layer, wall.position + Vector2(0, -50), "방벽 붕괴!", Color("ffb4b4"), true)
	_shake = 10.0


# --- Gear ------------------------------------------------------------------

## Set the barricade up facing the threat. Wire, turret and mines are
## skills now: they come out when cast (see "Skills" below).
func _deploy_gear(dir: Vector2) -> void:
	_threat_dir = dir
	wall.position = hero.position + dir * 52.0
	wall.rotation = Vector2.UP.angle_to(dir)
	if not wall.deployed:
		wall.deployed = true
		wall.visible = true


func _pack_gear() -> void:
	wall.deployed = false
	wall.visible = false


# --- Skills ------------------------------------------------------------------

func skill_level(key: String) -> int:
	return int(GameState.defenses.get(key, 0))


## 0..1 of the cooldown still to run (1 = just cast), for the button.
func skill_cooldown_ratio(key: String) -> float:
	return clampf(skill_cd[key] / Balance.SKILL_COOLDOWN[key], 0.0, 1.0)


func skill_active(key: String) -> bool:
	return skill_left.get(key, 0.0) > 0.0


func can_cast(key: String) -> bool:
	return skill_level(key) > 0 and skill_cd[key] <= 0.0


## Tapped on its button, or cast by itself in idle mode.
func cast_skill(key: String) -> bool:
	if not can_cast(key):
		return false
	var dir := _threat_dir if _threat_dir != Vector2.ZERO else Vector2.UP
	var coming := _nearest_charger()
	if coming != null:
		dir = (coming.position - hero.position).normalized()
	match key:
		"wall":
			_deploy_gear(dir)
			wall.refill()
			DamagePopup.spawn(_fx_layer, wall.position + Vector2(0, -50), "방벽 복구", UiKit.WHITE, false)
		"wire":
			wire.deployed = true
			wire.visible = true
			wire.position = hero.position + dir * 120.0
			wire.rotation = Vector2.UP.angle_to(dir)
			skill_left["wire"] = Balance.SKILL_DURATION["wire"]
		"turret":
			turret.deployed = true
			turret.visible = true
			turret.position = hero.position + dir.rotated(-PI / 2.0) * 46.0 + dir * 8.0
			skill_left["turret"] = Balance.SKILL_DURATION["turret"]
		"mine":
			_lay_mines(dir, coming)
	skill_cd[key] = Balance.SKILL_COOLDOWN[key]
	skill_cast.emit(key)
	return true


func _process_skills(delta: float) -> void:
	for k in skill_cd:
		skill_cd[k] = maxf(skill_cd[k] - delta, 0.0)
	for k in skill_left:
		if skill_left[k] > 0.0:
			skill_left[k] -= delta
			if skill_left[k] <= 0.0:
				var g: Node2D = wire if k == "wire" else turret
				g.deployed = false
				g.visible = false
	if manual or not _fighting or _nearest_charger() == null:
		return
	# Idle mode casts by itself: timed gear and mines as soon as ready,
	# the barricade repair once it is broken or badly worn.
	for k in ["wire", "turret", "mine"]:
		if can_cast(k) and not skill_active(k):
			cast_skill(k)
	if can_cast("wall") and wall.deployed and (wall.broken or wall.hp < wall.max_hp * 0.35):
		cast_skill("wall")


func _process_wire(delta: float) -> void:
	for z in _zombies():
		if wire.covers(z.position):
			z.speed_mult = 1.0 - Balance.wire_slow(wire.level)
			if z.take_dot(_hero_dps() * Balance.wire_ratio(wire.level) * delta):
				wire.twang()
				_on_zombie_dead(z, z.is_boss)
		else:
			z.speed_mult = 1.0


## Zone themes: water slows, fire burns (see FloorMap hazards).
func _process_hazards(delta: float) -> void:
	if FloorMap.HAZARD == "":
		return
	for z in _zombies():
		z.speed_mult *= FloorMap.speed_at(z.position)
		if not FloorMap.FIRES.is_empty() and FloorMap.in_fire(z.position) and not Balance.zombie_fireproof(z.kind):
			if z.take_dot(z.max_hp * FloorMap.FIRE_ZOMBIE_DPS * delta):
				_on_zombie_dead(z, z.is_boss)
	if not FloorMap.FIRES.is_empty() and FloorMap.in_fire(hero.position):
		_hero_hp -= _hero_hp_max * FloorMap.FIRE_HERO_DPS * delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.6
			DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -70), "앗 뜨거!", Color("ff5a3a"), false)
		if _hero_hp <= 0.0:
			_on_hero_down()


var _burn_tick := 0.0


func _process_turret(delta: float) -> void:
	if turret.level <= 0 or not turret.deployed:
		return
	var z := _flank_threat()
	if z == null:
		return
	var aim := _aim_point(z)
	turret.turn_towards(aim, delta)
	turret.timer += delta
	if turret.timer >= Balance.TURRET_INTERVAL:
		turret.timer = 0.0
		turret.kick()
		var dmg := _hero_dps() * Balance.turret_ratio(turret.level) * Balance.TURRET_INTERVAL
		Bullet.fire(_fx_layer, view.turret_muzzle() if view else turret.muzzle(), aim, _on_bullet_hit.bind(z, dmg, false, false))


## The turret watches the flanks: a zombie well off the survivor's line of
## fire comes first, otherwise the nearest one in reach.
func _flank_threat() -> Zombie:
	var best: Zombie = null
	var best_score := INF
	for z in _zombies():
		if not _can_see(z, Balance.TURRET_RANGE):
			continue
		var d := z.position.distance_to(hero.position)
		var off := absf(_threat_dir.angle_to(z.position - hero.position))
		var score := d * (0.4 if off > 0.9 else 1.0)
		if z == _target:
			score *= 1.5
		if score < best_score:
			best_score = score
			best = z
	if best == null and in_boss and boss != null and boss.alive and _can_see(boss, Balance.TURRET_RANGE):
		best = boss
	return best


func _mines() -> Array[Mine]:
	var out: Array[Mine] = []
	for c in _ground_fx.get_children():
		if c is Mine:
			out.append(c)
	return out


## Thrown on the way the zombies are coming (or toward the threat).
func _lay_mines(dir: Vector2, coming: Zombie) -> void:
	var aim := hero.position + dir * 180.0
	if coming != null:
		var way := FloorMap.path(hero.position, coming.position)
		aim = way[0] if way.size() > 0 else coming.position
	var d := (aim - hero.position).normalized()
	var reach := clampf(hero.position.distance_to(aim), 110.0, 200.0)
	var old := _mines()
	for i in maxi(old.size() + Balance.MINE_PER_CAST - Balance.MINE_MAX_ACTIVE, 0):
		old[i].queue_free()
	for i in Balance.MINE_PER_CAST:
		var m := Mine.new()
		var side := (i - (Balance.MINE_PER_CAST - 1) / 2.0) * 0.32
		var p := hero.position + d.rotated(side) * (reach - absf(side) * 40.0)
		if not FloorMap.walkable(p):
			p = hero.position + d * reach * 0.6
		m.position = p
		_ground_fx.add_child(m)


func _process_mines(_delta: float) -> void:
	var lv := int(GameState.defenses["mine"])
	if lv <= 0:
		return
	var mines := _mines()
	for m in mines:
		if not m.armed:
			continue
		for z in _zombies():
			if z.is_alert() and z.position.distance_to(m.position) <= Mine.TRIGGER_RADIUS:
				_explode(m, GameState.attack_power() * Balance.mine_mult(lv))
				break


func _explode(m: Mine, dmg: float) -> void:
	var at := m.position
	m.queue_free()
	mine_exploded.emit(at)
	Explosion.spawn(_fx_layer, at, Balance.MINE_RADIUS)
	_shake = maxf(_shake, 9.0)
	DamagePopup.spawn(_fx_layer, at + Vector2(0, -60), "펑! " + Balance.format_num(dmg), Color("ffb347"), true)
	for z in _zombies():
		if z.position.distance_to(at) <= Balance.MINE_RADIUS:
			var was_boss := z.is_boss
			if z.take_hit(dmg):
				_on_zombie_dead(z, was_boss)
	if in_boss:
		_emit_boss_update()
	_noise(at, SHOT_NOISE * 1.3)


# --- Direct control ----------------------------------------------------------

## Touching the battle field takes over; letting go hands back to idle
## mode a few seconds later (unless direct control is locked on).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed and _stick_draw.visible and mb.position.y > STICK_TOP and mb.position.y < STICK_BOTTOM:
			# The stick is born under the thumb, wherever it lands.
			_touching = true
			_stick_origin = mb.position
			stick = Vector2.ZERO
			set_manual(true)
			get_viewport().set_input_as_handled()
		elif not mb.pressed and _touching:
			_touching = false
			stick = Vector2.ZERO
			_manual_idle = 0.0
		_stick_draw.queue_redraw()
	elif event is InputEventMouseMotion and _touching:
		var v := ((event as InputEventMouseMotion).position - _stick_origin) / STICK_RADIUS
		stick = v.limit_length(1.0)
		_stick_draw.queue_redraw()


func set_manual(on: bool) -> void:
	if on == manual:
		return
	manual = on
	_manual_idle = 0.0
	_route.clear()
	if on:
		_pack_gear()
		_fighting = false


## Hidden while a full-screen menu covers the battle.
func set_stick_visible(on: bool) -> void:
	_stick_draw.visible = on
	if not on and _touching:
		_touching = false
		stick = Vector2.ZERO


func toggle_manual_lock() -> void:
	manual_locked = not manual_locked
	set_manual(manual_locked)


## The gun's reach, faint on the floor around the survivor.
func _draw_range() -> void:
	var r := GameState.weapon_range()
	var c := hero.position
	var n := 48
	for i in n:
		if i % 2 == 1:
			continue
		var a := TAU * i / n
		_range_ring.draw_arc(c, r, a, a + TAU / n, 4, Color(0.88, 0.13, 0.16, 0.35), 2.0)


func _draw_stick() -> void:
	if not _touching:
		return
	var o := _stick_origin
	_stick_draw.draw_circle(o, STICK_RADIUS + 18.0, Color(1, 1, 1, 0.05))
	_stick_draw.draw_arc(o, STICK_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
	_stick_draw.draw_arc(o, STICK_RADIUS * STICK_RUN_FROM, 0.0, TAU, 40, Color(1, 1, 1, 0.12), 2.0)
	var run := stick.length() >= STICK_RUN_FROM
	_stick_draw.draw_circle(o + stick * STICK_RADIUS, 26.0, Color(0.88, 0.13, 0.16, 0.8) if run else Color(1, 1, 1, 0.55))


## Steer by the stick, sliding along walls. Returns true while moving.
func _move_manual(delta: float) -> bool:
	var amount := stick.length()
	if amount < 0.12:
		hero.running = false
		return false
	var run := amount >= STICK_RUN_FROM or not _tour.is_empty()
	var speed := RUN_SPEED if run else SNEAK_SPEED * clampf(amount / STICK_RUN_FROM, 0.4, 1.0)
	speed *= float(GameState.suit_info()["speed"]) * FloorMap.speed_at(hero.position)
	var step := stick.normalized() * speed * delta
	var p := hero.position
	if FloorMap.walkable(p + step):
		p += step
	elif FloorMap.walkable(p + Vector2(step.x, 0)):
		p.x += step.x
	elif FloorMap.walkable(p + Vector2(0, step.y)):
		p.y += step.y
	hero.position = p
	hero.running = true
	hero.in_cover = false
	_running = run
	return true


var _running := false


## How far the survivor's steps carry right now.
func _footstep_noise() -> float:
	return step_noise() * (RUN_NOISE_MULT if manual and _running else 1.0)


# --- Survivor --------------------------------------------------------------

## A loud sound: every zombie that hears it charges.
func _noise(at: Vector2, loudness: float) -> void:
	for z in _zombies():
		if _heard(at, z.position, loudness):
			_alert(z)


## Can the survivor see this zombie? Same room or close by, within range.
## A zombie hidden in a corner stays unseen until it springs.
func _can_see(z: Zombie, reach := -1.0) -> bool:
	var d := z.position.distance_to(hero.position)
	if reach < 0.0:
		reach = GameState.weapon_range() * FloorMap.reach_mult()
	if d > reach or z.lurking:
		return false
	if z.kind == "shadow" and d > Balance.SHADOW_REVEAL:
		return false
	if not FloorMap.line_clear(hero.position, z.position):
		return false
	if z.is_alert():
		return true
	return FloorMap.room_of(z.position) == FloorMap.room_of(hero.position) or d < 120.0


## Nearest zombie the gun (or the turret, with its own reach) can hit.
func _closest_threat(reach := -1.0) -> Zombie:
	if in_boss and boss != null and boss.alive and _can_see(boss, reach):
		return boss
	var best: Zombie = null
	var best_d := INF
	for z in _zombies():
		if not _can_see(z, reach):
			continue
		var d := z.position.distance_squared_to(hero.position)
		if z.is_alert():
			d *= 0.5
		if d < best_d:
			best_d = d
			best = z
	return best


## The closest zombie charging at the survivor, in range or not.
func _nearest_charger() -> Zombie:
	var best: Zombie = null
	var best_d := 520.0
	for z in _zombies():
		if z.is_alert() and not z.is_screaming():
			var d := z.position.distance_to(hero.position)
			if d < best_d:
				best_d = d
				best = z
	return best


func _process_hero(delta: float) -> void:
	aim_subject = null
	if _nearest_charger() == null and not in_boss:
		wall.repair(delta)
	_hero_hp = minf(_hero_hp + _hero_hp_max * Balance.HERO_REGEN_PER_SEC * delta, _hero_hp_max)
	hero.hp_ratio = _hero_hp / _hero_hp_max
	visited[FloorMap.room_of(hero.position)] = true
	if _target == null or not is_instance_valid(_target) or not _target.alive or not _can_see(_target):
		_target = _closest_threat()
		aim_locked = false
	var alert_count := 0
	for z in _zombies():
		if z.is_alert():
			alert_count += 1
	if manual:
		_process_manual(delta)
		return
	if _target != null:
		_calm = 0.0
		# Idle: the gear is set up once, toward the first threat, and then
		# stays where it stands until the survivor moves on.
		if not _fighting:
			_fighting = true
			_deploy_gear((_target.position - hero.position).normalized())
		hero.running = false
		hero.in_cover = true
		var on := _swing_aim(_target, delta)
		_attack_timer += delta
		if _attack_timer >= GameState.fire_interval() and not hero.firing and on:
			_attack_timer = 0.0
			_fire_at(_target)
		return
	# Idle mode: hold this spot with the gear set out; the floor's zombies
	# come out to it a few at a time (see _wake_zombies).
	hero.running = false
	hero.in_cover = true
	_attack_timer = minf(_attack_timer + delta, GameState.fire_interval())
	var coming := _nearest_charger()
	if coming != null:
		# Out of reach still: face it, gear toward it, wait for range.
		var cdir := (coming.position - hero.position).normalized()
		_swing_aim(coming, delta)
		if not _fighting:
			_fighting = true
			_deploy_gear(cdir)


func _room_has_zombies(room: int) -> bool:
	for z in _zombies():
		if z.home_room == room:
			return true
	return false


## Direct control: the player walks, the survivor still aims and fires
## on their own. Gear is set out only while standing still.
func _process_manual(delta: float) -> void:
	_running = false
	if not _tour.is_empty():
		# Walk to the next room's spot along a fresh path (fights can push
		# the survivor off a precomputed one).
		var d := Vector2.ZERO
		for w in FloorMap.path(hero.position, _tour[0]):
			d = w - hero.position
			if d.length() >= 8.0:
				break
		if d.length() < 8.0:
			_tour.remove_at(0)
		stick = d.normalized() if d.length() >= 8.0 else Vector2.ZERO
		_manual_idle = 0.0
	var moving := _move_manual(delta)
	if moving:
		if _fighting:
			_fighting = false
			_pack_gear()
		if _target == null:
			hero.aim_angle = lerp_angle(hero.aim_angle, stick.angle(), minf(delta * 8.0, 1.0))
	if not _touching and not manual_locked:
		_manual_idle += delta
		if _manual_idle >= MANUAL_TIMEOUT:
			set_manual(false)
	if _target == null:
		_calm += delta
		if _fighting and _calm >= FIGHT_COOLDOWN:
			_fighting = false
			_pack_gear()
		return
	_calm = 0.0
	var dir := (_target.position - hero.position).normalized()
	if not moving and not _fighting:
		_fighting = true
		_deploy_gear(dir)
	hero.in_cover = not moving
	var on := _swing_aim(_target, delta)
	_attack_timer += delta
	if _attack_timer >= GameState.fire_interval() and not hero.firing and on:
		_attack_timer = 0.0
		_fire_at(_target)


func _any_at_wall() -> bool:
	for z in _zombies():
		if z.is_at_cover() and wall.blocks(z.position):
			return true
	return false


## A room is cleared once the survivor has been in it and none of its
## zombies are left (its lights come back on).
func room_cleared(room: int) -> bool:
	if room == FloorMap.START:
		return true
	# While steering, a room shows as cleared only once walked into.
	if manual and not visited.has(room):
		return false
	for z in _zombies():
		if z.home_room == room:
			return false
	return true


## True while the survivor is walking (for the 3D walk cycle).
func hero_moving() -> bool:
	return hero.running


## Swing the gun (and its laser) toward z at the gun's turn rate.
## True once the laser lies on it: only then does the survivor fire.
func _swing_aim(z: Zombie, delta: float) -> bool:
	# On the floor plane: the 3D gun and laser turn by the same heading.
	if FloorMap.line_clear(hero.position, z.position):
		aim_subject = z
	var v := z.position - hero.position
	var want := v.angle()
	hero.aim_angle = rotate_toward(hero.aim_angle, want, float(Balance.AIM_TURN[GameState.weapon]) * float(GameState.suit_info()["aim"]) * delta)
	hero.face_towards(Vector2.from_angle(hero.aim_angle))
	var half := Balance.AIM_LOCK_PX * z.scale.x * (1.6 if z.is_boss else 1.0)
	var tol := maxf(atan2(half, maxf(v.length(), 1.0)), 0.03)
	aim_locked = z == _target and absf(angle_difference(hero.aim_angle, want)) <= tol
	return aim_locked


## Where the laser ends, in world pixels on the floor: at the target's
## distance (so it sweeps across it), cut short by walls.
func laser_end() -> Vector2:
	var dist := GameState.weapon_range()
	if aim_subject != null and is_instance_valid(aim_subject):
		dist = hero.position.distance_to(aim_subject.position)
	return FloorMap.clip(hero.position, hero.position + Vector2.from_angle(hero.aim_angle) * dist)


func _aim_point(z: Zombie) -> Vector2:
	if view:
		return view.aim_point(z)
	return z.position + Vector2(0, -32.0 * z.scale.y * (1.8 if z.is_boss else 1.0))


func _fire_at(z: Zombie) -> void:
	hero.shoot()
	var w := GameState.weapon_info()
	var from := view.hero_muzzle() if view else hero.muzzle_position()
	var pellets := int(w["pellets"])
	# Shotgun pellets spread over the target and up to two zombies near it.
	var targets: Array[Zombie] = [z]
	if pellets > 1:
		for other in _zombies():
			if other != z and targets.size() < 3 and other.position.distance_to(z.position) < 130.0 \
					and FloorMap.line_clear(hero.position, other.position):
				targets.append(other)
	for i in pellets:
		var t: Zombie = targets[0] if i < 3 or targets.size() == 1 else targets[1 + i % (targets.size() - 1)]
		var crit := randf() < GameState.crit_chance()
		var dmg := GameState.attack_power() * float(w["dmg"]) * randf_range(0.9, 1.1) * (GameState.crit_mult() if crit else 1.0)
		dmg *= _trait_mult(t)
		var to := _aim_point(t)
		if pellets > 1:
			to += Vector2(randf_range(-10, 10), randf_range(-8, 8))
		Bullet.fire(_fx_layer, from, to, _on_bullet_hit.bind(t, dmg, crit, true))
	_shake = maxf(_shake, 2.0 if pellets == 1 else 5.0)
	_noise(hero.position, SHOT_NOISE * GameState.shot_noise_mult())


## The equipped gun's trait against this zombie.
func _trait_mult(z: Zombie) -> float:
	var bonus := 0.5 * GameState.trait_scale()
	match GameState.weapon:
		"smg":
			return 1.0 + bonus if z.kind == "runner" else 1.0
		"rifle":
			return 1.0 + bonus if z.kind == "brute" or z.is_boss else 1.0
		"shotgun":
			var far := clampf(z.position.distance_to(hero.position) / GameState.weapon_range(), 0.0, 1.0)
			return 1.0 - 0.6 * far / GameState.trait_scale()
	return 1.0


func _on_bullet_hit(z: Zombie, dmg: float, crit: bool, from_hero: bool) -> void:
	if not is_instance_valid(z) or not z.alive:
		return
	var at := _aim_point(z) + Vector2(0, -40)
	if crit:
		DamagePopup.spawn(_fx_layer, at, "헤드샷 " + Balance.format_num(dmg), Color("ffd84d"), true)
		_shake = 12.0
		_hit_stop(0.07)
	else:
		DamagePopup.spawn(_fx_layer, at, Balance.format_num(dmg), Color.WHITE if from_hero else Color("c8c8cc"))
	_spark(_aim_point(z))
	var was_boss := z.is_boss
	var killed := z.take_hit(dmg, hero.position)
	if in_boss:
		_emit_boss_update()
	if killed:
		_on_zombie_dead(z, was_boss)


func _spark(at: Vector2) -> void:
	for i in 5:
		var p := Polygon2D.new()
		p.polygon = PackedVector2Array([Vector2(-3, 0), Vector2(0, -3), Vector2(3, 0), Vector2(0, 3)])
		p.color = Color(1.0, 0.85, 0.4)
		p.position = at
		_fx_layer.add_child(p)
		var dir := Vector2.from_angle(randf() * TAU) * randf_range(18.0, 34.0)
		var t := p.create_tween()
		t.tween_property(p, "position", at + dir, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(p, "modulate:a", 0.0, 0.18)
		t.tween_callback(p.queue_free)


func _on_zombie_dead(z: Zombie, was_boss: bool) -> void:
	var stage := GameState.stage
	if z.kind == "bloater":
		_burst(z)
	var mult := Balance.BOSS_REWARD_MULT if was_boss else float(Balance.ZOMBIE_KINDS[z.kind]["reward"])
	var gold_gain := Balance.kill_gold(stage) * mult
	DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -20), "+" + Balance.format_num(gold_gain) + " G", Color("f2c94c"))
	GameState.add_rewards(Balance.kill_exp(stage) * mult, gold_gain)
	if _target == z:
		_target = null
	if was_boss:
		_end_boss(true)
		DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 300)), "층 클리어!  코어 +%d" % Balance.boss_cores(stage), Color("e8e8e8"), true)
		_reset_delay = 1.6
	else:
		GameState.register_kill()


## A bloater bursts: the survivor (or the barricade in the way) and
## other zombies close by take a heavy hit.
func _burst(z: Zombie) -> void:
	var at := z.position
	var dmg := Balance.zombie_damage(GameState.stage) * Balance.ZOMBIE_DMG_MULT * Balance.BLOATER_BURST_MULT
	Explosion.spawn(_fx_layer, at, Balance.BLOATER_BURST_RADIUS)
	_shake = maxf(_shake, 7.0)
	if at.distance_to(hero.position) <= Balance.BLOATER_BURST_RADIUS:
		if wall.deployed and not wall.broken and wall.blocks(at):
			wall.take_damage(dmg)
		else:
			dmg *= GameState.damage_taken_mult(false)
			_hero_hp -= dmg
			hero.hurt()
			DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -60), "펑! " + Balance.format_num(dmg), Color("ff6b6b"), true)
			if _hero_hp <= 0.0:
				_down_after_burst.call_deferred()
	for other in _zombies():
		if other != z and other.position.distance_to(at) <= Balance.BLOATER_BURST_RADIUS:
			if other.take_hit(dmg):
				_on_zombie_dead(other, other.is_boss)


func _down_after_burst() -> void:
	if _hero_hp <= 0.0:
		_on_hero_down()


func _on_hero_down() -> void:
	hero_down.emit()
	DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 330)), "후퇴! 이전 스테이지로", Color("ffb4b4"), true)
	_shake = 14.0
	var was_boss := in_boss
	in_boss = false
	boss = null
	_target = null
	_boss_delay = 0.0
	GameState.retreat_stage()
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	wall.refill()
	_new_floor()
	if was_boss:
		boss_ended.emit(false)


# --- Boss ------------------------------------------------------------------

func _start_boss() -> void:
	in_boss = true
	_boss_time = Balance.BOSS_TIME_LIMIT
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	wall.refill()
	boss = _spawn_zombie(true, FloorMap.BOSS_SPAWN)
	_target = boss
	DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 360)), "%s형 보스" % boss.boss_kind, Color("ff8a8e"), true)
	boss_started.emit()
	_emit_boss_update()


func _process_boss(delta: float) -> void:
	if boss == null or not boss.alive:
		return
	if _can_see(boss):
		_boss_time -= delta
	_emit_boss_update()
	if _boss_time <= 0.0:
		_end_boss(false)


func _emit_boss_update() -> void:
	if boss == null:
		return
	boss_updated.emit(boss.hp / boss.max_hp, maxf(_hero_hp, 0.0) / _hero_hp_max, maxf(_boss_time, 0.0))


func _end_boss(cleared: bool) -> void:
	in_boss = false
	if cleared:
		GameState.boss_cleared()
		wall.refill()
	else:
		GameState.boss_failed()
		if boss != null and boss.alive:
			boss.retreat()
		DamagePopup.spawn(_fx_layer, _scr(Vector2(360, 300)), "보스 도전 실패", Color("ffb4b4"), true)
		_reset_delay = 1.6
	boss = null
	_target = null
	boss_ended.emit(cleared)


# --- Effects ---------------------------------------------------------------

func celebrate_level_up(new_level: int) -> void:
	hero.level_up_hop()
	DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -140), "LEVEL UP! Lv.%d" % new_level, Color("8fd3ff"), true)


func _hit_stop(duration: float) -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0


func _update_shake(delta: float) -> void:
	if _shake > 0.0:
		position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake
		_shake = move_toward(_shake, 0.0, delta * 60.0)
	else:
		position = Vector2.ZERO

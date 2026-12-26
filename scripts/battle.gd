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
## A drone used an ability: "zap" (전기 충격) or "missile" (미사일), from a drone toward at.
signal drone_ability(kind: String, from: Vector2, to: Vector2)
## A bullet hit a living zombie (for the 3D view's blood spray).
signal zombie_hit(z: Zombie, crit: bool, from: Vector2)

## Draw bodies and props in 3D (BattleView3D); the 2D field keeps the
## logic and overlays (bars, numbers, tracers). Set before adding a Battle.
static var use_3d := false

const AREA_TOP := 110.0
## The battle runs to the bottom edge (the HUD floats over it). Taller
## phones (20:9) get a longer field: UiKit.fit_screen() sets it at boot.
static var AREA_BOTTOM := 1280.0
## One-hand play: the movement stick is fixed at the bottom right, under
## the right thumb. A touch within STICK_GRAB of its centre takes it.
const STICK_GRAB := UiKit.STICK_GRAB
const STICK_BASE := UiKit.STICK_BASE
## A lurking zombie springs when the survivor comes this close.
const AMBUSH_RANGE := 150.0
## Sneaking speed (px/s) and how far that is heard; gunshots carry further.
const SNEAK_SPEED := 80.0
const STEP_NOISE := 95.0
const SHOT_NOISE := 230.0
## Through a wall, sound carries only this share of the distance.
const WALL_DAMPING := 0.5
## Direct control: a full push on the stick runs, which is fast but loud.
const RUN_SPEED := 190.0
const STICK_RADIUS := 70.0
const STICK_RUN_FROM := 0.6
## After letting go, idle mode takes over again after this long.
const MANUAL_TIMEOUT := 10.0
const FIGHT_COOLDOWN := 1.2


## The 3D view, when use_3d is on.
var view: BattleView3D
var hero: Hero
## The 진지 pieces set up from the picked formation (GameState.camp_layout).
var walls: Array[Wall] = []
var wires: Array[BarbedWire] = []
var turrets: Array[Turret] = []
## Older single-piece names: the first piece set up, else a packed-away
## stand-in, so code written for one wall/wire/turret still runs.
var wall: Wall:
	get:
		return walls[0] if not walls.is_empty() else _spare_wall
var wire: BarbedWire:
	get:
		return wires[0] if not wires.is_empty() else _spare_wire
var turret: Turret:
	get:
		return turrets[0] if not turrets.is_empty() else _spare_turret
var _spare_wall := Wall.new()
var _spare_wire := BarbedWire.new()
var _spare_turret := Turret.new()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n in [_spare_wall, _spare_wire, _spare_turret]:
			if is_instance_valid(n):
				n.free()
var in_boss := false
var boss: Zombie = null
## Rooms the survivor has walked into on this floor.
var visited := {}

var _entities: Node2D
var _ground_fx: Node2D
var _fx_layer: Node2D
var _attack_timer := 0.0
## LMG wind-up (0..1) and seconds since the last shot.
var _spin := 0.0
var _since_shot := 99.0
## Burning zombies (flamethrower): zombie -> seconds left.
var _burns := {}
## Magazine: rounds left, reload time left, and the gun/part they are for.
var ammo := 0
var reload_left := 0.0
var _mag_key := ""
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
# Kill rewards close in time and place share one popup ("+12 G · 고철 3"),
# so a crowd of kills does not stack unreadable "+1 G" numbers.
var _loot_label: Label
var _loot_at := Vector2.ZERO
var _loot_age := 0.0
var _loot_gold := 0.0
var _loot_scrap := 0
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
var _lock_mark: Node2D
var _lock_lost := 0.0
var _edge_arrow: Node2D
## Set by the main screen each frame: a menu is open (pauses the
## crossroads auto-pick so its card is not decided unseen) / any menu or
## popup covers the field (the edge arrow and the stick are not drawn
## over it; both are top_level for the camera shake).
var menu_open := false
var ui_covered := false
var _flee_debug := "flee" in OS.get_cmdline_user_args()
var _flee_t := 0.0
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
const WAKE_INTERVAL := 4.0
## How fast crowding zombies ease apart (px/s).
const SEPARATE_SPEED := 70.0


func _ready() -> void:
	_rng.randomize()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("zoom="):
			zoom = float(arg.substr(5))
	_world2d = Node2D.new()
	add_child(_world2d)
	_ground_fx = Node2D.new()
	_world2d.add_child(_ground_fx)
	_wire_layer = Node2D.new()
	_world2d.add_child(_wire_layer)
	_range_ring = Node2D.new()
	_range_ring.draw.connect(_draw_range)
	# The range circle is no longer shown (이드: keep the field clean).
	_range_ring.visible = false
	_world2d.add_child(_range_ring)
	_entities = Node2D.new()
	_entities.y_sort_enabled = true
	_world2d.add_child(_entities)

	hero = Hero.new()
	hero.scale = Vector2.ONE * 1.25
	hero.position = FloorMap.START_SPOT
	_entities.add_child(hero)

	_fx_layer = Node2D.new()
	_world2d.add_child(_fx_layer)
	_edge_arrow = Node2D.new()
	_edge_arrow.top_level = true
	_edge_arrow.z_index = 9
	_edge_arrow.draw.connect(_draw_edge_arrow)
	add_child(_edge_arrow)
	_lock_mark = Node2D.new()
	_lock_mark.draw.connect(_draw_lock)
	# The lock brackets are not shown (이드: not needed); the laser shows the target.
	_lock_mark.visible = false
	_world2d.add_child(_lock_mark)
	_stick_draw = Node2D.new()
	_stick_draw.draw.connect(_draw_stick)
	# Drawn over the bottom control bar, and not shaken with the field.
	_stick_draw.top_level = true
	_stick_draw.z_index = 10
	add_child(_stick_draw)

	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	_sync_defenses()
	_refill_walls()
	GameState.changed.connect(_sync_defenses)
	GameState.item_dropped.connect(_on_item_dropped)
	GameState.weapon_unlocked.connect(func(key: String) -> void:
		announce("새 무기 · " + str(Balance.WEAPONS[key]["name"]), Color("ff5a60")))
	_pack_gear()
	# Debug: "-- stage N" starts on that stage (map size checks).
	var dargs := OS.get_cmdline_user_args()
	# Debug: "-- mapstyle A|B|C|AB|ABC|none" picks which map-look parts run.
	if "plan" in dargs:
		MapPlans.force = int(dargs[dargs.find("plan") + 1])
	if "variant" in dargs:
		RealPlans.force_variant = int(dargs[dargs.find("variant") + 1])
	if "mapstyle" in dargs:
		var ms: String = dargs[dargs.find("mapstyle") + 1]
		MapDecor.style = "" if ms == "none" else ms
	if "stage" in dargs:
		GameState.stage = int(dargs[dargs.find("stage") + 1])
		GameState.max_stage = maxi(GameState.max_stage, GameState.stage)
	_new_floor()
	# Debug: "-- bossnow" calls the boss right away (spawn spot checks).
	if "bossnow" in dargs:
		_start_boss.call_deferred()
	# Debug: "-- crossnow" / "-- siegenow" / "-- dangernow" show the stakes at once.
	if "crossnow" in dargs:
		_open_cross.call_deferred()
	if "siegenow" in dargs:
		_start_siege.call_deferred()
	if "dangernow" in dargs:
		_danger_stage = GameState.stage
		danger = true
		_new_floor.call_deferred()
	# Debug: "-- tour" walks the survivor through every room (screenshots).
	if "tour" in OS.get_cmdline_user_args():
		for i in range(2, FloorMap.ROOMS.size()) + [0]:
			_tour.append(FloorMap.random_spot(i, _rng))
		manual = true
		manual_locked = true
	if _flee_debug:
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
	_camp_dirty = true
	for w in walls:
		w.setup(int(GameState.defenses["wall"]), _hero_hp_max, Balance.WALL_PIECE_HP)
	for w in wires:
		w.level = int(GameState.defenses["wire"])
		w.queue_redraw()
	for t in turrets:
		t.level = int(GameState.defenses["turret"])


## Set when the 진지 may have changed (levels, board); checked next frame.
var _camp_dirty := false


func _refill_walls() -> void:
	for w in walls:
		w.refill()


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
	_burns.clear()
	_stall_t = 0.0
	if GameState.stage != _danger_stage:
		danger = false
	siege_on = false
	_spin = 0.0
	for z in _zombies():
		z.retreat()
	for m in _mines():
		m.queue_free()
	# Each new stage is searched in another kind of building (MapDeck: none
	# of the last few, none that looks like the one before); searching the
	# same stage again keeps it. Past stage 50 the run goes underground.
	var stage := GameState.stage
	_map_stage = stage
	var args := OS.get_cmdline_user_args()
	var new_map: bool
	if "layout" in args or "plan" in args:
		var theme: int = int(args[args.find("layout") + 1]) if "layout" in args else 0
		new_map = FloorMap.use_map(theme, stage)
	elif "bp" in args:
		# Debug: "-- bp ID [look NAME] [light NAME] [salt N]" shows one card.
		var id: String = args[args.find("bp") + 1]
		var looks: Array = MapDeck.info(id)["looks"]
		new_map = FloorMap.use_card({
			"id": id, "salt": int(args[args.find("salt") + 1]) if "salt" in args else 1,
			"look": args[args.find("look") + 1] if "look" in args else looks[0],
			"light": args[args.find("light") + 1] if "light" in args else ("lamps" if MapDeck.info(id)["front"] == "under" or FloorMap.basement(stage) > 0 else "noon"),
		}, stage)
	elif "ruin" in args:
		# Debug: "-- ruin SHAPE KIND SITE [light NAME] [salt N]" shows one ruin.
		var i := args.find("ruin")
		new_map = FloorMap.use_card({
			"id": MapDeck.RUIN, "shape": args[i + 1], "kind": args[i + 2], "site": args[i + 3], "look": "",
			"salt": int(args[args.find("salt") + 1]) if "salt" in args else 1,
			"light": args[args.find("light") + 1] if "light" in args else "noon",
		}, stage)
	else:
		new_map = FloorMap.use_card(MapDeck.deal(stage, _rng), stage)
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
	acid_pools.clear()
	boss_marks.clear()
	spits.clear()
	_route.clear()
	_fighting = false
	_pack_gear()
	_threat_dir = Vector2.UP
	_wake_timer = 2.0
	_wave_t = Balance.WAVE_FIRST
	_wave_members.clear()
	_wave_queue.clear()
	start_grace = 0.0 if in_boss else Balance.START_GRACE
	_grace_shown = -1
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
		announce(FloorMap.NAME + hz, Color("ff8a6a") if hz != "" else Color("e8e8e8"))
	_reserve = maxi(count - Balance.MAX_ALIVE, 0)
	for i in mini(count, Balance.MAX_ALIVE):
		var room: int = pool[i % pool.size()]
		var lurk := _rng.randf() < Balance.LURK_SHARE
		var z := _spawn_zombie(false, FloorMap.hiding_spot(room, _rng) if lurk else FloorMap.random_spot(room, _rng))
		z.home_room = room
		if z.kind == "crawler" and not lurk:
			z.position = FloorMap.hiding_spot(room, _rng)
		z.lurking = lurk or z.kind == "shadow" or z.kind == "crawler"
	_find_hide_spots()
	_place_loot()
	_build_camp()
	_kind_tip()
	if "showcase" in OS.get_cmdline_user_args():
		_showcase()
	_stakes_floor_note(new_map)
	var gun_was := GameState.weapon
	GameState.set_floor_zombies(_zombies(), not manual)
	if _fx_layer and GameState.floor_counter != "" and not in_boss:
		announce("%s 층 · %s x%s" % [Balance.ZOMBIE_KINDS[GameState.floor_kind]["name"], Balance.WEAPONS[GameState.floor_counter]["name"], str(Balance.COUNTER_MULT)], Color("ffd27a"))
	elif _fx_layer and GameState.weapon != gun_was and not in_boss:
		announce("더 센 총으로 교체 · %s" % Balance.WEAPONS[GameState.weapon]["name"], Color("ffd27a"))
	queue_redraw()


## Zombies of this floor's horde still to come.
var _reserve := 0


## One fallen: the next of the horde comes out of a room away from the
## survivor (straight at them in idle mode, wandering in manual).
func _reinforce() -> void:
	if _reserve <= 0 or in_boss:
		return
	_reserve -= 1
	var here := FloorMap.room_of(hero.position)
	var rooms: Array[int] = []
	for r in FloorMap.ROOMS.size():
		if r != here and FloorMap.ROOMS[r].get_center().distance_to(hero.position) > 420.0:
			rooms.append(r)
	if rooms.is_empty():
		for r in FloorMap.ROOMS.size():
			if r != here:
				rooms.append(r)
	if rooms.is_empty():
		rooms.append(0)
	var room: int = rooms[_rng.randi() % rooms.size()]
	var z := _spawn_zombie(false, FloorMap.random_spot(room, _rng))
	z.home_room = room
	if z.kind == "crawler":
		z.position = FloorMap.hiding_spot(room, _rng)
	z.lurking = z.kind == "shadow" or z.kind == "crawler"
	if not manual and not z.lurking:
		z.alert()


## The first floor a new zombie kind appears on says how to answer it.
func _kind_tip() -> void:
	for key in Balance.ZOMBIE_KIND_ORDER:
		var k: Dictionary = Balance.ZOMBIE_KINDS[key]
		if k.has("tip") and int(k["from"]) > 0 and GameState.stage == int(k["from"]):
			_show_tip(str(k["name"]), str(k["tip"]))
	if GameState.stage == Balance.ELITE_FROM:
		announce("변이 좀비 등장", Color("d58cff"))
	# Zone specials: told once per run, the first floor they show up on.
	for z in _zombies():
		if Balance.THEME_SPECIAL.values().has(z.kind) and not _told_kinds.has(z.kind):
			_told_kinds[z.kind] = true
			var k: Dictionary = Balance.ZOMBIE_KINDS[z.kind]
			if k.has("tip"):
				_show_tip(str(k["name"]), str(k["tip"]))
			else:
				announce("%s 등장" % k["name"], Color("ff8a8e"))
			return


var _told_kinds := {}
var _tip_card: PanelContainer


## A new zombie kind and how to answer it, in its own card under the
## banners: the wake-up countdown clears the banner queue, so a tip there
## lasted 0.6 s (bug hunt 12-26). Kept clear of the left round buttons.
func _show_tip(kind_name: String, tip: String) -> void:
	if _tip_card and is_instance_valid(_tip_card):
		_tip_card.queue_free()
	var card := PanelContainer.new()
	var sb := UiKit.box(Color(0.03, 0.03, 0.04, 0.8), 18, 0, 2, Color("ff8a8e"))
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.position = Vector2(112, AREA_TOP + 262.0)
	card.custom_minimum_size = Vector2(496, 0)
	card.size = Vector2(496, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var head := UiKit.label("%s 등장" % kind_name, 28, Color("ff8a8e"))
	var body := UiKit.label(tip, 22, Color("f0f0f2"))
	for l in [head, body]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	add_child(card)
	_tip_card = card
	card.modulate.a = 0.0
	var t := card.create_tween()
	t.tween_property(card, "modulate:a", 1.0, 0.2)
	t.tween_interval(7.5)
	t.tween_property(card, "modulate:a", 0.0, 0.5)
	t.tween_callback(card.queue_free)
var _down_times := 0


## A screen point (for announcements) in world pixels.
## Screen messages (stage start, boss, drops, countdown): small pills in a
## stack under the minimap, not big letters over the fight (QA 2026-12-21).
var _banners: VBoxContainer


## One line at a time; lines that arrive while one shows wait their turn
## (bug sweep 12-22: a boss drop or "포위 돌파!" was replaced the same frame).
var _banner_queue: Array = []
var _banner_on: Label


## urgent: shown at once (the wake-up countdown is timed), dropping the
## line on screen and anything still waiting.
func announce(text: String, color: Color, urgent := false) -> void:
	if urgent:
		_banner_queue.clear()
		if _banner_on and is_instance_valid(_banner_on):
			_banner_on.queue_free()
		_banner_on = null
		_show_banner(text, color)
		return
	if _banner_on and is_instance_valid(_banner_on):
		if _banner_on.text == text:
			return
		for q in _banner_queue:
			if q[0] == text:
				return
		_banner_queue.append([text, color])
		if _banner_queue.size() > 3:
			_banner_queue.pop_front()
		return
	_show_banner(text, color)


func _show_banner(text: String, color: Color) -> void:
	if _banners == null:
		_banners = VBoxContainer.new()
		_banners.alignment = BoxContainer.ALIGNMENT_BEGIN
		_banners.add_theme_constant_override("separation", 8)
		_banners.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_banners.size = Vector2(660, 10)
		add_child(_banners)
	# Under the minimap (it drops lower under the boss bars).
	_banners.position = Vector2(30, AREA_TOP + (320.0 if in_boss else 196.0))
	# One message at a time (이드: less text on screen).
	while _banners.get_child_count() >= 1:
		var old := _banners.get_child(0)
		_banners.remove_child(old)
		old.queue_free()
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26 if text.length() > 18 else 30)
	l.add_theme_color_override("font_color", color)
	var sb := UiKit.box(Color(0.03, 0.03, 0.04, 0.72), 22, 6, 0)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	l.add_theme_stylebox_override("normal", sb)
	l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size = Vector2(0, 50)
	_banners.add_child(l)
	if l.get_minimum_size().x > 660.0:
		# Too long for one line: wrap inside the full width, never cut.
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_FILL
	l.modulate.a = 0.0
	_banner_on = l
	var t := l.create_tween()
	t.tween_property(l, "modulate:a", 1.0, 0.12)
	t.tween_interval(1.1)
	t.tween_callback(_banner_mid.bind(l))


## After a short read: the next waiting line, or a slower fade-out.
func _banner_mid(l: Label) -> void:
	if not is_instance_valid(l):
		return
	if not _banner_queue.is_empty():
		l.queue_free()
		_banner_on = null
		var n: Array = _banner_queue.pop_front()
		_show_banner(n[0], n[1])
		return
	var t := l.create_tween()
	t.tween_interval(0.6)
	t.tween_property(l, "modulate:a", 0.0, 0.35)
	t.tween_callback(func() -> void:
		l.queue_free()
		if _banner_on == l:
			_banner_on = null
		if not _banner_queue.is_empty():
			var n: Array = _banner_queue.pop_front()
			_show_banner(n[0], n[1]))


func _scr(p: Vector2) -> Vector2:
	return to_world(p)


## Camera zoom: 1 shows the floor at its base scale; higher brings the
## survivor closer (debug "-- zoom=1.25"). Everything zooms about the
## middle of the screen, VIEW_C.
static var zoom := 1.25  # 이드 chose 1.25x (2026-12-13)
const VIEW_C := Vector2(360, 640)


## World pixel -> screen pixel.
func to_screen(p: Vector2) -> Vector2:
	return VIEW_C + (p - scroll - VIEW_C) * zoom


## Screen pixel -> world pixel.
func to_world(sp: Vector2) -> Vector2:
	return (sp - VIEW_C) / zoom + VIEW_C + scroll


## Keep the survivor a little below the middle of the battle area.
func _follow(delta: float, snap := false) -> void:
	var want := hero.position - VIEW_C
	# Zoomed in, less of the floor is on screen, so the edges may come
	# closer to the survivor.
	var m := VIEW_C * (1.0 - 1.0 / zoom)
	want.x = clampf(want.x, -20.0 - m.x, FloorMap.SIZE.x - 700.0 + m.x)
	# Extra room past the bottom edge so the yard clears the bottom buttons,
	# and past the top so the survivor stays below the guide / backpack
	# lines under the status bar (bug sweep 12-23: hidden at the map top).
	want.y = clampf(want.y, -AREA_TOP - 130.0 - m.y, FloorMap.SIZE.y - AREA_BOTTOM + 420.0 + m.y)
	scroll = want if snap else scroll.lerp(want, minf(delta * 4.0, 1.0))
	_world2d.scale = Vector2.ONE * zoom
	_world2d.position = VIEW_C - (scroll + VIEW_C) * zoom


func _process(delta: float) -> void:
	_tick_loot_popup(delta)
	if _process_down(delta):
		return
	# Debug: "-- die" knocks the survivor down after 9 s (death transition).
	if _die_debug >= 0.0:
		_die_debug += delta
		if _die_debug > 9.0:
			_die_debug = -1.0
			_hero_hp = 0.0
			_on_hero_down()
			return
	if _edge_arrow:
		_edge_arrow.queue_redraw()
	_update_shake(delta)
	_follow(delta)
	_range_ring.queue_redraw()
	if in_boss:
		_process_boss(delta)
	_process_floor(delta)
	_process_zombies(delta)
	_separate_zombies(delta)
	_process_zap(delta)
	_process_hazards(delta)
	_process_specials(delta)
	_process_turret(delta)
	_process_missiles(delta)
	_process_skills(delta)
	_rush_left = maxf(_rush_left - delta, 0.0)
	GameState.hero_hp_frac = clampf(_hero_hp / maxf(_hero_hp_max, 1.0), 0.0, 1.0)
	if _camp_dirty:
		_camp_dirty = false
		if _camp_sig() != _deployed_sig:
			_redeploy_at(_camp)
	_process_grace(delta)
	_process_hero(delta)
	_process_follow(delta)
	if _god:
		_hero_hp = _hero_hp_max  # debug: screenshots of late kinds
	_process_reload(delta)
	_process_gun_state(delta)
	_process_loot()


## Quiet seconds left at the start of a floor (countdown on screen).
var start_grace := 0.0
var _grace_shown := -1


## Adds a kill's gold/scrap to the running loot popup, or starts a new
## one when the last is old or far away.
func _loot_popup(at: Vector2, gold: float, scrap: int) -> void:
	if _fx_layer == null:
		return
	var fresh := _loot_label == null or not is_instance_valid(_loot_label) \
		or _loot_age > 0.8 or _loot_at.distance_to(at) > 260.0
	if fresh:
		if _loot_label and is_instance_valid(_loot_label):
			_loot_label.queue_free()
		_loot_label = Label.new()
		_loot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_loot_label.add_theme_font_size_override("font_size", 26)
		_loot_label.add_theme_color_override("font_color", Color("f2c94c"))
		_loot_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		_loot_label.add_theme_constant_override("outline_size", 8)
		_loot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_layer.add_child(_loot_label)
		_loot_at = at
		_loot_gold = 0.0
		_loot_scrap = 0
	_loot_age = 0.0
	_loot_gold += gold
	_loot_scrap += scrap
	var t := "+" + Balance.format_num(_loot_gold) + " G" if _loot_gold > 0.0 else ""
	if _loot_scrap > 0:
		t += ("  " if t != "" else "") + "고철 +%d" % _loot_scrap
	_loot_label.text = t
	_loot_label.modulate.a = 1.0
	_loot_label.size = Vector2(maxf(200.0, _loot_label.get_minimum_size().x + 20.0), 44)
	_loot_label.pivot_offset = _loot_label.size / 2.0
	_loot_label.position = _loot_at - _loot_label.size / 2.0
	_loot_label.scale = Vector2.ONE * 1.18
	var tw := _loot_label.create_tween()
	tw.tween_property(_loot_label, "scale", Vector2.ONE, 0.12)


func _tick_loot_popup(delta: float) -> void:
	if _loot_label == null or not is_instance_valid(_loot_label):
		return
	_loot_age += delta
	_loot_label.position.y -= 36.0 * delta
	_loot_at.y -= 36.0 * delta
	if _loot_age > 0.9:
		_loot_label.modulate.a = clampf(1.0 - (_loot_age - 0.9) / 0.3, 0.0, 1.0)
	if _loot_age > 1.2:
		_loot_label.queue_free()
		_loot_label = null


func _process_grace(delta: float) -> void:
	if start_grace <= 0.0:
		return
	start_grace = maxf(start_grace - delta, 0.0)
	var n := ceili(start_grace)
	if n != _grace_shown and n > 0 and n <= 3:
		_grace_shown = n
		# A whole line, not a bare digit: a lone "3" in its dark box sat
		# over the zombies like a square stuck on a body (이드 2026-12-22).
		announce("%d초 뒤 좀비가 깨어난다" % n, Color("e8e8e8"), true)
	elif n == 0 and _grace_shown != 0:
		_grace_shown = 0
		announce("좀비가 깨어난다", Color("ff3a40"), true)


func _wake_zombies(delta: float) -> void:
	if manual or in_boss or _hide_left > 0.0 or start_grace > 0.0 or cross_open or siege_on:
		return
	var sleeping: Array[Zombie] = []
	var awake := 0
	for z in _zombies():
		if z.is_alert():
			awake += 1
		else:
			sleeping.append(z)
	# The wave runs first: its members were picked at the warning and are
	# kept out of the trickle, so a warned wave always comes (bug hunt
	# 12-26: 3 of 38 warnings had no wave once every sleeper had woken).
	if _process_wave(delta, sleeping):
		return
	for z in _wave_members:
		sleeping.erase(z)
	for q in _wave_queue:
		sleeping.erase(q[1])
	if sleeping.is_empty():
		return
	# Sooner when nothing is coming.
	_wake_timer -= delta * (2.0 if awake == 0 else 1.0)
	if _wake_timer <= 0.0:
		_wake_timer = WAKE_INTERVAL * _rng.randf_range(0.8, 1.2)
		sleeping.shuffle()
		var pack := roundi(Balance.wake_pack(GameState.stage) * (float(Balance.DANGER["wake"]) if danger else 1.0))
		# With waves on, the trickle between them is thinner (the floor's
		# zombies come mostly in the bunches).
		if Balance.wave_size(GameState.stage) > 0:
			pack = maxi(1, roundi(pack * Balance.WAVE_TRICKLE))
		for i in mini(pack, sleeping.size()):
			_alert(sleeping[i])


## 몰려오는 무리 (balance 2026-12-26): from Balance.WAVE_FROM, every
## WAVE_EVERY s a bigger bunch wakes at once from one side (two sides from
## WAVE_TWO_SIDES), a few of them sprinting; warned WAVE_WARN s before with
## a banner. The zombies are the floor's own sleeping ones, so no more are
## alive than before (phone load), only together. The survivor still never
## moves by itself. _process_wave is true on the frame the wave is called.
var _wave_t := 0.0
## Zombies picked for the coming wave at its warning (kept out of the trickle).
## Untyped: a member can be freed before the wave starts.
var _wave_members: Array = []
## [seconds left, zombie]: wave members whose start waits so all arrive together.
var _wave_queue: Array = []
## Waves sent this run (tests / bot).
var waves_sent := 0


func _process_wave(delta: float, sleeping: Array[Zombie]) -> bool:
	var n := Balance.wave_size(GameState.stage)
	if n <= 0:
		return false
	if danger:
		n = roundi(n * float(Balance.DANGER["wake"]))
	# Wave members still waiting for their start (the near ones go later,
	# so the bunch reaches the survivor together).
	for q in _wave_queue.duplicate():
		q[0] -= delta
		if q[0] <= 0.0:
			_wave_queue.erase(q)
			var z = q[1]
			if is_instance_valid(z) and z.alive:
				_alert(z, false)
	var was := _wave_t
	_wave_t -= delta
	if was > Balance.WAVE_WARN and _wave_t <= Balance.WAVE_WARN:
		_wave_members = _pick_wave(sleeping, n)
		if _wave_members.size() < Balance.WAVE_MIN:
			_wave_members.clear()
			_wave_t = Balance.WAVE_EVERY
			return false
		announce("좀비 무리가 몰려온다!" if _wave_sides == 1 else "양쪽에서 무리가 몰려온다!", Color("ff6b70"))
	if _wave_t > 0.0:
		return false
	_wave_t = Balance.WAVE_EVERY * _rng.randf_range(0.8, 1.2)
	if _wave_members.is_empty():
		return false
	var picked: Array[Zombie] = []
	for z in _wave_members:
		if is_instance_valid(z) and z.alive:
			picked.append(z)
	_wave_members.clear()
	# The quick ones (runners first) sprint at the front of the bunch.
	picked.sort_custom(func(a, b): return a.speed > b.speed)
	var eta := {}
	var latest := 0.0
	for i in picked.size():
		var z := picked[i]
		if i < Balance.WAVE_SPRINTERS:
			z.boost = Balance.WAVE_SPRINT_TIME
		var v := z.speed * Balance.CHASE_MULT * (Balance.SCREAM_BOOST if z.boost > 0.0 else 1.0)
		eta[z] = z.position.distance_to(hero.position) / maxf(v, 1.0)
		latest = maxf(latest, eta[z])
	for z in picked:
		var wait := minf(latest - float(eta[z]), Balance.WAVE_SYNC_MAX)
		if wait < 0.2:
			_alert(z, false)
		else:
			_wave_queue.append([wait, z])
	waves_sent += 1
	return true


## The wave's zombies: one side, or two far apart from WAVE_TWO_SIDES; on
## each side the sleepers nearest the survivor within WAVE_SECTOR of that
## direction, so they come in as one bunch (bug hunt 12-26: picked by
## angle alone they lay 200-1,900 px out and came in a line).
var _wave_sides := 1


func _pick_wave(sleeping: Array[Zombie], n: int) -> Array[Zombie]:
	var out: Array[Zombie] = []
	if sleeping.is_empty():
		return out
	var dirs: Array[Vector2] = [(sleeping[_rng.randi() % sleeping.size()].position - hero.position).normalized()]
	if GameState.stage >= Balance.WAVE_TWO_SIDES and sleeping.size() >= 4:
		var best := 1.0
		var second := Vector2.ZERO
		for z in sleeping:
			var d := (z.position - hero.position).normalized()
			if d.dot(dirs[0]) < best:
				best = d.dot(dirs[0])
				second = d
		if best < 0.5:
			dirs.append(second)
	var per := ceili(float(n) / dirs.size())
	var sides: Array = []
	for d in dirs:
		var side: Array[Zombie] = []
		var cand: Array = []
		for z in sleeping:
			if out.has(z):
				continue
			var to := z.position - hero.position
			if to.normalized().dot(d) >= Balance.WAVE_SECTOR:
				cand.append([to.length(), z])
		cand.sort_custom(func(a, b): return a[0] < b[0])
		for c in cand.slice(0, per):
			if c[0] - float(cand[0][0]) <= Balance.WAVE_BAND:
				side.append(c[1])
				out.append(c[1])
		sides.append(side)
	# A second side of one or two stragglers is not a bunch: those slots go
	# to the first side and the warning says one side.
	_wave_sides = 1
	if sides.size() > 1:
		if sides[1].size() >= Balance.WAVE_SIDE_MIN:
			# Both bunches are kept; the warning says 양쪽 only when they
			# really come from opposite sides (not up-left and up-right).
			if dirs[0].dot(dirs[1]) < 0.0:
				_wave_sides = 2
		else:
			for z in sides[1]:
				out.erase(z)
			var cand: Array = []
			for z in sleeping:
				if out.has(z):
					continue
				var to := z.position - hero.position
				if to.normalized().dot(dirs[0]) >= Balance.WAVE_SECTOR:
					cand.append([to.length(), z])
			cand.sort_custom(func(a, b): return a[0] < b[0])
			var near: float = sides[0][0].position.distance_to(hero.position) if not sides[0].is_empty() else 0.0
			for c in cand:
				if out.size() >= n or c[0] - near > Balance.WAVE_BAND:
					break
				out.append(c[1])
	return out


func _process_floor(delta: float) -> void:
	_wake_zombies(delta)
	_watch_stall(delta)
	if cross_open:
		_process_cross(delta)
		return
	if siege_on:
		_process_siege(delta)
		return
	if _boss_delay > 0.0:
		_boss_delay -= delta
		if _boss_delay <= 0.0:
			_start_boss()
		return
	if _farming and GameState.auto_boss and not in_boss:
		# "보스 도전" pressed while farming: the boss comes now.
		_farming = false
		_reserve = 0
		for z in _zombies():
			if not z.is_alert():
				z.retreat()
	if in_boss or not _zombies().is_empty() or _reserve > 0:
		return
	if _reset_delay > 0.0:
		_reset_delay -= delta
		if _reset_delay <= 0.0:
			if _cross_due():
				_open_cross()
			else:
				_new_floor()
		return
	if GameState.boss_ready() and GameState.auto_boss and _siege_due():
		_start_siege()
	elif GameState.boss_ready() and GameState.auto_boss:
		_boss_delay = 0.8
		announce("보스 좀비 등장!", Color("ff6b70"))
	elif not GameState.boss_ready() or not GameState.auto_boss:
		# Floor searched (or the boss is on hold): search it again.
		announce("다음 수색", Color("e8e8e8"))
		_reset_delay = 1.5


## Last safety net for idle play (이드's bot, 2026-12-21: a floor sat for
## 14 h with no kill, no xp, no gold). Idle, with zombies on the floor and
## nothing killed for STALL_TIME seconds: the floor is searched again from
## scratch, and when the boss was put on hold after a fall while the
## kill count is already full, the boss challenge turns back on.
const STALL_TIME := 60.0
var _stall_t := 0.0
## Floors rebuilt by _watch_stall (tests / bot).
var stall_resets := 0


func _watch_stall(delta: float) -> void:
	if manual or in_boss or siege_on or cross_open or down_t >= 0.0 or _hide_left > 0.0 \
			or start_grace > 0.0 or _boss_delay > 0.0 or _zombies().is_empty():
		_stall_t = 0.0
		return
	_stall_t += delta
	if _stall_t < STALL_TIME:
		return
	_stall_t = 0.0
	stall_resets += 1
	if GameState.boss_ready() and not GameState.auto_boss:
		GameState.request_boss()
	announce("다시 수색", Color("e8e8e8"))
	_reserve = 0
	_reset_delay = 0.0
	_new_floor()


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


## Debug arg `kind=spitter` etc.: most floor zombies are that kind.
static var debug_kind := _arg_kind()


static func _arg_kind() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("kind="):
			return a.substr(5)
	return ""


static func _arg_theme() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("theme="):
			return a.substr(6)
	return ""


func _spawn_zombie(as_boss: bool, at: Vector2, force_kind := "") -> Zombie:
	var stage := GameState.stage
	var kind := force_kind
	if not as_boss and kind == "":
		kind = Balance.zombie_kind_for(stage, _rng.randf(), _zone_theme(at))
		if debug_kind != "" and _rng.randf() < 0.6:
			kind = debug_kind
	var hp := Balance.monster_hp(stage) * Balance.ZOMBIE_HP_MULT * float(Balance.ZOMBIE_KINDS.get(kind, {"hp": 1.0})["hp"])
	if as_boss:
		var bt := Balance.boss_type(stage)
		hp = Balance.boss_hp(stage) * float(bt["hp"])
		kind = bt["name"]
	if danger and not as_boss:
		hp *= float(Balance.DANGER["hp"])
	var z := Zombie.new()
	_spawn_count += 1
	z.setup(hp, as_boss, _spawn_count, kind)
	var ec := elite_chance() + (float(Balance.DANGER["elite"]) if danger else 0.0)
	if not as_boss and force_kind == "" and Balance.ELITE_KINDS.has(kind) and _rng.randf() < ec:
		var keys := Balance.ELITE_TYPES.keys()
		z.make_elite(keys[_rng.randi() % keys.size()])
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
	return STEP_NOISE / (1.0 + 0.03 * int(GameState.equip["boots"])) * float(GameState.suit_info()["noise"]) * GameState.step_noise_mult()


var _hero_last := Vector2.INF
var hero_speed := 0.0


func _process_zombies(delta: float) -> void:
	if _hero_last != Vector2.INF and delta > 0.0:
		hero_speed = lerpf(hero_speed, hero.position.distance_to(_hero_last) / delta, minf(delta * 8.0, 1.0))
	_hero_last = hero.position
	var moving := hero_speed > 8.0
	var sight := Balance.SIGHT_RUNNING if hero_speed > (SNEAK_SPEED + RUN_SPEED) / 2.0 else Balance.SIGHT
	for z in _zombies():
		z.target_hint = hero.position
		if _hide_left > 0.0 and not z.is_boss:
			_search_for_hidden(z, delta)
			continue
		if _lured(z):
			if not z.is_alert():
				z.alert()
			z.target_hint = _decoy_pos
			var lure := FloorMap.path(z.position, _decoy_pos)
			z.goal = lure[0]
			z.reach = 14.0 if lure.size() == 1 else 0.0
			if lure.size() > 1 and z.position.distance_to(lure[0]) < 6.0:
				z.goal = lure[1]
			continue
		if not z.is_alert():
			if start_grace > 0.0:
				continue
			if z.lurking and z.position.distance_to(hero.position) < AMBUSH_RANGE \
					and (FloorMap.room_of(z.position) == FloorMap.room_of(hero.position) or z.position.distance_to(hero.position) < 80.0):
				_alert(z)
			elif moving and _heard(hero.position, z.position, _footstep_noise()):
				_alert(z)
			elif not z.lurking and z.position.distance_to(hero.position) <= sight \
					and FloorMap.line_clear(z.position, hero.position):
				_alert(z)
			else:
				continue
		# Charge: through the doors, up to the cover if it is in the way,
		# otherwise straight at the survivor.
		var dest := hero.position
		z.reach = 34.0 * (1.4 if z.is_boss else 1.0)
		var cover := _blocking_wall(z.position) if at_camp() and z.kind != "crawler" else null
		if cover != null:
			dest = cover.front_point(z.position)
			z.reach = 8.0
		# Spitters and screamers stop at range once they see the survivor.
		var keep := Balance.SPIT_RANGE * 0.9 if z.kind == "spitter" else (Balance.SCREAM_KEEP if z.kind == "screamer" else 0.0)
		# Idle: the survivor never walks up to them, so they stop inside the
		# gun's reach (a screamer at 300 px outranged a pistol on a dark
		# floor, a shotgun or a flamer and held the floor forever).
		if keep > 0.0 and not manual:
			keep = minf(keep, GameState.weapon_range() * FloorMap.reach_mult() * HOLD_IN_REACH)
		z.hold = keep > 0.0 and z.position.distance_to(hero.position) <= keep and FloorMap.line_clear(z.position, hero.position)
		var way := FloorMap.path(z.position, dest)
		z.goal = way[0]
		if way.size() > 1:
			z.reach = 0.0
			if z.position.distance_to(way[0]) < 6.0:
				z.goal = way[1]
		_check_stuck(z, delta)


## Safety net for any zombie that keeps walking but gets nowhere (a path
## that flips between two doors, a corner it can't get round): far from
## the survivor and within STUCK_RADIUS of the same spot for STUCK_TIME, it
## leaves and the horde sends another one from a far room instead. The
## boss is never swapped. In idle mode the survivor never moves, so a stuck
## zombie would otherwise hold the floor forever.
const STUCK_TIME := 6.0
## Idle: ranged zombies stop at this share of the gun's reach.
const HOLD_IN_REACH := 0.85
const STUCK_RADIUS := 40.0
const STUCK_NEAR := 250.0


func _check_stuck(z: Zombie, delta: float) -> void:
	if z.is_boss or z.state != Zombie.State.CHASE or z.hold or z.current_speed() <= 0.0 \
			or z.position.distance_to(hero.position) < STUCK_NEAR:
		z.stuck_anchor = Vector2.INF
		z.stuck_t = 0.0
		return
	if z.stuck_anchor == Vector2.INF or z.position.distance_to(z.stuck_anchor) > STUCK_RADIUS:
		z.stuck_anchor = z.position
		z.stuck_t = 0.0
		return
	z.stuck_t += delta
	if z.stuck_t < STUCK_TIME:
		return
	stuck_swaps += 1
	z.retreat()
	if siege_on:
		_siege_queue += 1
	elif not in_boss:
		_reserve += 1
		_reinforce()


## Zombies swapped out by _check_stuck (tests / bot).
var stuck_swaps := 0


## A crowd keeps its shape: zombies closer than their bodies allow ease
## apart (never into walls), so a horde fans out at the cover instead
## of stacking on one spot.
func _separate_zombies(delta: float) -> void:
	var zs := _zombies()
	var n := zs.size()
	for i in n:
		var a: Zombie = zs[i]
		for j in range(i + 1, n):
			var b: Zombie = zs[j]
			var need := (48.0 if a.is_boss else 27.0) + (48.0 if b.is_boss else 27.0)
			need *= 0.5
			var d := b.position - a.position
			var dist := d.length()
			if dist >= need:
				continue
			var dir := d / dist if dist > 0.01 else Vector2.from_angle(float(i * 7 + j))
			var push := minf((need - dist) * 0.5, SEPARATE_SPEED * delta)
			var wa := 0.0 if a.is_boss else (0.5 if not b.is_boss else 1.0)
			var wb := 0.0 if b.is_boss else (0.5 if not a.is_boss else 1.0)
			var pa := a.position - dir * push * wa * 2.0
			var pb := b.position + dir * push * wb * 2.0
			if wa > 0.0 and FloorMap.walkable(pa):
				a.position = pa
			if wb > 0.0 and FloorMap.walkable(pb):
				b.position = pb


func _alert(z: Zombie, spread := true) -> void:
	if z.is_alert():
		return
	var ambush := z.lurking
	z.alert()
	# It calls the ones near it (they don't call further: no chain across
	# the whole floor).
	if spread:
		for o in _zombies():
			if o != z and not o.is_alert() and not o.lurking and o.position.distance_to(z.position) <= Balance.ALERT_SPREAD \
					and FloorMap.line_clear(o.position, z.position):
				_alert(o, false)
	Sfx.play("zombie_alert", -3.0 if ambush else -8.0)
	if ambush:
		DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -60), "크아악!", Color("ff3a40"), true)
		if z.position.distance_to(hero.position) < 400.0:
			_shake = maxf(_shake, 6.0)
	else:
		DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -50), "!", Color("ff3a40"), true)


func _on_zombie_attack(z: Zombie) -> void:
	if down_t >= 0.0:
		return
	if not z.alive or _lured(z) or (_hide_left > 0.0 and not z.is_boss):
		return
	var dmg := Balance.zombie_damage(GameState.stage) * Balance.ZOMBIE_DMG_MULT * float(Balance.ZOMBIE_KINDS[z.kind]["dmg"])
	if z.is_boss:
		dmg = Balance.boss_damage(GameState.stage) * float(Balance.boss_type(GameState.stage)["atk"])
	elif danger:
		dmg *= float(Balance.DANGER["dmg"])
	for w in walls:
		if w.deployed and not w.broken and z.position.distance_to(w.front_point(z.position)) < 20.0:
			w.take_damage(dmg * z.wall_mult)
			return
	if _wall_standing() and at_camp() and z.kind != "crawler":
		# Fighting from behind standing cover (crawlers get under it).
		dmg *= 1.0 - Balance.WALL_COVER_REDUCTION
	dmg *= GameState.damage_taken_mult(z.lunge > 0.0)
	_hero_hp -= dmg
	hero.hurt()
	Sfx.play("hurt")
	Settings.buzz(40)
	_shake = maxf(_shake, 5.0)
	DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -60), Balance.format_num(dmg), Color("ff6b6b"))
	if _hero_hp <= 0.0:
		_on_hero_down()


var _wall_popup_at := -10.0


func _on_wall_broke(w: Wall) -> void:
	Sfx.play("shield_break")
	if siege_on and not _wall_standing():
		announce("실드 붕괴!", Color("ff5a60"))
	_shake = 10.0
	var now := Time.get_ticks_msec() / 1000.0
	if now - _wall_popup_at < 0.5:
		return  # several pieces at once: one caption
	_wall_popup_at = now
	DamagePopup.spawn(_fx_layer, w.position + Vector2(0, -50), "실드 붕괴!", Color("ffb4b4"), true)
	_shake = 10.0


# --- Outpost (fixed defenses) -------------------------------------------------
# The defenses are not skills: when the survivor settles in to fight, the
# outpost is set up around them, fitted to the floor plan. The barricade
# faces where the zombies come from, the wire goes across the doorway or
# passage they come through, the turret stands beside the survivor against
# the nearest wall, and mines go on the routes in. Levels are bought with
# gold in the 진지 menu; everything built works all the time.

var _mine_spots: Array[Vector2] = []
## The floor's camp: the entrance spot every floor starts from. The
## outpost stands there for the whole floor; the survivor falls back to
## it (idle mode walks back on its own).
var _camp := Vector2.ZERO
## Where outpost placement measures from (the camp, or the survivor for
## a thrown decoy).
var _origin := Vector2.ZERO
const CAMP_RADIUS := 70.0


func at_camp() -> bool:
	return hero.position.distance_to(_camp) <= CAMP_RADIUS


## Builds the camp's outpost facing the way the zombies come in.
func _build_camp() -> void:
	_pack_gear()
	_camp = FloorMap.START_SPOT
	_origin = _camp
	_deploy_gear(Vector2.UP)
var _mine_rearm: Array[float] = []
var _wire_layer: Node2D


## Set the 진지 up around the survivor from the camp board, turned so the
## board's front faces the busiest way in. A piece whose cell falls in a
## wall or on top of another piece is left out on this floor.
func _deploy_gear(dir: Vector2, keep_drones := false) -> void:
	_clear_pieces(keep_drones)
	var routes := _approach_routes()
	var main := dir
	# A new floor turns the 진지 toward the busiest way in; where the survivor
	# stopped on his own it faces the zombie (or way) he came to.
	if not routes.is_empty() and not keep_drones:
		main = routes[0]["dir"]
	_threat_dir = main
	var rot := Vector2.UP.angle_to(main)
	var taken: Array[Vector2] = [_origin]
	for cell in _camp_cells():
		var key: String = GameState.camp_layout[cell]
		# Drones are not cells: their number comes from the drone grade (below).
		# Wire and mine cells set nothing out any more: they are drone
		# abilities now (전기 충격 / 미사일, 이드 12-23).
		if key == "turret" or key == "wire" or key == "mine":
			continue
		var spot := Balance.camp_spot(GameState.formation, cell)
		var want: Vector2 = _origin + Vector2(spot["pos"]).rotated(rot)
		var p := _fit(want, _origin)
		# Pulled in by a map wall: keep it if it still clears the survivor.
		if p.distance_to(_origin) < Balance.CAMP_CELL * 0.9:
			continue
		var crowded := false
		for o in taken:
			if o.distance_to(p) < Balance.CAMP_CELL * 0.7:
				crowded = true
		if crowded:
			continue
		taken.append(p)
		match key:
			"wall":
				var w := Wall.new()
				w.half_width = Balance.CAMP_CELL / 2.0
				w.broke.connect(_on_wall_broke.bind(w))
				_entities.add_child(w)
				walls.append(w)
				w.position = p
				# Each piece faces away from the survivor.
				w.rotation = rot + float(spot["face"])
				w.deployed = true
	var tlv := int(GameState.defenses.get("turret", 0))
	var n_drones := Balance.drone_count(tlv)
	if turrets.size() != n_drones:
		for t in turrets:
			t.queue_free()
		turrets.clear()
		for i in n_drones:
			var t := Turret.new()
			_entities.add_child(t)
			turrets.append(t)
			t.position = _drone_fit(_origin + Balance.drone_spot(GameState.formation, i).rotated(rot), _origin)
			t.aim_angle = main.angle()
			t.deployed = true
	# Drones keep their slot as an offset from the survivor and follow him.
	for i in turrets.size():
		turrets[i].level = tlv
		turrets[i].set_meta("off", Balance.drone_spot(GameState.formation, i).rotated(rot))
		turrets[i].set_meta("spot", Balance.drone_spot(GameState.formation, i))
	_form_ang = rot
	if "campdbg" in OS.get_cmdline_user_args():
		for w in walls:
			print("CAMP wall ", (w.position - _origin).rotated(-rot))
		for w in wires:
			print("CAMP wire ", (w.position - _origin).rotated(-rot))
		for t in turrets:
			print("CAMP turret ", (t.position - _origin).rotated(-rot))
		for m in _mine_spots:
			print("CAMP mine ", (m - _origin).rotated(-rot))
		print("CAMP rot ", rad_to_deg(rot), " origin ", _origin)
	_sync_defenses()
	_refill_walls()
	_deployed_sig = _camp_sig()


## Formation cells whose kind is built, front rows first.
func _camp_cells() -> Array[String]:
	var out: Array[String] = []
	var layout: Dictionary = GameState.camp_layout
	for cell in layout:
		if int(GameState.defenses.get(layout[cell], 0)) > 0:
			out.append(cell)
	# Front rows first, so the pieces that matter most get the room.
	out.sort_custom(func(a, b): return Balance.camp_cell(a).y < Balance.camp_cell(b).y)
	return out


## What the deployed 진지 was built from; when it changes (board edited,
## a kind built, a new cell opened) the camp is set up again.
var _deployed_sig := ""


func _camp_sig() -> String:
	var parts: Array[String] = []
	for cell in _camp_cells():
		parts.append(cell + "=" + str(GameState.camp_layout[cell]))
	parts.append("drones=%d" % Balance.drone_count(int(GameState.defenses.get("turret", 0))))
	return ",".join(parts)


## The standing wall piece a zombie at p has to break through first.
func _blocking_wall(p: Vector2) -> Wall:
	var best: Wall = null
	var best_d := INF
	for w in walls:
		if w.blocks(p):
			var d := w.position.distance_to(p)
			if d < best_d:
				best_d = d
				best = w
	return best


func _wall_standing() -> bool:
	for w in walls:
		if w.deployed and not w.broken:
			return true
	return false


## True when the camp stands on the street right outside the front door.
func _camp_at_door() -> bool:
	return FloorMap.ENTRANCE != Vector2.INF and _origin.distance_to(FloorMap.ENTRANCE) < 200.0


func _clear_pieces(keep_drones := false) -> void:
	for n in walls:
		n.queue_free()
	for n in wires:
		n.queue_free()
	if not keep_drones:
		for n in turrets:
			n.queue_free()
		turrets.clear()
		_missiles.clear()
	walls.clear()
	wires.clear()
	for m in _mines():
		m.queue_free()
	_mine_spots.clear()
	_mine_rearm.clear()


func _pack_gear() -> void:
	_end_decoy()
	_clear_pieces()
	_deployed_sig = ""


## Ways in to the survivor, busiest first: for each room with zombies
## still in it, the path from the survivor toward it. Each entry has the
## first step's direction, the path and a mine spot along it.
func _approach_routes() -> Array:
	var weight := {}
	for z in _zombies():
		var r := FloorMap.room_of(z.position)
		weight[r] = weight.get(r, 0) + 1
	var by_dir := {}
	for room in weight:
		var c: Vector2 = FloorMap.ROOMS[room].get_center() if room >= 0 else _origin + Vector2.UP * 300.0
		var way := FloorMap.path(_origin, c)
		if way.is_empty():
			continue
		var first: Vector2 = way.back()
		for w in way:
			if w.distance_to(_origin) > 20.0:
				first = w
				break
		var d := (first - _origin).normalized()
		if d == Vector2.ZERO:
			continue
		# Routes leaving the same way share one entry.
		var k := roundi(d.angle() / (PI / 6.0))
		if not by_dir.has(k):
			by_dir[k] = {"dir": d, "way": way, "w": 0}
		by_dir[k]["w"] += int(weight[room])
	var out: Array = by_dir.values()
	out.sort_custom(func(a, b): return a["w"] > b["w"])
	for r in out:
		r["mine"] = _along(r["way"], 170.0)
	return out


## The point this far along a path from the survivor (on clear floor).
func _along(way: Array, dist: float) -> Vector2:
	var p := _origin
	var left := dist
	for q in way:
		var seg: float = p.distance_to(q)
		if seg >= left:
			return _fit(p + (q - p).normalized() * left, p)
		left -= seg
		p = q
	return _fit(p, _origin)


## Clear floor (inside the map, off furniture) at p, with room to spare.
func _clear_spot(p: Vector2, pad: float) -> bool:
	if not FloorMap.walkable(p):
		return false
	for f in FloorMap.FURNITURE:
		if float(f[2]) >= 0.05 and (f[1] as Rect2).grow(pad).has_point(p):
			return false
	return true


## p if it is clear floor, else the clear point nearest to it toward home.
func _fit(p: Vector2, home: Vector2) -> Vector2:
	for i in 8:
		var q := p.lerp(home, i / 8.0)
		if _clear_spot(q, 14.0):
			return q
	return home


# --- Agent skills (bottom-left buttons) ------------------------------------------

## Seconds until each skill is ready again, and focus fire's time left.
var skill_cd := {"grenade": 0.0, "aid": 0.0, "decoy": 0.0, "focus": 0.0, "hide": 0.0}
var _hide_left := 0.0
var _hide_reveal := 0.0
var _decoy_left := 0.0
var _decoy_pos := Vector2.ZERO
var _decoy_node: Node2D
var _focus_left := 0.0
## 돌격 6-piece set: seconds of faster fire left after a kill.
var _rush_left := 0.0


func skill_unlocked(key: String) -> bool:
	return GameState.max_stage >= int(Balance.AGENT_SKILLS[key]["unlock"])


## 0..1 of the cooldown still to run (1 = just cast), for the button.
func skill_cooldown_ratio(key: String) -> float:
	return clampf(skill_cd[key] / (float(Balance.AGENT_SKILLS[key]["cd"]) * GameState.skill_cd_mult()), 0.0, 1.0)


func skill_active(key: String) -> bool:
	return (key == "focus" and _focus_left > 0.0) or (key == "hide" and _hide_left > 0.0)


func can_cast(key: String) -> bool:
	return skill_unlocked(key) and skill_cd[key] <= 0.0 and skill_blocked(key) == ""


## Why a ready skill can't be used here ("" when it can).
func skill_blocked(key: String) -> String:
	# No hint on screen: finding a dark corner is the player's job; the
	# button simply does nothing anywhere else.
	if key == "hide" and _hide_left <= 0.0 and _hide_spot_near() == Vector2.INF:
		return "no_spot"
	return ""


## Tapped on its button, or used by the survivor in idle mode.
func cast_skill(key: String) -> bool:
	if not can_cast(key):
		return false
	match key:
		"grenade":
			var at := _grenade_target()
			if at == Vector2.INF:
				return false
			_throw_grenade(at)
		"decoy":
			_throw_decoy()
		"hide":
			_start_hide()
		"focus":
			_focus_left = Balance.FOCUS_TIME
			DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -80), "집중 사격!", Color("ff6b6b"), true)
		"aid":
			var heal := _hero_hp_max * Balance.AID_HEAL
			_hero_hp = minf(_hero_hp + heal, _hero_hp_max)
			DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -80), "+" + Balance.format_num(heal), Color("7ee08a"), true)
	skill_cd[key] = float(Balance.AGENT_SKILLS[key]["cd"]) * GameState.skill_cd_mult()
	skill_cast.emit(key)
	return true


## Seconds between shots right now (focus fire doubles the rate).
func mag_size() -> int:
	return Balance.mag_size(GameState.weapon, int(GameState.equip["gloves"]))


## Reload button: top up a part-empty magazine (not while hiding).
func reload_now() -> void:
	if ammo < mag_size() and reload_left <= 0.0 and not hiding():
		_start_reload()


func _start_reload() -> void:
	if reload_left > 0.0:
		return
	reload_left = Balance.reload_time(GameState.weapon, int(GameState.equip["gloves"])) * GameState.reload_mult()
	if mag_size() > 2:
		Sfx.play("reload")  # single-shot guns reload after every round: no caption spam
		DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -80), "재장전", Color(0.85, 0.85, 0.87))


## Empty magazine: reload by itself. A part-empty one only on the
## reload button (reload_now). A new gun or a bigger magazine starts full.
func _process_reload(delta: float) -> void:
	var key := GameState.weapon + str(GameState.equip["gloves"])
	if key != _mag_key:
		_mag_key = key
		ammo = mag_size()
		reload_left = 0.0
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			reload_left = 0.0
			ammo = mag_size()
	var r := 1.0 - reload_left / (Balance.reload_time(GameState.weapon, int(GameState.equip["gloves"])) * GameState.reload_mult()) if reload_left > 0.0 else 0.0
	var a := float(ammo) / float(maxi(mag_size(), 1))
	if not is_equal_approx(r, hero.reload_ratio) or not is_equal_approx(a, hero.ammo_ratio):
		hero.reload_ratio = r
		hero.ammo_ratio = a
		hero.queue_redraw()


func _fire_interval() -> float:
	var i := GameState.fire_interval() / (Balance.FOCUS_RATE if _focus_left > 0.0 else 1.0)
	if _rush_left > 0.0:
		i /= 1.0 + Balance.SET_RUSH_RATE
	var w := GameState.weapon_info()
	if w.has("spin_from"):
		# Light machine gun: starts slow, winds up while it keeps firing.
		i *= lerpf(float(w["spin_from"]) / float(w["interval"]), 1.0, _spin)
	return i


func _process_skills(delta: float) -> void:
	for k in skill_cd:
		skill_cd[k] = maxf(skill_cd[k] - delta, 0.0)
	_focus_left = maxf(_focus_left - delta, 0.0)
	if _decoy_left > 0.0:
		_decoy_left -= delta
		if _decoy_left <= 0.0:
			_end_decoy()
	if manual:
		return
	# Idle mode: the survivor uses them when they pay off.
	if can_cast("aid") and _hero_hp < _hero_hp_max * 0.45:
		cast_skill("aid")
	var near := 0
	var alert := 0
	for z in _zombies():
		if z.is_alert():
			alert += 1
			if z.position.distance_to(hero.position) < 190.0 and not z.is_boss:
				near += 1
	if can_cast("decoy") and (near >= 3 or (near >= 2 and _hero_hp < _hero_hp_max * 0.6)):
		cast_skill("decoy")
	if can_cast("grenade") and _grenade_target() != Vector2.INF:
		cast_skill("grenade")
	if can_cast("focus") and (alert >= 3 or in_boss):
		cast_skill("focus")


## Where a grenade does the most: the alert zombie in reach with the most
## others around it (two or more, or the boss). INF when not worth it.
func _grenade_target() -> Vector2:
	var best := Vector2.INF
	var best_n := 0
	for z in _zombies():
		if not z.is_alert() or not _can_see(z, Balance.GRENADE_RANGE):
			continue
		var n := 0
		for o in _zombies():
			if o.is_alert() and o.position.distance_to(z.position) <= Balance.GRENADE_RADIUS:
				n += 3 if o.is_boss else 1
		if n > best_n:
			best_n = n
			best = z.position
	return best if best_n >= 2 or (manual and best_n >= 1) else Vector2.INF


func _throw_grenade(at: Vector2) -> void:
	var g := Polygon2D.new()
	g.polygon = PackedVector2Array([Vector2(-5, 0), Vector2(0, -5), Vector2(5, 0), Vector2(0, 5)])
	g.color = Color(0.7, 0.75, 0.6)
	g.position = hero.position
	_fx_layer.add_child(g)
	var t := g.create_tween()
	t.tween_property(g, "position", at, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void:
		g.queue_free()
		_blast(at, Balance.GRENADE_RADIUS, GameState.attack_power() * Balance.GRENADE_MULT, "수류탄"))


## An explosion: everything in the radius takes the hit.
func _blast(at: Vector2, radius: float, dmg: float, label: String) -> void:
	mine_exploded.emit(at)
	Explosion.spawn(_fx_layer, at, radius)
	_shake = maxf(_shake, 9.0)
	DamagePopup.spawn(_fx_layer, at + Vector2(0, -60), label + " " + Balance.format_num(dmg), Color("ffb347"), true)
	_blast_kill = true
	for z in _zombies():
		if z.position.distance_to(at) <= radius:
			var was_boss := z.is_boss
			if z.take_hit(dmg):
				_on_zombie_dead(z, was_boss)
	_blast_kill = false
	if in_boss:
		_emit_boss_update()
	_noise(at, SHOT_NOISE * 1.3)


## A beeping decoy up the main approach: zombies around it go for it
## instead of the survivor for a few seconds (bosses ignore it).
func _throw_decoy() -> void:
	_origin = hero.position
	var routes := _approach_routes()
	var at := hero.position
	if not routes.is_empty():
		at = _along(routes[0]["way"], Balance.DECOY_THROW)
	else:
		var dir := Vector2.UP
		for z in _zombies():
			if z.is_alert():
				dir = (z.position - hero.position).normalized()
				break
		at = hero.position + dir * Balance.DECOY_THROW
	at = _fit(at, hero.position)
	_end_decoy()
	_decoy_pos = at
	_decoy_left = Balance.DECOY_TIME
	var d := Node2D.new()
	d.position = hero.position
	var body := Polygon2D.new()
	body.polygon = PackedVector2Array([Vector2(-6, -8), Vector2(6, -8), Vector2(6, 8), Vector2(-6, 8)])
	body.color = Color(0.55, 0.58, 0.6)
	d.add_child(body)
	var led := Polygon2D.new()
	var pts := PackedVector2Array()
	for k in 12:
		pts.append(Vector2.from_angle(TAU * k / 12.0) * 4.0)
	led.polygon = pts
	led.position = Vector2(0, -3)
	led.color = Color("ff3a40")
	d.add_child(led)
	if use_3d:
		# The 3D view draws the beeper itself; the 2D body showed as a
		# grey square on the floor.
		body.visible = false
		led.visible = false
	_fx_layer.add_child(d)
	_decoy_node = d
	var t := d.create_tween()
	t.tween_property(d, "position", at, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var blink := led.create_tween().set_loops()
	blink.tween_property(led, "modulate:a", 0.15, 0.18)
	blink.tween_property(led, "modulate:a", 1.0, 0.18)
	var pulse := d.create_tween().set_loops()
	pulse.tween_interval(0.4)
	pulse.tween_callback(_decoy_ring)
	DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -80), "소음 미끼!", Color("ff6b6b"), true)


## One expanding red ring: the beep zombies hear.
func _decoy_ring() -> void:
	if _decoy_node == null or _decoy_left <= 0.0:
		return
	var ring := Line2D.new()
	var pts := PackedVector2Array()
	for k in 33:
		pts.append(Vector2.from_angle(TAU * k / 32.0) * 10.0)
	ring.points = pts
	ring.width = 1.5
	ring.default_color = Color(1, 0.23, 0.25, 0.8)
	ring.position = _decoy_pos
	_fx_layer.add_child(ring)
	var t := ring.create_tween().set_parallel()
	t.tween_property(ring, "scale", Vector2.ONE * 7.0, 0.7)
	t.tween_property(ring, "modulate:a", 0.0, 0.7)
	t.chain().tween_callback(ring.queue_free)


## Hiding: flashlight off, crouched, no shots. Lasts longer with quieter
## boots and suit; moving, or a zombie stumbling right onto the survivor,
## ends it.
## Room corners and the sides of big furniture: where a survivor can
## press into the dark.
var _hide_spots: Array[Vector2] = []


## Now and then an item lies in one of the floor's rooms (not the
## entrance): walk over it to pick it up.
var loot_pos := Vector2.INF


func _place_loot() -> void:
	loot_pos = Vector2.INF
	if in_boss or randf() >= Balance.MAP_LOOT_CHANCE or FloorMap.ROOMS.size() < 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rooms := []
	for i in FloorMap.ROOMS.size():
		if i != FloorMap.START and i != FloorMap.HALL:
			rooms.append(i)
	if rooms.is_empty():
		return
	var p := FloorMap.random_spot(rooms[rng.randi() % rooms.size()], rng)
	if FloorMap.walkable(p):
		loot_pos = p


func _process_loot() -> void:
	if loot_pos == Vector2.INF or hero.position.distance_to(loot_pos) > Balance.LOOT_PICKUP:
		return
	loot_pos = Vector2.INF
	GameState.loot_item(GameState.random_drop(GameState.stage, false))


func _find_hide_spots() -> void:
	_hide_spots.clear()
	var k := Balance.HIDE_SPOT_INSET
	for i in FloorMap.ROOMS.size():
		if i == FloorMap.START:
			continue
		var r: Rect2 = FloorMap.ROOMS[i]
		for c in [r.position + Vector2(k, k), Vector2(r.end.x - k, r.position.y + k), Vector2(r.position.x + k, r.end.y - k), r.end - Vector2(k, k)]:
			_add_hide_spot(c)
	for f in FloorMap.FURNITURE:
		if float(f[2]) < 0.05 or int(f[0]) == FloorMap.START:
			continue
		var fr: Rect2 = f[1]
		var big: Rect2 = fr.grow(k)
		for c in [big.position, Vector2(big.end.x, big.position.y), Vector2(big.position.x, big.end.y), big.end]:
			_add_hide_spot(c)


func _add_hide_spot(p: Vector2) -> void:
	if not _clear_spot(p, 10.0):
		return
	for q in _hide_spots:
		if q.distance_to(p) < 40.0:
			return
	_hide_spots.append(p)


## A spot is usable while its room is dark (not yet cleared or lit).
func _spot_dark(p: Vector2) -> bool:
	var room := FloorMap.room_of(p)
	return room >= 0 and (not room_cleared(room) or FloorMap.HAZARD == "blackout") and room != FloorMap.START


## The hiding spot the survivor stands at (INF when none).
func _hide_spot_near() -> Vector2:
	for p in _hide_spots:
		if p.distance_to(hero.position) <= Balance.HIDE_SPOT_RANGE and _spot_dark(p):
			return p
	return Vector2.INF


func _start_hide() -> void:
	var spot := _hide_spot_near()
	if spot != Vector2.INF:
		var t := hero.create_tween()
		t.tween_property(hero, "position", spot, 0.25).set_trans(Tween.TRANS_SINE)
	# Manual control from here (no auto fighting), but the outpost stays up.
	manual = true
	_manual_idle = 0.0
	_route.clear()
	var quiet := clampf(STEP_NOISE / step_noise(), 1.0, Balance.HIDE_TIME_MAX / Balance.HIDE_TIME)
	_hide_left = Balance.HIDE_TIME * quiet
	_hide_reveal = Balance.HIDE_REVEAL_COVER
	_target = null
	aim_locked = false
	hero.running = false
	for z in _zombies():
		z.remove_meta("search_t")
	DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -80), "숨는 중...", Color("b8c0d0"), true)


func hiding() -> bool:
	return _hide_left > 0.0


func _end_hide(found: bool) -> void:
	if _hide_left <= 0.0:
		return
	_hide_left = 0.0
	if found:
		DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -80), "발각!", Color("ff3a40"), true)
		_shake = maxf(_shake, 5.0)


func _process_hiding(delta: float) -> void:
	_hide_left -= delta
	_manual_idle = 0.0
	hero.in_cover = true
	hero.running = false
	if _touching and stick.length() > 0.25:
		_end_hide(false)
	elif _hide_left <= 0.0:
		_hide_left = 0.0
		DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -80), "다시 움직인다", Color("b8c0d0"), true)


## Beside a wall or a piece of furniture.
func _near_cover(p: Vector2) -> bool:
	for a in 8:
		var probe := p + Vector2.from_angle(TAU * a / 8.0) * Balance.HIDE_COVER_DIST
		if not FloorMap.walkable(probe) or not FloorMap.line_clear(p, probe):
			return true
	return false


## A chaser that lost the survivor walks to where it last saw them,
## stops short, looks around, and gives up. Too close and it finds them.
func _search_for_hidden(z: Zombie, delta: float) -> void:
	var d := z.position.distance_to(hero.position)
	if d < _hide_reveal and z.alive:
		_end_hide(true)
		_alert(z)
		return
	if not z.is_alert():
		return
	var to_hero := hero.position - z.position
	var stop := hero.position - to_hero.normalized() * Balance.HIDE_SEARCH_STOP
	if d <= Balance.HIDE_SEARCH_STOP + 14.0:
		# Stands and looks around (stun only holds it still).
		z.stun(0.12)
		var t := float(z.get_meta("search_t", 0.0)) + delta
		z.set_meta("search_t", t)
		z.target_hint = z.position + Vector2.from_angle(t * 2.5) * 40.0
		if t >= Balance.HIDE_SEARCH_TIME:
			z.remove_meta("search_t")
			z.calm()
			DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -50), "?", Color("b8c0d0"), true)
		return
	var way := FloorMap.path(z.position, stop)
	z.goal = way[0]
	z.reach = 0.0
	if way.size() > 1 and z.position.distance_to(way[0]) < 6.0:
		z.goal = way[1]


func _end_decoy() -> void:
	_decoy_left = 0.0
	if _decoy_node != null:
		_decoy_node.queue_free()
		_decoy_node = null


## True while this zombie is drawn to the decoy.
func _lured(z: Zombie) -> bool:
	return _decoy_left > 0.0 and not z.is_boss and z.position.distance_to(_decoy_pos) <= Balance.DECOY_RADIUS


# --- Drones follow the survivor (이드 12-23) ---------------------------------
# The drones fly with the survivor; the shields fold away while he walks off
# and open again in the formation wherever he stops. Drones never cut through
# walls: a slot that a wall hides is pulled in toward him, and a drone that
# lost sight of its slot flies along his trail instead.

## Seconds the survivor must stand still before the 진지 opens where he is.
const FOLLOW_SETTLE := 0.8
const DRONE_SPEED := 420.0
## How fast a drone changes its velocity (px/s²): eases into and out of moves.
const DRONE_ACCEL := 1100.0
## Drones keep off the survivor's head (px).
const DRONE_HERO_GAP := 44.0
## Farther than this from him for 1.5 s, a drone rejoins from behind him.
const DRONE_LEASH := 300.0
var _form_ang := 0.0
var _hero_vel := Vector2.ZERO
var _drone_hero_last := Vector2.ZERO
var _time_alive := 0.0
## Drones keep at least this far apart (px).
const DRONE_GAP := 58.0
var _still := 0.0
var _trail: Array[Vector2] = []
var _zap_cd := 0.0
var _missile_cd := 0.0
var _missiles: Array[Dictionary] = []


## A drone slot near home that home can see (never behind a wall or in one).
func _drone_fit(p: Vector2, home: Vector2) -> Vector2:
	for i in 9:
		var q := p.lerp(home, i / 8.0)
		if _drone_clear(q) and FloorMap.line_clear(home, q):
			return q
	return home


## Where a drone with formation offset off flies beside the survivor: its own
## slot if clear, else the slot swung round or pulled in, never on top of a
## drone already placed (slots pulled in by a wall can meet).
const SLOT_ANGS := [0.0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1, PI]
const SLOT_PULL := [1.0, 0.75, 0.5]


func _drone_slot(off: Vector2, taken: Array[Vector2], tu: Turret = null) -> Vector2:
	var h := hero.position
	var first := Vector2.INF
	# Keep last frame's choice while it still works, so a drone does not hop
	# between slots as the survivor edges along a wall.
	var order: Array[int] = []
	var last := int(tu.get_meta("slot_i", 0)) if tu else 0
	if last >= 0:
		order.append(last)
	for n in SLOT_ANGS.size() * SLOT_PULL.size():
		if n != last:
			order.append(n)
	for n in order:
		var q: Vector2 = h + off.rotated(SLOT_ANGS[n / SLOT_PULL.size()]) * float(SLOT_PULL[n % SLOT_PULL.size()])
		if q.distance_to(h) < DRONE_HERO_GAP or not _drone_clear(q) or not FloorMap.line_clear(h, q):
			continue
		if first == Vector2.INF:
			first = q
		var free := true
		for t in taken:
			if t.distance_to(q) < DRONE_GAP:
				free = false
				break
		if free:
			if tu:
				tu.set_meta("slot_i", n)
			return q
	if tu:
		tu.set_meta("slot_i", -1)
		# Nowhere free round him: hold where it is unless it fell behind.
		if tu.position.distance_to(h) >= DRONE_HERO_GAP and tu.position.distance_to(h) < 140.0 and FloorMap.line_clear(h, tu.position):
			return tu.position
	# Too tight round him (a corridor): line up behind him on his trail.
	for i in range(_trail.size() - 1, -1, -1):
		var t := _trail[i]
		if t.distance_to(h) < 30.0 or not FloorMap.line_clear(h, t) or not _drone_clear(t):
			continue
		var free := true
		for o in taken:
			if o.distance_to(t) < DRONE_GAP:
				free = false
				break
		if free:
			return t
	return first if first != Vector2.INF else h


## The next point on a walkable way from the drone to the survivor (the
## floor's path finder), refreshed now and then: for when neither its slot
## nor his trail can be seen from where it is.
func _drone_waypoint(tu: Turret, delta: float) -> Vector2:
	var t := float(tu.get_meta("path_t", 0.0)) - delta
	var way: Array = tu.get_meta("path", [])
	if t <= 0.0 or way.is_empty():
		t = 0.4
		way = FloorMap.path(tu.position, hero.position)
	# Drop the points it has reached; head for the farthest one in clear view.
	while way.size() > 1 and tu.position.distance_to(way[0]) < 12.0:
		way.remove_at(0)
	tu.set_meta("path_t", t)
	tu.set_meta("path", way)
	if way.is_empty():
		return hero.position
	for i in range(mini(way.size(), 6) - 1, -1, -1):
		if _drone_path_clear(tu.position, way[i]):
			return way[i]
	return way[0]


## A drone can fly straight from a to b without clipping a wall, a door post
## or a wall's corner (the walk margin round them), a's own spot aside.
func _drone_path_clear(a: Vector2, b: Vector2) -> bool:
	if not FloorMap.line_clear(a, b):
		return false
	var n := maxi(int(a.distance_to(b) / 10.0), 1)
	for i in range(1, n + 1):
		if not FloorMap._open(a.lerp(b, float(i) / n)):
			return false
	return true


## Room for a drone at p: open floor with no wall or piece of rubble within
## a drone's half-width, so it never hangs inside a wall.
func _drone_clear(p: Vector2) -> bool:
	if not _clear_spot(p, 14.0):
		return false
	for d in [Vector2(18, 0), Vector2(-18, 0), Vector2(0, 18), Vector2(0, -18)]:
		if not FloorMap.walkable(p + d):
			return false
	return true


var _drone_check := "dronecheck" in OS.get_cmdline_user_args()
var _dc_t := 0.0
var _dc_bad := 0
var _dc_cross := 0
var _dc_n := 0
var _dc_far := 0.0


func _process_follow(delta: float) -> void:
	_time_alive += delta
	if _drone_hero_last == Vector2.ZERO:
		_drone_hero_last = hero.position
	if _trail.is_empty() or _trail[-1].distance_to(hero.position) > 12.0:
		_trail.append(hero.position)
		if _trail.size() > 40:
			_trail.pop_front()
	# Which way the survivor goes (smoothed), and the formation turned to it:
	# walking, the drones flank and trail him; standing, they face the threat.
	if hero.position.distance_to(_drone_hero_last) > 60.0:
		_hero_vel = Vector2.ZERO  # a new floor: he did not walk there
	elif delta > 0.0:
		_hero_vel = _hero_vel.lerp((hero.position - _drone_hero_last) / delta, minf(delta * 6.0, 1.0))
	_drone_hero_last = hero.position
	var heading := _hero_vel if _hero_vel.length() > 40.0 else _threat_dir
	if heading != Vector2.ZERO:
		_form_ang = lerp_angle(_form_ang, Vector2.UP.angle_to(heading), minf(delta * 2.5, 1.0))
	var goals: Array[Vector2] = []
	var idx := 0
	for tu in turrets:
		idx += 1
		var spot: Vector2 = tu.get_meta("spot", tu.get_meta("off", Vector2.ZERO))
		var want := _drone_slot(spot.rotated(_form_ang), goals, tu)
		goals.append(want)
		# Hovering in place, each drone drifts a little on its own.
		if _hero_vel.length() < 40.0:
			var drift := Vector2(sin(_time_alive * 0.8 + idx * 1.7), cos(_time_alive * 0.6 + idx * 2.3)) * 6.0
			if _drone_clear(want + drift) and FloorMap.line_clear(hero.position, want + drift):
				want += drift
		var goal := want
		var chasing := false
		if not _drone_path_clear(tu.position, want):
			chasing = true
			# Lost sight of its slot round a corner or a door post: follow the
			# survivor's own path through the gap.
			goal = Vector2.INF
			for i in range(_trail.size() - 1, -1, -1):
				if _drone_path_clear(tu.position, _trail[i]):
					goal = _trail[i]
					break
			if goal == Vector2.INF:
				# His trail has gone out of sight too: find the way round.
				goal = _drone_waypoint(tu, delta)
		# Fell far behind for a while (a dead end, a long detour): it rejoins
		# him from behind his back instead of being lost for the floor.
		if tu.position.distance_to(hero.position) > DRONE_LEASH:
			tu.set_meta("lost", float(tu.get_meta("lost", 0.0)) + delta)
		else:
			tu.set_meta("lost", 0.0)
		if float(tu.get_meta("lost", 0.0)) > 1.5:
			tu.set_meta("lost", 0.0)
			var back := hero.position
			for i in range(_trail.size() - 1, -1, -1):
				if _trail[i].distance_to(hero.position) >= 60.0 and FloorMap.line_clear(hero.position, _trail[i]) and _drone_clear(_trail[i]):
					back = _trail[i]
					break
			tu.position = back
			tu.vel = Vector2.ZERO
			goal = want
		# Steer with momentum: speed up and slow down smoothly, swing wide a
		# little on turns; each drone a touch lazier than the one before.
		var to := goal - tu.position
		var d := to.length()
		var was := tu.position
		# Always faster than a running survivor, so it can catch him up.
		var top := maxf(DRONE_SPEED, hero_speed * 1.6) + d * 1.5
		# On the way round a corner it does not brake at each point of the way.
		var want_v := to / d * (top if chasing else minf(top, d * (3.6 - idx * 0.35))) if d > 0.5 else Vector2.ZERO
		tu.vel = tu.vel.move_toward(want_v, DRONE_ACCEL * delta)
		var next := tu.position + tu.vel * delta
		if not _drone_path_clear(tu.position, next):
			# That curve would clip a wall: go straight for the goal, else for
			# the nearest point of his trail it can reach, else hold still.
			next = tu.position
			var outs: Array[Vector2] = [goal]
			for i in range(_trail.size() - 1, -1, -1):
				outs.append(_trail[i])
			for o in outs:
				var q := tu.position.move_toward(o, maxf(tu.vel.length(), maxf(DRONE_SPEED, hero_speed * 1.6)) * delta)
				if _drone_path_clear(tu.position, q):
					next = q
					break
			tu.vel = (next - tu.position) / maxf(delta, 0.001)
		tu.position = next
		if _drone_check and not FloorMap.line_clear(was, tu.position):
			_dc_cross += 1
		if _drone_check:
			_dc_far = maxf(_dc_far, tu.position.distance_to(hero.position))
			_dc_n += 1
			# Walls only: rubble under a hovering drone is fine.
			if not FloorMap._open(tu.position):
				_dc_bad += 1
				print("DRONEWALL f=%d drone=%s hero=%s" % [Engine.get_process_frames(), tu.position.round(), hero.position.round()])
	# On the way to their slots drones can bunch up: nudge them apart.
	for i in turrets.size():
		for j in range(i + 1, turrets.size()):
			var ta: Turret = turrets[i]
			var tb: Turret = turrets[j]
			var gap := tb.position - ta.position
			var dist := gap.length()
			if dist >= DRONE_GAP * 0.9:
				continue
			var dir := gap / dist if dist > 0.5 else Vector2.RIGHT.rotated(float(i) * 2.1)
			var push := dir * (DRONE_GAP * 0.9 - dist) * minf(delta * 10.0, 1.0) * 0.5
			var qa := ta.position - push
			var qb := tb.position + push
			if _drone_clear(qa) and FloorMap.line_clear(ta.position, qa):
				ta.position = qa
			if _drone_clear(qb) and FloorMap.line_clear(tb.position, qb):
				tb.position = qb
	if _drone_check:
		_dc_t += delta
		if _dc_t >= 1.0:
			_dc_t = 0.0
			print("DRONECHECK frames=%d in_wall=%d crossed=%d far=%d hero=%s" % [_dc_n, _dc_bad, _dc_cross, _dc_far, hero.position.round()])
			_dc_far = 0.0
	if walls.is_empty():
		return
	var away := hero.position.distance_to(_camp) > CAMP_RADIUS
	if hero_moving():
		_still = 0.0
		if away:
			for w in walls:
				w.deployed = false
		return
	_still += delta
	if _still < FOLLOW_SETTLE:
		return
	if away:
		_redeploy_at(hero.position)
	else:
		for w in walls:
			w.deployed = true


## Opens the 진지 again around p, keeping the shields' wear (no free refill).
func _redeploy_at(p: Vector2) -> void:
	var ratio := 0.0
	for w in walls:
		ratio += 0.0 if w.broken else w.hp / maxf(w.max_hp, 0.001)
	ratio = ratio / walls.size() if not walls.is_empty() else 1.0
	_camp = p
	_origin = p
	# Face the nearest awake zombie, else the way he was walking.
	var dir := Vector2.ZERO
	var best := INF
	for z in _zombies():
		if z.alive and z.is_alert() and z.position.distance_to(p) < best and FloorMap.line_clear(p, z.position):
			best = z.position.distance_to(p)
			dir = (z.position - p).normalized()
	if dir == Vector2.ZERO and _trail.size() >= 2:
		dir = (_trail[-1] - _trail[maxi(_trail.size() - 4, 0)]).normalized()
	if dir != Vector2.ZERO:
		_threat_dir = dir
	_deploy_gear(_threat_dir, true)
	for w in walls:
		w.hp = w.max_hp * clampf(ratio, 0.05, 1.0)
		w.queue_redraw()


# --- Drone abilities (were the wire and the mines) ---------------------------

## Where the most awake zombies stand together within reach of the survivor
## (and in his sight, so nothing is fired through a wall). INF: nobody.
func _cluster(reach: float, radius: float) -> Vector2:
	var cand: Array[Zombie] = []
	for z in _zombies():
		if z.alive and z.is_alert() and not z.lurking and z.position.distance_to(hero.position) <= reach and FloorMap.line_clear(hero.position, z.position):
			cand.append(z)
	var best := Vector2.INF
	var best_n := 0
	for z in cand:
		var n := 0
		for o in cand:
			if o.position.distance_to(z.position) <= radius:
				n += 1
		if n > best_n:
			best_n = n
			best = z.position
	return best


## The drone an ability leaves from: the one nearest the target that can see
## it, else the survivor himself (before any drone is built).
func _drone_from(at: Vector2) -> Vector2:
	var from := hero.position
	var best := INF
	for tu in turrets:
		var d := tu.position.distance_to(at)
		if d < best and FloorMap.line_clear(tu.position, at):
			best = d
			from = tu.position
	return from


## 전기 충격: every few seconds a drone shocks the biggest bunch in reach; they
## crawl along slowed for a while (crawlers stop) and take a jolt.
func _process_zap(delta: float) -> void:
	for z in _zombies():
		if z.zap_left > 0.0:
			z.zap_left -= delta
			z.speed_mult = 0.0 if z.kind == "crawler" else 1.0 - z.zap_slow
		else:
			z.speed_mult = 1.0
	var lv := int(GameState.defenses["wire"])
	if lv <= 0:
		return
	_zap_cd -= delta
	if _zap_cd > 0.0:
		return
	var at := _cluster(Balance.ZAP_RANGE, Balance.ZAP_RADIUS)
	if at == Vector2.INF:
		_zap_cd = 0.3
		return
	_zap_cd = Balance.ZAP_EVERY
	drone_ability.emit("zap", _drone_from(at), at)
	if _drone_check:
		print("ABILITY %s frame=%d" % ["zap", Engine.get_process_frames()])
	var dmg := _hero_dps() * Balance.wire_ratio(lv) * Balance.ZAP_SLOW_SEC
	for z in _zombies():
		if z.alive and z.position.distance_to(at) <= Balance.ZAP_RADIUS:
			z.zap_left = Balance.ZAP_SLOW_SEC
			z.zap_slow = Balance.wire_slow(lv)
			if z.take_dot(dmg):
				_on_zombie_dead(z, z.is_boss)


## 미사일: a drone fires at the biggest bunch in reach; it bursts there after
## a short flight with the old mine's blast.
func _process_missiles(delta: float) -> void:
	var lv := int(GameState.defenses["mine"])
	for m in _missiles.duplicate():
		m["t"] = float(m["t"]) + delta
		if float(m["t"]) >= Balance.MISSILE_FLIGHT:
			_missiles.erase(m)
			_blast(m["to"], Balance.MINE_RADIUS, GameState.attack_power() * Balance.mine_mult(maxi(lv, 1)), "펑!")
	if lv <= 0:
		return
	_missile_cd -= delta
	if _missile_cd > 0.0:
		return
	var at := _cluster(Balance.MISSILE_RANGE, Balance.MINE_RADIUS * 0.8)
	if at == Vector2.INF:
		_missile_cd = 0.4
		return
	_missile_cd = Balance.missile_every(GameState.formation)
	_missiles.append({"to": at, "t": 0.0})
	drone_ability.emit("missile", _drone_from(at), at)
	if _drone_check:
		print("ABILITY %s frame=%d" % ["missile", Engine.get_process_frames()])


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
	for tu in turrets:
		if tu.level <= 0 or not tu.deployed:
			continue
		var z := _flank_threat(tu)
		if z == null:
			continue
		var aim := _aim_point(z)
		tu.turn_towards(aim, delta)
		tu.timer += delta
		if tu.timer >= Balance.TURRET_INTERVAL:
			tu.timer = 0.0
			tu.kick()
			Sfx.play("drone_shot")
			var dmg := _hero_dps() * Balance.turret_ratio(tu.level) * Balance.TURRET_INTERVAL * Balance.drone_fire_share(GameState.formation, tu.level)
			Bullet.fire(_fx_layer, view.turret_muzzle(tu) if view else tu.muzzle(), aim, _on_bullet_hit.bind(z, dmg, false, false))


## The turret watches the flanks: a zombie well off the survivor's line of
## fire comes first, otherwise the nearest one in reach.
func _flank_threat(tu: Turret) -> Zombie:
	var best: Zombie = null
	var best_score := INF
	for z in _zombies():
		var d := z.position.distance_to(tu.position)
		if d > Balance.TURRET_RANGE or z.lurking or not z.is_alert() or not FloorMap.line_clear(tu.position, z.position):
			continue
		var off := absf(_threat_dir.angle_to(z.position - tu.position))
		var score := d * (0.4 if off > 0.9 else 1.0)
		if z == _target:
			score *= 1.5
		if score < best_score:
			best_score = score
			best = z
	if best == null and in_boss and boss != null and boss.alive and boss.position.distance_to(tu.position) <= Balance.TURRET_RANGE and FloorMap.line_clear(tu.position, boss.position):
		best = boss
	return best


func _mines() -> Array[Mine]:
	var out: Array[Mine] = []
	for c in _ground_fx.get_children():
		if c is Mine:
			out.append(c)
	return out


# --- Direct control ----------------------------------------------------------

## Touching the battle field takes over; letting go hands back to idle
## mode a few seconds later (unless direct control is locked on).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed and _stick_draw.visible and mb.position.distance_to(UiKit.STICK_CENTER) < STICK_GRAB:
			# The fixed stick: a press off-centre already steers that way.
			_touching = true
			_stick_origin = UiKit.STICK_CENTER
			stick = ((mb.position - UiKit.STICK_CENTER) / STICK_RADIUS).limit_length(1.0)
			if stick.length() < 0.15:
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
	if ui_covered:
		return
	var o := UiKit.STICK_CENTER
	var a := 1.0 if _touching else 0.7
	_stick_draw.draw_circle(o, STICK_BASE, Color(0.04, 0.04, 0.05, 0.45))
	_stick_draw.draw_arc(o, STICK_BASE, 0.0, TAU, 64, Color(1, 1, 1, 0.75 * a), 4.0, true)
	_stick_draw.draw_arc(o, STICK_RADIUS * STICK_RUN_FROM, 0.0, TAU, 40, Color(1, 1, 1, 0.12), 2.0)
	# Four small arrows on the rim.
	for k in 4:
		var d := Vector2.RIGHT.rotated(k * PI / 2.0)
		var tip := o + d * (STICK_BASE - 14.0)
		var side := d.orthogonal() * 10.0
		_stick_draw.draw_colored_polygon(PackedVector2Array([tip, tip - d * 12.0 + side, tip - d * 12.0 - side]), Color(1, 1, 1, 0.6 * a))
	var run := stick.length() >= STICK_RUN_FROM
	var knob := Color(0.88, 0.13, 0.16, 0.85) if run else Color(0.95, 0.95, 0.96, 0.85 * a)
	_stick_draw.draw_circle(o + stick * STICK_RADIUS, 36.0, knob)


## A gun or armor piece dropped: name it in its grade colour.
func _on_item_dropped(it: Dictionary, kept: bool) -> void:
	var g := int(it["grade"])
	var t := "%s %s" % [Balance.GRADE_LETTERS[g], GameState.item_name(it)]
	if not kept:
		t += " → 고철"
	announce(t, Balance.grade_color(g))


## Steer by the stick, sliding along walls. Returns true while moving.
func _move_manual(delta: float) -> bool:
	var amount := stick.length()
	if amount < 0.12:
		hero.running = false
		return false
	var run := amount >= STICK_RUN_FROM or not _tour.is_empty()
	var speed := RUN_SPEED if run else SNEAK_SPEED * clampf(amount / STICK_RUN_FROM, 0.4, 1.0)
	speed *= float(GameState.suit_info()["speed"]) * FloorMap.speed_at(hero.position) * GameState.move_speed_mult()
	if _since_shot < 0.6:
		speed *= float(GameState.weapon_info().get("move_mult", 1.0))
	if in_acid(hero.position):
		speed *= Balance.ACID_SLOW
	var step := stick.normalized() * speed * delta
	var p := hero.position
	if FloorMap.walkable(p + step):
		p += step
	elif RuinMap.active():
		# Walls stand at any angle here: slide along whatever is in the way.
		for a in [0.45, -0.45, 0.9, -0.9, 1.3, -1.3]:
			var side := step.rotated(a) * cos(a)
			if FloorMap.walkable(p + side):
				p += side
				break
	elif FloorMap.walkable(p + Vector2(step.x, 0)):
		p.x += step.x
	elif FloorMap.walkable(p + Vector2(0, step.y)):
		p.y += step.y
	hero.position = p
	hero.running = true
	hero.in_cover = false
	_running = run
	Guide.note_moved()
	return true


var _running := false


## How far the survivor's steps carry right now.
func _footstep_noise() -> float:
	return step_noise() * pow(maxf(hero_speed, 1.0) / SNEAK_SPEED, Balance.STEP_NOISE_POWER)


# --- Survivor --------------------------------------------------------------

## A loud sound: every zombie that hears it charges.
func _noise(at: Vector2, loudness: float) -> void:
	if start_grace > 0.0:
		return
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
	# In range and in plain sight (no wall between): a target, whichever
	# room it stands in (a zombie just past a door used to be ignored).
	return true


## Target lock: the current target stays locked while it lives, is
## within LOCK_KEEP_MULT of the gun's range, and has not been out of sight
## for longer than LOCK_LOS_GRACE. Moving (even running away) keeps it.
func _lock_holds(delta: float) -> bool:
	var z := _target
	if z == null or not is_instance_valid(z) or not z.alive or z.lurking:
		return false
	var reach := GameState.weapon_range() * FloorMap.reach_mult() * Balance.LOCK_KEEP_MULT
	if z.position.distance_to(hero.position) > reach:
		return false
	if FloorMap.line_clear(hero.position, z.position):
		_lock_lost = 0.0
	else:
		_lock_lost += delta
		if _lock_lost > Balance.LOCK_LOS_GRACE:
			return false
	return true


## Zoomed in, a locked target at the edge of the gun's reach can be off
## screen: a small red arrow at the screen edge points to it.
func _draw_edge_arrow() -> void:
	if ui_covered:
		return
	var z := _target
	if z == null or not is_instance_valid(z) or not z.alive or _hide_left > 0.0:
		return
	var sp := to_screen(z.position)
	var box := Rect2(Vector2(24, AREA_TOP + 24), Vector2(720 - 48, 1130 + UiKit.EXTRA_H - AREA_TOP - 24))
	if box.has_point(sp):
		return
	var c := to_screen(hero.position)
	var d := (sp - c).normalized()
	# Where the line from the survivor to the target leaves the box.
	var t := INF
	if d.x != 0.0:
		t = minf(t, ((box.end.x if d.x > 0.0 else box.position.x) - c.x) / d.x)
	if d.y != 0.0:
		t = minf(t, ((box.end.y if d.y > 0.0 else box.position.y) - c.y) / d.y)
	var tip := c + d * t
	var side := d.orthogonal()
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 150.0)
	_edge_arrow.draw_colored_polygon(PackedVector2Array([tip, tip - d * 26.0 + side * 13.0, tip - d * 26.0 - side * 13.0]),
		Color(0.95, 0.15, 0.17, 0.9 * pulse))


## Red corner brackets around the locked target.
func _draw_lock() -> void:
	var z := _target
	if z == null or not is_instance_valid(z) or not z.alive or _hide_left > 0.0:
		return
	var c := _aim_point(z) + Vector2(0, 6)
	var r := 26.0 * z.scale.x * (1.6 if z.is_boss else 1.0)
	r *= 1.0 + 0.08 * sin(Time.get_ticks_msec() / 120.0)
	var col := Color(1.0, 0.16, 0.18, 0.95 if aim_locked else 0.6)
	var k := r * 0.45
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := c + Vector2(sx * r, sy * r)
			_lock_mark.draw_line(corner, corner - Vector2(sx * k, 0), col, 3.0, true)
			_lock_mark.draw_line(corner, corner - Vector2(0, sy * k), col, 3.0, true)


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
			if z.kind == "spitter" or z.kind == "screamer" or z.crouch > 0.0:
				d *= 0.3  # the laser goes for the dangerous ones first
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
		for w in walls:
			w.repair(delta)
	_hero_hp = minf(_hero_hp + _hero_hp_max * (Balance.HERO_REGEN_PER_SEC + GameState.opt("regen")) * delta, _hero_hp_max)
	hero.hp_ratio = _hero_hp / _hero_hp_max
	visited[FloorMap.room_of(hero.position)] = true
	if not _lock_holds(delta):
		_target = _closest_threat()
		_lock_lost = 0.0
		aim_locked = false
	var alert_count := 0
	for z in _zombies():
		if z.is_alert():
			alert_count += 1
	if _hide_left > 0.0:
		_process_hiding(delta)
		return
	if manual:
		_process_manual(delta)
		return
	# Idle waits where it stands and never moves on its own (이드: in idle
	# mode the survivor must not walk by itself, not even out of acid).
	if _target != null:
		_calm = 0.0
		# Idle: the gear is set up once, toward the first threat, and then
		# stays where it stands until the survivor moves on.
		_fighting = true
		hero.running = false
		hero.in_cover = true
		var on := _swing_aim(_target, delta)
		_attack_timer += delta
		if _attack_timer >= _fire_interval() and not hero.firing and on and reload_left <= 0.0:
			_attack_timer = 0.0
			_fire_at(_target)
		return
	# Idle mode: hold this spot with the gear set out; the floor's zombies
	# come out to it a few at a time (see _wake_zombies).
	_calm += delta
	hero.running = false
	hero.in_cover = true
	_attack_timer = minf(_attack_timer + delta, _fire_interval())
	var coming := _nearest_charger()
	if coming != null:
		# Out of reach still: face it, gear toward it, wait for range.
		_swing_aim(coming, delta)


func _room_has_zombies(room: int) -> bool:
	for z in _zombies():
		if z.home_room == room:
			return true
	return false


## Direct control: the player walks, the survivor still aims and fires
## on their own. Gear is set out only while standing still.
var _tour_pause := 0.0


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
			if "tourpause" in OS.get_cmdline_user_args():
				_tour_pause = 2.5
		stick = d.normalized() if d.length() >= 8.0 else Vector2.ZERO
		if _tour_pause > 0.0:
			_tour_pause -= delta
			stick = Vector2.ZERO
		_manual_idle = 0.0
	if _flee_debug:
		# Debug "-- flee": walk the rooms with the whole floor awake, so
		# the survivor fights on the move (checks the target lock).
		_flee_t += delta
		if _flee_t > 2.5 and _flee_t - delta <= 2.5:
			for zz in _zombies():
				_alert(zz)
	var moving := _move_manual(delta)
	if moving:
		if _target == null:
			hero.aim_angle = lerp_angle(hero.aim_angle, stick.angle(), minf(delta * 8.0, 1.0))
	if not _touching and not manual_locked:
		_manual_idle += delta
		if _manual_idle >= MANUAL_TIMEOUT:
			set_manual(false)
	if _target == null:
		_calm += delta
		return
	_calm = 0.0
	var dir := (_target.position - hero.position).normalized()
	hero.in_cover = not moving and at_camp()
	var on := _swing_aim(_target, delta)
	_attack_timer += delta
	if _attack_timer >= _fire_interval() and not hero.firing and on and reload_left <= 0.0:
		_attack_timer = 0.0
		_fire_at(_target)


func _any_at_wall() -> bool:
	for z in _zombies():
		if z.is_at_cover() and _blocking_wall(z.position) != null:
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
	hero.aim_angle = rotate_toward(hero.aim_angle, want, float(Balance.AIM_TURN[GameState.weapon]) * GameState.aim_mult() * delta)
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
	var w := GameState.weapon_info()
	hero.shoot()
	Sfx.play("shot_" + GameState.weapon)
	ammo -= 1
	if ammo <= 0:
		_start_reload()
	_since_shot = 0.0
	var from := view.hero_muzzle() if view else hero.muzzle_position()
	if w.has("cone"):
		_flame_tick(z, w)
	elif w.has("blast"):
		_lob_grenade(from, z, w)
	else:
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
			var dmg := _round_dmg(t) * (GameState.crit_mult() if crit else 1.0)
			var to := _aim_point(t)
			if pellets > 1:
				to += Vector2(randf_range(-10, 10), randf_range(-8, 8))
			Bullet.fire(_fx_layer, from, to, _on_bullet_hit.bind(t, dmg, crit, true, w.has("pierce")))
		if w.has("pierce"):
			_pierce(z, w)
		_shake = maxf(_shake, 2.0 if pellets == 1 else 5.0)
		if w.has("pierce"):
			_shake = maxf(_shake, 6.0)
	_noise(hero.position, float(Balance.GUN_NOISE[GameState.weapon]) * GameState.shot_noise_mult())


## One round's damage against z (before a headshot): attack, gun, trait,
## boss bonus.
func _round_dmg(t: Zombie) -> float:
	var dmg := GameState.attack_power() * Balance.shot_mult(GameState.weapon) * randf_range(0.9, 1.1)
	dmg *= _trait_mult(t)
	dmg *= GameState.counter_mult(t.is_boss)
	if not t.is_alert() and not t.is_boss:
		dmg *= GameState.set_ambush_mult()
	if _god:
		dmg *= 6.0  # debug screenshots: late kinds fall in a few shots
	if t.is_boss:
		dmg *= GameState.boss_damage_mult()
	return dmg


## Sniper: the round goes on through up to `pierce` zombies standing
## behind the target on the same line (weaker), riot shields or not.
func _pierce(first: Zombie, w: Dictionary) -> void:
	var dir := (first.position - hero.position).normalized()
	var reach := GameState.weapon_range()
	var behind: Array = []
	for o in _zombies():
		if o == first:
			continue
		var v := o.position - hero.position
		var along := v.dot(dir)
		if along <= hero.position.distance_to(first.position) or along > reach:
			continue
		if absf(v.cross(dir)) > 22.0 * o.scale.x or not FloorMap.line_clear(first.position, o.position):
			continue
		behind.append([along, o])
	behind.sort_custom(func(a, b): return a[0] < b[0])
	for k in mini(int(w["pierce"]), behind.size()):
		var o: Zombie = behind[k][1]
		var dmg := _round_dmg(o) * float(w["pierce_mult"])
		Bullet.fire(_fx_layer, _aim_point(first), _aim_point(o), _on_bullet_hit.bind(o, dmg, false, true, true))


## Flamethrower: one tick burns every zombie in the cone in front.
func _flame_tick(z: Zombie, w: Dictionary) -> void:
	var reach := GameState.weapon_range()
	var half := deg_to_rad(float(w["cone"]))
	var aim := hero.aim_angle
	_flame_fx(aim, reach, half)
	for o in _zombies():
		var v := o.position - hero.position
		if v.length() > reach + 14.0 * o.scale.x or absf(angle_difference(aim, v.angle())) > half:
			continue
		if not FloorMap.line_clear(hero.position, o.position):
			continue
		if Balance.zombie_fireproof(o.kind):
			if randf() < 0.15:
				DamagePopup.spawn(_fx_layer, _aim_point(o) + Vector2(0, -40), "불 안 통함", Color("ffb347"))
			continue
		var dmg := _round_dmg(o)
		_burns[o] = float(w["burn_time"])
		var was_boss := o.is_boss
		if randf() < 0.25:
			DamagePopup.spawn(_fx_layer, _aim_point(o) + Vector2(randf_range(-10, 10), -40), Balance.format_num(dmg), Color("ffb347"))
		# No stagger or knock-back per tick (that would pin them in place).
		o.alert()
		o.flash = 0.6
		if o.take_dot(dmg):
			_on_zombie_dead(o, was_boss)
	if in_boss:
		_emit_boss_update()


## A short-lived fan of flame in front of the muzzle (a few flat
## polygons; cheap on phones).
func _flame_fx(aim: float, reach: float, half: float) -> void:
	var from := view.hero_muzzle() if view else hero.muzzle_position()
	var p := Polygon2D.new()
	var pts := PackedVector2Array([Vector2.ZERO])
	var n := 6
	var r := reach * randf_range(0.85, 1.0)
	for k in n + 1:
		var a := aim - half * 0.8 + half * 1.6 * k / n
		pts.append(Vector2.from_angle(a) * r * randf_range(0.8, 1.0))
	p.polygon = pts
	p.position = from
	p.color = Color(1.0, randf_range(0.45, 0.6), 0.15, 0.55)
	var core := Polygon2D.new()
	core.polygon = PackedVector2Array([Vector2.ZERO, Vector2.from_angle(aim - half * 0.35) * r * 0.55, Vector2.from_angle(aim) * r * 0.7, Vector2.from_angle(aim + half * 0.35) * r * 0.55])
	core.color = Color(1.0, 0.9, 0.5, 0.7)
	p.add_child(core)
	_fx_layer.add_child(p)
	var t := p.create_tween()
	t.tween_property(p, "modulate:a", 0.0, 0.2)
	t.tween_callback(p.queue_free)


func _process_gun_state(delta: float) -> void:
	_since_shot += delta
	var w := GameState.weapon_info()
	if w.has("spin_time"):
		if _since_shot < 0.8 and reload_left <= 0.0:
			_spin = minf(_spin + delta / float(w["spin_time"]), 1.0)
		else:
			_spin = maxf(_spin - delta * 1.5, 0.0)
	else:
		_spin = 0.0
	_process_burns(delta)


## Burning zombies keep losing health for a few seconds.
func _process_burns(delta: float) -> void:
	if _burns.is_empty():
		return
	var w: Dictionary = Balance.WEAPONS["flame"]
	var per_sec := GameState.attack_power() * float(w["burn_dps"])
	for o in _burns.keys():
		if not is_instance_valid(o) or not o.alive:
			_burns.erase(o)
			continue
		_burns[o] = float(_burns[o]) - delta
		if float(_burns[o]) <= 0.0:
			_burns.erase(o)
			continue
		var was_boss: bool = o.is_boss
		if o.take_dot(per_sec * delta * (GameState.boss_damage_mult() if was_boss else 1.0)):
			_burns.erase(o)
			_on_zombie_dead(o, was_boss)


## Grenade pistol: the round arcs (over riot shields) and bursts where
## the target stands; damage falls off to half at the edge.
func _lob_grenade(from: Vector2, z: Zombie, w: Dictionary) -> void:
	var at := z.position
	var g := Polygon2D.new()
	g.polygon = PackedVector2Array([Vector2(-4, 0), Vector2(0, -4), Vector2(4, 0), Vector2(0, 4)])
	g.color = Color(0.55, 0.6, 0.45)
	g.position = from
	_fx_layer.add_child(g)
	var dist := from.distance_to(at)
	var time := clampf(dist / 650.0, 0.18, 0.5)
	var t := g.create_tween()
	t.tween_method(func(k: float) -> void:
		g.position = from.lerp(at, k) + Vector2(0, -sin(k * PI) * dist * 0.35), 0.0, 1.0, time)
	t.tween_callback(func() -> void:
		g.queue_free()
		# Too close: the round hardly arms (half damage), so it is never useless.
		_gl_burst(at, float(w["blast"]) * GameState.blast_mult(), 0.5 if dist < float(w["min_range"]) else 1.0))


func _gl_burst(at: Vector2, radius: float, scale := 1.0) -> void:
	mine_exploded.emit(at)
	Explosion.spawn(_fx_layer, at, radius)
	_shake = maxf(_shake, 7.0)
	for o in _zombies():
		var d := o.position.distance_to(at)
		if d > radius:
			continue
		var dmg := _round_dmg(o) * lerpf(1.0, 0.5, d / radius) * scale
		DamagePopup.spawn(_fx_layer, _aim_point(o) + Vector2(0, -40), Balance.format_num(dmg), Color("ffb347"))
		var was_boss := o.is_boss
		if o.take_hit(dmg, at):
			_on_zombie_dead(o, was_boss)
	if in_boss:
		_emit_boss_update()


## The equipped gun's trait against this zombie.
func _trait_mult(z: Zombie) -> float:
	var bonus := 0.5 * GameState.trait_scale()
	match GameState.weapon:
		"smg":
			return 1.0 + bonus if z.kind == "runner" else 1.0
		"rifle":
			if z.is_boss:
				return 1.0 + bonus * Balance.RIFLE_BOSS_SHARE
			return 1.0 + bonus if z.kind == "brute" else 1.0
		"shotgun":
			var far := clampf(z.position.distance_to(hero.position) / GameState.weapon_range(), 0.0, 1.0)
			return 1.0 - 0.6 * far / GameState.trait_scale()
	return 1.0


func _on_bullet_hit(z: Zombie, dmg: float, crit: bool, from_hero: bool, through_shield := false) -> void:
	if not is_instance_valid(z) or not z.alive:
		return
	var at := _aim_point(z) + Vector2(0, -40)
	if crit:
		DamagePopup.spawn(_fx_layer, at, Balance.format_num(dmg) + "!", Color("ffd84d"), true)
		_shake = 12.0
		_hit_stop(0.07)
	else:
		DamagePopup.spawn(_fx_layer, at, Balance.format_num(dmg), Color.WHITE if from_hero else Color("c8c8cc"))
	_spark(_aim_point(z))
	zombie_hit.emit(z, crit, hero.position if from_hero else turret.position)
	var was_boss := z.is_boss
	if z.kind == "riot" and not through_shield and _shield_faces(z, hero.position if from_hero else turret.position):
		dmg *= 1.0 - float(Balance.ZOMBIE_KINDS["riot"]["shield"])
		DamagePopup.spawn(_fx_layer, at + Vector2(0, -22), "막힘", Color("8fa6d8"))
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
	_stall_t = 0.0
	var stage := GameState.stage
	if z.kind == "bloater":
		_burst(z)
	if z.kind == "brood":
		_brood_burst(z)
	var mult := Balance.BOSS_REWARD_MULT / Balance.HORDE_REWARD if was_boss else float(Balance.ZOMBIE_KINDS[z.kind]["reward"])
	if z.elite != "":
		mult *= Balance.ELITE_REWARD
	if z.spawned:
		mult *= Balance.BROOD_CHILD_REWARD
	if danger and not was_boss:
		mult *= float(Balance.DANGER["reward"])
	var gold_gain := Balance.kill_gold(stage) * mult
	if GameState.set_rush():
		_rush_left = Balance.SET_RUSH_TIME
	_loot_popup(z.position + Vector2(0, -30), gold_gain, 0)
	Sfx.play("zombie_die")
	Sfx.play("coin")
	GameState.add_rewards(Balance.kill_exp(stage) * mult, gold_gain, true)
	# Codex: the first kill of a kind adds it to the 도감.
	var entry := z.kind
	if was_boss:
		entry = "boss_final" if z.is_final else ("boss_tank" if z.boss_kind == Balance.BOSS_TANK["name"] else "boss_charger")
	var first := GameState.codex_kills(entry) == 0
	GameState.record_kill(entry)
	if first:
		DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -70), "도감 등록 · " + Balance.codex_name(entry), Color("ff8a8e"))
	if z.elite != "":
		if GameState.codex_kills("elite") == 0:
			DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -96), "도감 등록 · 변이 엘리트", Color("d58cff"))
		GameState.record_kill("elite")
		if _rng.randf() < Balance.ELITE_GEAR_CHANCE:
			GameState.loot_item(GameState.random_drop(stage, false))
	if _target == z:
		_target = null
	if was_boss:
		_end_boss(true)
		announce("층 클리어!", Color("e8e8e8"))
		_reset_delay = 1.6
	elif z.spawned:
		pass  # a brood's crawlers don't count toward the floor
	else:
		GameState.register_kill()
		var got := GameState.zombie_drop(stage, float(Balance.DANGER["reward"]) if danger else 1.0)
		if got > 0:
			_loot_popup(z.position + Vector2(0, -30), 0.0, got)
		if danger and _rng.randf() < float(Balance.DANGER["gear_chance"]):
			GameState.loot_item(GameState.random_drop(stage, false))
			DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -88), "장비 획득!", Color("ffd36a"), true)
		_reinforce()


## A bloater bursts: the survivor (or the barricade in the way) and
## other zombies close by take a heavy hit.
func _burst(z: Zombie) -> void:
	var at := z.position
	var dmg := Balance.zombie_damage(GameState.stage) * Balance.ZOMBIE_DMG_MULT * Balance.BLOATER_BURST_MULT
	Explosion.spawn(_fx_layer, at, Balance.BLOATER_BURST_RADIUS)
	_shake = maxf(_shake, 7.0)
	if at.distance_to(hero.position) <= Balance.BLOATER_BURST_RADIUS:
		var cover := _blocking_wall(at)
		if cover != null:
			cover.take_damage(dmg)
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


## After a rebirth: the new run starts on a fresh floor at full health.
func restart_run() -> void:
	in_boss = false
	boss = null
	_target = null
	_boss_delay = 0.0
	_reset_delay = 0.0
	for k in skill_cd:
		skill_cd[k] = 0.0
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	_refill_walls()
	_new_floor()
	boss_ended.emit(false)


func _on_hero_down() -> void:
	if down_t >= 0.0:
		return
	if _god:
		_hero_hp = _hero_hp_max  # debug: never falls
		return
	hero_down.emit()
	_shake = 10.0
	down_t = 0.0
	_down_done = false
	if _down_from == GameState.stage:
		_down_times += 1
	else:
		_down_times = 1
	_down_from = GameState.stage
	_down_boss = in_boss
	_touching = false
	stick = Vector2.ZERO
	# The 2D hp bar and aim ring go; the 3D body plays its fall.
	hero.visible = false
	_build_down_layer()


## Survivor down (이드: the jump to the restart was abrupt). Real seconds:
## the fall plays in slow motion while the screen darkens, then black with
## a short result card (the retreat happens behind it), then the new floor
## fades in. A tap on the card skips the wait.
const DOWN_FALL := 1.3
const DOWN_FADE := 0.5
const DOWN_HOLD := 1.6
const DOWN_IN := 0.6
## Seconds since the survivor went down (real time); -1 = not down.
var down_t := -1.0
var _die_debug := 0.0 if "die" in OS.get_cmdline_user_args() else -1.0
var _down_done := false
var _down_from := 1
var _down_boss := false
var _down_layer: CanvasLayer
var _down_dim: ColorRect
var _down_card: Control
## What the backpack lost on the last fall (shown on the down card).
var _down_lost := {}


func is_down() -> bool:
	return down_t >= 0.0


func _build_down_layer() -> void:
	if _down_layer == null:
		_down_layer = CanvasLayer.new()
		_down_layer.layer = 50
		add_child(_down_layer)
		_down_dim = ColorRect.new()
		_down_dim.size = Vector2(720, AREA_BOTTOM)
		_down_dim.mouse_filter = Control.MOUSE_FILTER_STOP
		_down_dim.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and _down_done:
				down_t = maxf(down_t, DOWN_FALL + DOWN_FADE + DOWN_HOLD))
		_down_layer.add_child(_down_dim)
	_down_dim.color = Color(0.08, 0.0, 0.0, 0.0)
	_down_dim.visible = true
	if _down_card:
		_down_card.queue_free()
		_down_card = null


func _down_card_build() -> void:
	var c := VBoxContainer.new()
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_theme_constant_override("separation", 14)
	c.size = Vector2(720, AREA_BOTTOM)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := UiKit.label("쓰러졌다", 64, UiKit.ACCENT)
	var to := maxi(1, _down_from - 1)
	var line := UiKit.label("스테이지 %s  →  %s" % [Balance.stage_label(_down_from), Balance.stage_label(to)], 30, UiKit.WHITE)
	if to == _down_from:
		line.text = "스테이지 %s 다시 수색" % Balance.stage_label(to)
	var hint := weak_spot()
	var tip_t := "보스는 더 강해진 뒤 다시 도전해요" if _down_boss else "가방과 캐릭터에서 강해질 수 있어요"
	if hint != "":
		tip_t = hint
	if _down_times >= 3:
		tip_t = "여기서 %d번째 · %s" % [_down_times, tip_t]
	var tip := UiKit.label(tip_t, 24, Color("ffd36b") if hint != "" else UiKit.DIM)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(640, 0)
	var tap := UiKit.label("화면을 누르면 바로 시작", 20, Color(1, 1, 1, 0.35))
	var lines: Array = [t, line]
	if not _down_lost.is_empty():
		lines.append(UiKit.label("배낭 절반을 잃었다  " + pack_text(_down_lost), 26, Color("ffb070")))
	lines.append_array([tip, tap])
	for l in lines:
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(l)
	c.modulate.a = 0.0
	_down_layer.add_child(c)
	_down_card = c


## The one thing most worth growing after a fall, or "" (bug hunt 12-26:
## the same line ten falls in a row tells a stuck player nothing).
static func weak_spot() -> String:
	var gs := GameState
	if gs.stat_points > 0:
		return "캐릭터 포인트 %d개가 남아 있어요" % gs.stat_points
	if not Guide.is_open("bag"):
		return ""
	var bare := 0
	for slot in Balance.ITEM_NAMES:
		if not gs.worn_item(slot).is_empty():
			continue
		for it in gs.items:
			if str(it["kind"]) == slot:
				bare += 1
				break
	if bare > 0:
		return "가방에 안 입은 방어구가 있어요 (%d부위)" % bare
	var gun := gs.worn_item("gun")
	var gun_r := 1.0 if gun.is_empty() else float(gun["level"]) / maxf(gs.item_cap(gun), 1.0)
	var arm_n := 0
	var arm_r := 0.0
	for slot in Balance.ITEM_NAMES:
		var it := gs.worn_item(slot)
		if not it.is_empty():
			arm_n += 1
			arm_r += float(it["level"]) / maxf(gs.item_cap(it), 1.0)
	arm_r = arm_r / arm_n if arm_n > 0 else 1.0
	var drone_r := 1.0
	if Guide.is_open("camp"):
		# Drone levels grow with gold like the gun's, so set them side by side.
		drone_r = minf(1.0, float(gs.defenses["wall"]) / maxf(float(gun.get("level", 1)), 1.0))
	var low := minf(gun_r, minf(arm_r, drone_r))
	if low >= 0.95:
		return "등급이 높은 장비를 합성해 보세요"
	if low == gun_r:
		return "총기 레벨이 가장 낮아요 · 가방에서 레벨 업 (Lv.%d/%d)" % [int(gun["level"]), gs.item_cap(gun)]
	if low == arm_r:
		return "방어구 레벨이 가장 낮아요 · 가방에서 레벨 업"
	return "드론·실드가 가장 약해요 · 드론에서 올려요"


## Returns true while the down sequence holds the battle.
func _process_down(delta: float) -> bool:
	if down_t < 0.0:
		return false
	var real := delta / maxf(Engine.time_scale, 0.01)
	down_t += real
	var r := down_t
	if r < DOWN_FALL:
		# Slow motion that eases back to normal speed as the body lands.
		Engine.time_scale = lerpf(0.3, 1.0, smoothstep(0.0, 1.0, r / DOWN_FALL))
		_down_dim.color.a = 0.45 * smoothstep(0.0, 1.0, r / DOWN_FALL)
	elif r < DOWN_FALL + DOWN_FADE:
		Engine.time_scale = 1.0
		var k := (r - DOWN_FALL) / DOWN_FADE
		_down_dim.color = Color(0.08, 0.0, 0.0).lerp(Color.BLACK, k)
		_down_dim.color.a = lerpf(0.45, 1.0, smoothstep(0.0, 1.0, k))
	elif r < DOWN_FALL + DOWN_FADE + DOWN_HOLD:
		_down_dim.color = Color.BLACK
		if not _down_done:
			_down_done = true
			_retreat_now()
			_down_card_build()
		_down_card.modulate.a = minf(_down_card.modulate.a + real * 4.0, 1.0)
	else:
		if not _down_done:
			_down_done = true
			_retreat_now()
			_down_card_build()
		var k := clampf((r - DOWN_FALL - DOWN_FADE - DOWN_HOLD) / DOWN_IN, 0.0, 1.0)
		_down_dim.color.a = 1.0 - smoothstep(0.0, 1.0, k)
		if _down_card:
			_down_card.modulate.a = 1.0 - minf(k * 2.0, 1.0)
		if k >= 1.0:
			down_t = -1.0
			Engine.time_scale = 1.0
			_down_dim.visible = false
			if _down_card:
				_down_card.queue_free()
				_down_card = null
			return false
		# The new floor is already showing: let it run (grace countdown).
		return false
	# While falling, the zombies keep shuffling but nothing else runs.
	_update_shake(delta)
	_follow(delta)
	if not _down_done:
		_process_zombies(delta)
		_separate_zombies(delta)
	return true


func _retreat_now() -> void:
	var was_boss := in_boss
	in_boss = false
	boss = null
	_target = null
	_boss_delay = 0.0
	_down_lost = GameState.lose_pack() if not GameState.pack_empty() else {}
	siege_on = false
	GameState.retreat_stage()
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	_refill_walls()
	_new_floor()
	hero.visible = true
	if view:
		view.revive_hero()
	if was_boss:
		boss_ended.emit(false)


# --- Boss ------------------------------------------------------------------

func _start_boss() -> void:
	in_boss = true
	_boss_time = Balance.boss_time_limit(GameState.stage)
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	_refill_walls()
	boss = _spawn_zombie(true, _boss_spawn_point())
	_boss_anchor = Vector2.INF
	_boss_still = 0.0
	_boss_unseen = 0.0
	_target = boss
	boss_marks.clear()
	if boss.is_final:
		_final_gap = 2.5
		# Debug "-- fphase=N": start the final boss in phase N.
		for a in OS.get_cmdline_user_args():
			if a.begins_with("fphase="):
				var n := int(a.substr(7))
				if _fdebug:
					boss.max_hp *= 100.0  # long fight for measuring patterns
				boss.hp = boss.max_hp * (0.5 if n == 2 else 0.2 if n == 3 else 1.0)
				_final_gap = 0.8
		_shake = maxf(_shake, 16.0)
		announce("최종 보스 · " + str(boss.boss_kind), Color("ff3a40"))
	else:
		announce("%s형 보스" % boss.boss_kind, Color("ff8a8e"))
	boss_started.emit()
	_emit_boss_update()


## The boss comes out of its lair already on its way: on the path from
## the lair to the survivor, about BOSS_SPAWN_DIST px of walking away from
## them (just off screen), so the wait after a floor is cleared is short
## however big the floor is.
const BOSS_SPAWN_DIST := 460.0


func _boss_spawn_point() -> Vector2:
	var lair := FloorMap.BOSS_SPAWN
	var pts := FloorMap.path(lair, hero.position)
	pts.push_front(lair)
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	if total <= BOSS_SPAWN_DIST:
		return lair
	# Walk from the lair toward the survivor until that far from them.
	var want := total - BOSS_SPAWN_DIST
	var at := lair
	for i in pts.size() - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		if want <= seg:
			at = pts[i].lerp(pts[i + 1], want / maxf(seg, 0.001))
			break
		want -= seg
	if not FloorMap.is_free(at):
		at = FloorMap._nearest_free(at)
	return at


func _process_boss(delta: float) -> void:
	if boss == null or not boss.alive:
		boss_marks.clear()
		return
	if boss.is_final:
		_process_final(delta)
	_watch_boss(delta)
	if _can_see(boss):
		_boss_time -= delta
	_emit_boss_update()
	if _boss_time <= 0.0:
		_end_boss(false)


## Safety net (bug hunt 2026-12-23: on 27 of 480 ruin maps the boss got
## stuck on a corner out of the gun's reach; its timer only runs while it
## is seen, so idle hunting stopped for good). Out of sight and either not
## getting anywhere for BOSS_STUCK_TIME or unseen for BOSS_UNSEEN_MAX, the
## boss comes out at a free spot in plain sight of the survivor, inside the
## gun's reach. The survivor never moves (idle rule).
const BOSS_STUCK_TIME := 5.0
const BOSS_UNSEEN_MAX := 20.0
const BOSS_STUCK_RADIUS := 25.0
var _boss_anchor := Vector2.INF
var _boss_still := 0.0
var _boss_unseen := 0.0
## Times the boss was brought in by _watch_boss (tests / bug hunt).
var boss_moves := 0


func _watch_boss(delta: float) -> void:
	if _can_see(boss) or boss.leap > 0.0 or boss.cast > 0.0:
		_boss_unseen = 0.0
		_boss_still = 0.0
		_boss_anchor = boss.position
		return
	_boss_unseen += delta
	if _boss_anchor == Vector2.INF or boss.position.distance_to(_boss_anchor) > BOSS_STUCK_RADIUS:
		_boss_anchor = boss.position
		_boss_still = 0.0
	else:
		_boss_still += delta
	if _boss_still < BOSS_STUCK_TIME and _boss_unseen < BOSS_UNSEEN_MAX:
		return
	var at := _boss_entry_spot()
	_boss_still = 0.0
	_boss_unseen = 0.0
	_boss_anchor = Vector2.INF
	if at == Vector2.INF:
		return
	boss_moves += 1
	boss.position = at
	boss.goal = at
	boss.reach = 0.0
	if not boss.is_alert():
		boss.alert()
	Sfx.play("zombie_alert", -2.0)
	_shake = maxf(_shake, 8.0)
	DamagePopup.spawn(_fx_layer, at + Vector2(0, -70), "!", Color("ff3a40"), true)


## A free spot in plain sight of the survivor, inside the gun's reach,
## with a straight walk to them, as close as it can be to the way the boss
## was coming from. INF when there is none.
func _boss_entry_spot() -> Vector2:
	var reach := GameState.weapon_range() * FloorMap.reach_mult()
	var toward := (boss.position - hero.position).normalized()
	if toward == Vector2.ZERO:
		toward = _threat_dir
	var fallback := Vector2.INF
	for k in [0.75, 0.6, 0.45, 0.3]:
		var r: float = maxf(reach * k, 90.0)
		for i in 16:
			var ang := toward.angle() + (float((i + 1) / 2) * (1.0 if i % 2 == 0 else -1.0)) * TAU / 16.0
			var p := hero.position + Vector2.from_angle(ang) * r
			if not FloorMap.is_free(p) or not FloorMap.line_clear(hero.position, p):
				continue
			if FloorMap._grid_clear(p, hero.position):
				return p
			if fallback == Vector2.INF:
				fallback = p
	return fallback


func _emit_boss_update() -> void:
	if boss == null:
		return
	boss_updated.emit(boss.hp / boss.max_hp, maxf(_hero_hp, 0.0) / _hero_hp_max, maxf(_boss_time, 0.0))


func _end_boss(cleared: bool) -> void:
	if _fdebug:
		print("FEND cleared=%s time=%.1f" % [cleared, _boss_time])
	in_boss = false
	boss_marks.clear()
	if cleared:
		GameState.boss_cleared()
		_refill_walls()
	else:
		GameState.boss_failed()
		if boss != null and boss.alive:
			boss.retreat()
		announce("보스 도전 실패", Color("ffb4b4"))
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
		position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake * Settings.shake_mult()
		_shake = move_toward(_shake, 0.0, delta * 60.0)
	else:
		position = Vector2.ZERO


# --- Kind skills (zombie variety) -------------------------------------------

var _blast_kill := false
var _god := "god" in OS.get_cmdline_user_args()
var _fdebug := "fdebug" in OS.get_cmdline_user_args()
## Acid puddles on the floor: {"at": Vector2, "t": seconds left}.
var acid_pools: Array[Dictionary] = []
## Acid blobs in the air: {"from", "to", "t" (0..1), "wall": bool}.
var spits: Array[Dictionary] = []


func elite_chance() -> float:
	if "elite" in OS.get_cmdline_user_args():
		return 0.5
	return Balance.elite_chance(GameState.stage)


func in_acid(p: Vector2) -> bool:
	for a in acid_pools:
		if p.distance_to(a["at"]) <= Balance.ACID_RADIUS:
			return true
	return false


## The riot shield faces this point (shots from it are blocked).
func _shield_faces(z: Zombie, from: Vector2) -> bool:
	var face := z.heading()
	if face.length() < 1.0:
		face = hero.position - z.position
	return absf(face.angle_to(from - z.position)) <= Balance.SHIELD_ANGLE


func _process_specials(delta: float) -> void:
	var busy := _hide_left > 0.0 or start_grace > 0.0
	for z in _zombies():
		if z.is_boss or not z.is_alert() or _lured(z):
			z.crouch = 0.0
			continue
		match z.kind:
			"spitter":
				if z.hold and z.skill_cd <= 0.0 and not busy:
					z.skill_cd = Balance.SPIT_EVERY
					_spit(z)
			"screamer":
				if z.scream > 0.0:
					z.scream -= delta
					if z.scream <= 0.0:
						_do_scream(z)
				elif z.skill_cd <= 0.0 and not busy and z.position.distance_to(hero.position) <= Balance.SCREAM_RANGE \
						and FloorMap.line_clear(z.position, hero.position):
					z.scream = Balance.SCREAM_WINDUP
			"leaper":
				_process_leaper(z, delta, busy)
	for sp in spits.duplicate():
		sp["t"] += delta / Balance.SPIT_FLIGHT
		if sp["t"] >= 1.0:
			spits.erase(sp)
			_acid_land(sp)
	for a in acid_pools.duplicate():
		a["t"] -= delta
		if a["t"] <= 0.0:
			acid_pools.erase(a)
	if in_acid(hero.position) and _hero_hp > 0.0:
		_hero_hp -= _hero_hp_max * Balance.ACID_HERO_DPS * GameState.damage_taken_mult(false) * delta
		_acid_tick -= delta
		if _acid_tick <= 0.0:
			_acid_tick = 0.7
			DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -70), "산성!", Color("9cff3a"))
		if _hero_hp <= 0.0:
			_on_hero_down()


var _acid_tick := 0.0


func _spit(z: Zombie) -> void:
	var to := hero.position + Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-14, 14))
	# Behind the camp's barricades the acid splashes on the one in the way
	# (with several 진지 walls, the first wall was checked: acid flew over
	# the right one onto the survivor).
	var cover := _blocking_wall(z.position) if at_camp() else null
	var at_wall := cover != null
	if at_wall:
		to = cover.front_point(z.position)
	z.lean = 1.0
	var t := z.create_tween()
	t.tween_property(z, "lean", 0.0, 0.4)
	spits.append({"from": z.position, "to": to, "t": 0.0, "wall": at_wall, "cover": cover, "dmg": Balance.zombie_damage(GameState.stage) * Balance.ZOMBIE_DMG_MULT * float(Balance.ZOMBIE_KINDS["spitter"]["dmg"])})


func _acid_land(sp: Dictionary) -> void:
	var cover = sp.get("cover")
	if sp["wall"] and cover != null and is_instance_valid(cover) and cover.deployed and not cover.broken:
		(cover as Wall).take_damage(float(sp["dmg"]))  # it eats the barricade instead
	acid_pools.append({"at": sp["to"], "t": Balance.ACID_TIME})


func _do_scream(z: Zombie) -> void:
	z.skill_cd = Balance.SCREAM_COOLDOWN
	DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -80), "끼아아악!", Color("f2f2f2"), true)
	_shake = maxf(_shake, 8.0)
	for o in _zombies():
		if o.is_boss or o.position.distance_to(z.position) > Balance.SCREAM_REACH:
			continue
		if not o.is_alert():
			o.lurking = false
			o.alert()
		o.boost = Balance.SCREAM_BOOST_TIME


func _process_leaper(z: Zombie, delta: float, busy: bool) -> void:
	if z.leap > 0.0:
		z.leap -= delta
		var k := clampf(1.0 - z.leap / Balance.LEAP_TIME, 0.0, 1.0)
		z.position = z.leap_from.lerp(z.leap_to, k)
		if z.leap <= 0.0:
			z.position = z.leap_to
			z.skill_cd = Balance.LEAP_COOLDOWN
			z.lunge = 0.3  # lands like an ambush: the helmet helps
			_shake = maxf(_shake, 6.0)
			_on_zombie_attack(z)
		return
	if z.crouch > 0.0:
		z.crouch -= delta
		z.leap_to = hero.position + (z.position - hero.position).normalized() * 30.0
		if z.crouch <= 0.0:
			z.leap = Balance.LEAP_TIME
			z.leap_from = z.position
			if not FloorMap.walkable(z.leap_to):
				z.leap_to = hero.position
		return
	var d := z.position.distance_to(hero.position)
	if not busy and z.skill_cd <= 0.0 and d >= Balance.LEAP_MIN and d <= Balance.LEAP_MAX \
			and FloorMap.line_clear(z.position, hero.position):
		z.crouch = Balance.LEAP_CROUCH
		z.leap_to = hero.position


## A brood dies: crawlers pour out (fewer when it was blown up).
func _brood_burst(z: Zombie) -> void:
	var n := Balance.BROOD_SPAWN_BLAST if _blast_kill else Balance.BROOD_SPAWN
	DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -60), "크롤러 %d마리!" % n, Color("ff7aa0"), true)
	for i in n:
		var at := z.position + Vector2.from_angle(TAU * i / n + 0.4) * 26.0
		if not FloorMap.walkable(at):
			at = z.position
		var c := _spawn_zombie(false, at, "crawler")
		c.spawned = true
		c.home_room = FloorMap.room_of(at)
		c.alert()


## Debug `showcase`: a few floor zombies stand around the survivor in
## plain sight, already charging (screenshots of each kind's skill).
func _showcase() -> void:
	var zs := _zombies()
	var placed := 0
	for i in 24:
		if placed >= mini(4, zs.size()):
			break
		var a := -PI / 2.0 + (i % 8 - 3.5) * 0.35
		var r := 230.0 + 40.0 * (i / 8)
		var p := hero.position + Vector2.from_angle(a) * r
		if not FloorMap.walkable(p) or not FloorMap.line_clear(hero.position, p):
			continue
		var z: Zombie = zs[placed]
		z.position = p
		z.lurking = false
		z.home_room = FloorMap.room_of(p)
		placed += 1
	for z in zs.slice(placed):
		z.retreat()
	_reserve = 0


# --- Final boss (감염 군주) ----------------------------------------------------
# Readable, learnable patterns (references: telegraph shape language and
# phase design write-ups): every attack is a red circle on the floor that
# fills up before it lands. In manual a player can step out; idle mode
# never moves the survivor, so it takes the hits. Three phases by hp: slam only, then a
# roar that calls zombies + acid barrage, then enraged with a charge.

## Circles on the floor: {"kind", "pts": [Vector2], "r", "t", "total",
## "from", "to"} (from/to for the charge lane).
var boss_marks: Array[Dictionary] = []
var _final_gap := 0.0
var _final_turn := 0
var _charge_hit := false
var _charge_walls: Array = []


func _process_final(delta: float) -> void:
	var b := boss
	var frac := b.hp / b.max_hp
	if b.phase == 1 and frac <= Balance.FINAL_PHASE2:
		_final_phase(2)
	elif b.phase == 2 and frac <= Balance.FINAL_PHASE3:
		_final_phase(3)
	# The charge in flight.
	if b.leap > 0.0:
		b.leap -= delta
		var k := clampf(1.0 - b.leap / Balance.CHARGE_TIME, 0.0, 1.0)
		var at := b.leap_from.lerp(b.leap_to, k)
		if FloorMap.walkable(at):
			b.position = at
		for w in walls:
			if w.deployed and not w.broken and not _charge_walls.has(w) and b.position.distance_to(w.position) <= Balance.CHARGE_RADIUS + 20.0:
				_charge_walls.append(w)  # smashes through the barricade
				w.take_damage(minf(Balance.boss_damage(GameState.stage) * Balance.CHARGE_DMG, w.max_hp * 0.6))
		if not _charge_hit and b.position.distance_to(hero.position) <= Balance.CHARGE_RADIUS + 18.0:
			_charge_hit = true
			_final_hit(Balance.CHARGE_DMG, "돌진!")
		if b.leap <= 0.0:
			b.leap = 0.0
			b.cast = 0.35  # stops to catch its breath: a window to shoot
			_shake = maxf(_shake, 8.0)
	b.cast = maxf(b.cast - delta, 0.0)
	for m in boss_marks.duplicate():
		m["t"] = float(m["t"]) - delta
		if float(m["t"]) <= 0.0:
			boss_marks.erase(m)
			_final_land(m)
	if not boss_marks.is_empty() or b.leap > 0.0 or b.cast > 0.0 or down_t >= 0.0:
		return
	_final_gap -= delta
	if _final_gap > 0.0 or not _can_see(b, 640.0):
		return
	_final_gap = Balance.FINAL_PATTERN_GAP[b.phase - 1]
	var order: Array = [["slam"], ["slam", "barrage"], ["charge", "slam", "barrage"]][b.phase - 1]
	var pick: String = order[_final_turn % order.size()]
	_final_turn += 1
	if pick == "charge" and not _final_charge():
		pick = "slam"
	if pick == "slam":
		boss_marks.append({"kind": "slam", "pts": [hero.position], "r": Balance.SLAM_RADIUS, "t": Balance.SLAM_WINDUP, "total": Balance.SLAM_WINDUP})
		b.cast = Balance.SLAM_WINDUP + 0.2
		DamagePopup.spawn(_fx_layer, b.position + Vector2(0, -110), "내려찍기", Color("ff6b6b"), true)
	elif pick == "barrage":
		var pts: Array = [hero.position]
		for i in Balance.BARRAGE_COUNT - 1:
			for _try in 8:
				var p := hero.position + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(90.0, 150.0)
				if FloorMap.walkable(p):
					pts.append(p)
					break
		for p in pts:
			# Each blob lands a little after the one before.
			var t := Balance.BARRAGE_WINDUP + 0.18 * pts.find(p)
			boss_marks.append({"kind": "barrage", "pts": [p], "r": Balance.BARRAGE_RADIUS, "t": t, "total": t})
		b.cast = 0.7
		b.lean = 1.0
		var tw := b.create_tween()
		tw.tween_property(b, "lean", 0.0, 0.5)
		DamagePopup.spawn(_fx_layer, b.position + Vector2(0, -110), "산성 포격", Color("9cff3a"), true)


## Sets up the charge lane; false when no straight clear line.
func _final_charge() -> bool:
	var b := boss
	var dir := (hero.position - b.position).normalized()
	var near := b.position.distance_to(hero.position)
	# Runs through the survivor and on past them (also from close by).
	var to := Vector2.INF
	for extra in [160.0, 110.0, 70.0]:
		var p: Vector2 = b.position + dir * (near + extra)
		if FloorMap.walkable(p) and FloorMap.line_clear(b.position, p):
			to = p
			break
	if to == Vector2.INF:
		return false
	var len := b.position.distance_to(to)
	var pts: Array = []
	var step := Balance.CHARGE_RADIUS * 1.4
	var n := int(ceil(len / step))
	for i in range(1, n + 1):
		pts.append(b.position.lerp(to, float(i) / n))
	boss_marks.append({"kind": "charge", "pts": pts, "r": Balance.CHARGE_RADIUS, "t": Balance.CHARGE_WINDUP, "total": Balance.CHARGE_WINDUP, "from": b.position, "to": to})
	b.cast = Balance.CHARGE_WINDUP + 0.05
	DamagePopup.spawn(_fx_layer, b.position + Vector2(0, -110), "돌진", Color("ff3a40"), true)
	return true


func _final_land(m: Dictionary) -> void:
	var b := boss
	if b == null or not b.alive:
		return
	if _fdebug:
		print("FINAL land %s phase %d hero_in=%s" % [m["kind"], b.phase, hero.position.distance_to(m["pts"][0]) <= float(m["r"])])
	match String(m["kind"]):
		"slam":
			var at: Vector2 = m["pts"][0]
			_shake = maxf(_shake, 12.0)
			Sfx.play("boom")
			b.lean = 1.0
			var tw := b.create_tween()
			tw.tween_property(b, "lean", 0.0, 0.35)
			if hero.position.distance_to(at) <= float(m["r"]):
				_final_hit(Balance.SLAM_DMG, "내려찍기!")
			for w in walls:
				if w.deployed and not w.broken and w.position.distance_to(at) <= float(m["r"]):
					# Cracks it, never wipes the whole camp in one slam.
					w.take_damage(minf(Balance.boss_damage(GameState.stage) * 0.4, w.max_hp * 0.35))
		"barrage":
			var at: Vector2 = m["pts"][0]
			_shake = maxf(_shake, 5.0)
			if hero.position.distance_to(at) <= float(m["r"]):
				_final_hit(Balance.BARRAGE_DMG, "산성!")
			else:
				# Puddles only where the survivor isn't: idle can't step out.
				acid_pools.append({"at": at, "t": Balance.ACID_TIME})
		"charge":
			b.leap = Balance.CHARGE_TIME
			b.leap_from = b.position
			b.leap_to = m["to"]
			_charge_hit = false
			_charge_walls.clear()


func _final_hit(mult: float, label: String) -> void:
	if _hero_hp <= 0.0 or down_t >= 0.0:
		return
	var dmg := Balance.boss_damage(GameState.stage) * mult * GameState.damage_taken_mult(false)
	if _fdebug:
		print("FINAL hit %s %.0f of %.0f" % [label, dmg, _hero_hp_max])
	_hero_hp -= dmg
	hero.hurt()
	Sfx.play("hurt")
	Settings.buzz(60)
	_shake = maxf(_shake, 9.0)
	DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -70), "%s %s" % [label, Balance.format_num(dmg)], Color("ff4a4a"), true)
	if _hero_hp <= 0.0:
		_on_hero_down()


func _final_phase(n: int) -> void:
	var b := boss
	b.phase = n
	b.cast = 1.0
	boss_marks.clear()
	_final_gap = 1.6
	_shake = maxf(_shake, 14.0)
	Sfx.play("boss")
	Settings.buzz(120)
	DamagePopup.spawn(_fx_layer, b.position + Vector2(0, -130), "크오오오!" if n == 2 else "광폭화!", Color("ff3a40"), true)
	if n == 3:
		b.speed *= Balance.FINAL_RAGE_SPEED
		b.attack_interval *= Balance.FINAL_RAGE_ATTACK
	for i in Balance.FINAL_SUMMON:
		var at := b.position + Vector2.from_angle(TAU * i / Balance.FINAL_SUMMON + 0.3) * 70.0
		if not FloorMap.walkable(at):
			at = FloorMap._nearest_free(at)
		var z := _spawn_zombie(false, at, "runner" if n == 2 else "crawler")
		z.spawned = true
		z.home_room = FloorMap.room_of(at)
		z.alert()


# --- Stakes: 갈림길 / 감염 구역 / 포위전 (이드 chose B, 2026-12-21) ---------------
# The backpack itself lives in GameState (loot_item / secure_pack / lose_pack).

signal cross_opened
signal cross_closed(chose_danger: bool)

## This floor is a 감염 구역 (Balance.DANGER): chosen at the crossroads.
var danger := false
var _danger_stage := -1
## The crossroads card is up; the next floor waits for the choice.
var cross_open := false
var cross_left := 0.0
var _cross_for := -1
## Debug "-- cross": every new stage asks; "-- siege": every boss is a siege.
var _cross_debug := "cross" in OS.get_cmdline_user_args()
var _siege_debug := "siege" in OS.get_cmdline_user_args()

var siege_on := false
var siege_t := 0.0
var siege_wave := 0
var _siege_done := -1
var _siege_queue := 0
var _siege_tick := 0.0


## "123 G · 고철 4 · 장비 2" for a backpack-shaped dict.
static func pack_text(p: Dictionary) -> String:
	var parts: Array[String] = []
	if float(p.get("gold", 0.0)) > 0.0:
		parts.append(Balance.format_num(float(p["gold"])) + " G")
	if int(p.get("scrap", 0)) > 0:
		parts.append("고철 %d" % int(p["scrap"]))
	var n := (p.get("items", []) as Array).size()
	if n > 0:
		parts.append("장비 %d" % n)
	return " · ".join(parts) if not parts.is_empty() else "없음"


func _cross_due() -> bool:
	var st := GameState.stage
	if not GameState.pack_on() or _cross_for == st or in_boss:
		return false
	return Balance.is_cross_stage(st) or _cross_debug


func _open_cross() -> void:
	cross_open = true
	cross_left = Balance.CROSS_WAIT
	_cross_for = GameState.stage
	cross_opened.emit()


func _process_cross(delta: float) -> void:
	if menu_open:
		return  # the card waits under the menu; the countdown resumes after
	cross_left -= delta
	if cross_left <= 0.0:
		choose_road(Settings.cross_danger())


## The crossroads answer (card button or the auto pick): the next floor
## is built for it.
func choose_road(risky: bool) -> void:
	if not cross_open:
		return
	cross_open = false
	danger = risky
	_danger_stage = GameState.stage
	cross_closed.emit(risky)
	_new_floor()


## Floor captions: the 감염 구역 line, and the siege warning one stage ahead.
func _stakes_floor_note(_new_map: bool) -> void:
	if not _fx_layer or not GameState.pack_on():
		return
	var st := GameState.stage
	if danger:
		announce("감염 구역 x%d" % int(Balance.DANGER["reward"]), Color("ff5a60"))
	if Balance.is_siege_stage(st + 1):
		announce("다음 층 포위전", Color("ffb070"))
	elif Balance.is_siege_stage(st):
		announce("포위전 층", Color("ffb070"))


func _siege_due() -> bool:
	var st := GameState.stage
	if _siege_done == st or not GameState.pack_on():
		return false
	return Balance.is_siege_stage(st) or _siege_debug


func _start_siege() -> void:
	siege_on = true
	siege_t = 0.0
	siege_wave = 0
	_siege_queue = 0
	_siege_tick = 0.0
	_behind_told = false
	Sfx.play("boss")
	_shake = maxf(_shake, 8.0)
	announce("포위전 %d초 버티기!" % int(Balance.SIEGE_TIME), Color("ff3a40"))


func siege_time_left() -> float:
	return maxf(Balance.SIEGE_TIME - siege_t, 0.0)


func _process_siege(delta: float) -> void:
	siege_t += delta
	while siege_wave < Balance.SIEGE_WAVES.size() and siege_t >= float(Balance.SIEGE_WAVES[siege_wave]):
		_siege_queue += int(Balance.SIEGE_WAVE_SIZE[siege_wave])
		siege_wave += 1
		if siege_wave > 1:
			Sfx.play("zombie_alert", 0.0)
			_shake = maxf(_shake, 6.0)
			announce("웨이브 %d / %d" % [siege_wave, Balance.SIEGE_WAVES.size()], Color("ff5a60"))
	# The queued zombies come out a few at a time from far rooms.
	_siege_tick -= delta
	if _siege_queue > 0 and _siege_tick <= 0.0:
		_siege_tick = 0.35
		if _zombies().size() < Balance.SIEGE_MAX_ALIVE:
			_siege_queue -= 1
			_siege_spawn()
	if siege_t >= Balance.SIEGE_TIME:
		_end_siege()


func _siege_spawn() -> void:
	# From wave 2 on, part of the horde comes from behind / the sides (any
	# free spot ~400 px away that is not in front), so the 진지 facing the
	# doorway doesn't hold everything (L4D: most mobs come from behind).
	var at := Vector2.INF
	if siege_wave >= 2 and _rng.randf() < SIEGE_BEHIND:
		for i in 12:
			var ang := _threat_dir.angle() + PI + _rng.randf_range(-1.6, 1.6)
			var p := hero.position + Vector2.from_angle(ang) * _rng.randf_range(380.0, 480.0)
			p = p.clamp(Vector2(40, 40), FloorMap.SIZE - Vector2(40, 40))
			if not FloorMap.is_free(p):
				p = FloorMap._nearest_free(p)
			if p.distance_to(hero.position) >= 300.0 and (p - hero.position).dot(_threat_dir) < 0.3 * p.distance_to(hero.position):
				at = p
				break
		if at != Vector2.INF and not _behind_told:
			_behind_told = true
			announce("뒤에서도 온다!", Color("ff3a40"))
	var room := -1
	if at == Vector2.INF:
		var rooms: Array[int] = []
		for r in FloorMap.ROOMS.size():
			if FloorMap.ROOMS[r].get_center().distance_to(hero.position) > 420.0:
				rooms.append(r)
		if rooms.is_empty():
			for r in FloorMap.ROOMS.size():
				rooms.append(r)
		room = rooms[_rng.randi() % rooms.size()]
		at = FloorMap.random_spot(room, _rng)
	var z := _spawn_zombie(false, at)
	z.home_room = room if room >= 0 else FloorMap.room_of(at)
	_alert(z, false)


## Share of wave 2-3 siege zombies that come from behind.
const SIEGE_BEHIND := 0.4
var _behind_told := false


func _end_siege() -> void:
	siege_on = false
	_siege_done = GameState.stage
	_siege_queue = 0
	var bonus := Balance.kill_gold(GameState.stage) * Balance.SIEGE_BONUS_KILLS
	GameState.add_rewards(0.0, bonus, true)
	for z in _zombies():
		z.retreat()
	Sfx.play("clear")
	announce("포위 돌파! +" + Balance.format_num(bonus * (1.0 + GameState.rebirth_bonus("gold"))) + " G", Color("f2c94c"))
	if GameState.auto_boss:
		_boss_delay = 2.0
		announce("보스 좀비 등장!", Color("ff6b70"))

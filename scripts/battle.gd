class_name Battle
extends Node2D
## Top-down street defense. Zombies shamble down the road toward the
## survivor, who holds position behind a barricade and shoots the
## closest zombie automatically. Gold-upgraded defenses help: the wall
## absorbs hits and reduces damage while it stands, barbed wire slows
## and wears zombies down, an auto turret adds fire, mines blow up groups.
## If the survivor falls, the run drops back one stage.

signal boss_started
signal boss_updated(boss_ratio: float, hero_ratio: float, time_left: float)
signal boss_ended(cleared: bool)
signal hero_down
signal mine_exploded(at: Vector2)

## Draw bodies and props in 3D (BattleView3D); the 2D field keeps the
## logic and overlays (bars, numbers, tracers). Set before adding a Battle.
static var use_3d := false

const AREA_TOP := 110.0
const AREA_BOTTOM := 720.0
const ROAD_LEFT := 150.0
const ROAD_RIGHT := 570.0
const SPAWN_Y := AREA_TOP + 70.0
const MAX_ON_FIELD := 6
const SPAWN_GAP := 0.9
const WALL_POS := Vector2(360, 560)
const WIRE_POS := Vector2(360, 485)
const HERO_POS := Vector2(360, 655)
const TURRET_POS := Vector2(205, 668)
const MINE_ZONE := Rect2(ROAD_LEFT + 30, 290, ROAD_RIGHT - ROAD_LEFT - 60, 140)

## The 3D view, when use_3d is on.
var view: BattleView3D
var hero: Hero
var wall: Wall
var wire: BarbedWire
var turret: Turret
var in_boss := false
var boss: Zombie = null

var _entities: Node2D
var _ground_fx: Node2D
var _fx_layer: Node2D
var _attack_timer := 0.0
var _spawn_timer := 0.0
var _mine_timer := 2.0
var _boss_delay := 0.0
var _boss_time := 0.0
var _hero_hp := 1.0
var _hero_hp_max := 1.0
var _shake := 0.0
var _target: Zombie = null
var _spawn_count := 0


func _ready() -> void:
	_ground_fx = Node2D.new()
	add_child(_ground_fx)
	wire = BarbedWire.new()
	wire.position = WIRE_POS
	add_child(wire)
	_entities = Node2D.new()
	_entities.y_sort_enabled = true
	add_child(_entities)

	wall = Wall.new()
	wall.position = WALL_POS
	_entities.add_child(wall)
	wall.broke.connect(_on_wall_broke)
	wall.rebuilt.connect(_on_wall_rebuilt)
	turret = Turret.new()
	turret.position = TURRET_POS
	_entities.add_child(turret)
	hero = Hero.new()
	hero.scale = Vector2.ONE * 1.25
	hero.position = HERO_POS
	hero.in_cover = true
	_entities.add_child(hero)

	_fx_layer = Node2D.new()
	add_child(_fx_layer)

	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	_sync_defenses()
	wall.refill()
	GameState.changed.connect(_sync_defenses)
	GameState.weapon_unlocked.connect(func(key: String) -> void:
		DamagePopup.spawn(_fx_layer, Vector2(360, 380), "새 무기 획득: " + str(Balance.WEAPONS[key]["name"]), Color("ff5a60"), true))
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
	var chapter := Balance.chapter(GameState.stage)
	var tint := Color.from_hsv(fmod(0.05 + (chapter - 1) * 0.13, 1.0), 0.25, 1.0)
	var h := AREA_BOTTOM - AREA_TOP
	draw_rect(Rect2(0, AREA_TOP, 720, h), Color("cfc8bb"))
	draw_rect(Rect2(ROAD_LEFT, AREA_TOP, ROAD_RIGHT - ROAD_LEFT, h), Color("6b6f78"))
	draw_rect(Rect2(ROAD_LEFT - 6, AREA_TOP, 6, h), Color("e9e4da"))
	draw_rect(Rect2(ROAD_RIGHT, AREA_TOP, 6, h), Color("e9e4da"))
	var mid := (ROAD_LEFT + ROAD_RIGHT) / 2.0
	var y := AREA_TOP + 10.0
	while y < AREA_BOTTOM:
		draw_rect(Rect2(mid - 4, y, 8, 34), Color("f2c94c"))
		y += 64.0
	var rng := RandomNumberGenerator.new()
	rng.seed = chapter * 104729
	for i in 7:
		var p := Vector2(rng.randf_range(ROAD_LEFT + 20, ROAD_RIGHT - 20), rng.randf_range(AREA_TOP + 20, AREA_BOTTOM - 20))
		draw_polyline(PackedVector2Array([p, p + Vector2(10, 6), p + Vector2(14, 18), p + Vector2(26, 22)]), Color(0, 0, 0, 0.25), 2.0)
	var roofs: Array[Color] = [Color("d0675a"), Color("5b86c4"), Color("d9b44a"), Color("6fb27a"), Color("c27ba0")]
	for side in 2:
		var x0 := 0.0 if side == 0 else ROAD_RIGHT + 40.0
		var by := AREA_TOP - rng.randf_range(0, 60)
		var k := rng.randi() % roofs.size()
		while by < AREA_BOTTOM:
			var bh := rng.randf_range(140, 200)
			var col: Color = roofs[k % roofs.size()] * tint
			var r := Rect2(x0 + 12, by + 8, ROAD_LEFT - 52, bh - 16)
			draw_rect(Rect2(r.position + Vector2(6, 6), r.size), Color(0, 0, 0, 0.18))
			draw_rect(r, col)
			draw_rect(r.grow(-10), col.darkened(0.12))
			draw_rect(Rect2(r.get_center() - Vector2(10, 10), Vector2(20, 20)), col.darkened(0.35))
			by += bh
			k += 1
	for i in 3:
		var px := rng.randf_range(ROAD_LEFT - 34, ROAD_LEFT - 14) if i % 2 == 0 else rng.randf_range(ROAD_RIGHT + 14, ROAD_RIGHT + 34)
		var p := Vector2(px, rng.randf_range(AREA_TOP + 40, AREA_BOTTOM - 140))
		draw_rect(Rect2(p - Vector2(12, 12), Vector2(24, 24)), Color("b07a3c"))
		draw_rect(Rect2(p - Vector2(12, 12), Vector2(24, 24)), Color("7a5220"), false, 2.0)


func _process(delta: float) -> void:
	_update_shake(delta)
	if in_boss:
		_process_boss(delta)
	else:
		_process_field(delta)
	_process_wire(delta)
	_process_turret(delta)
	_process_mines(delta)
	_process_hero(delta)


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


func _stop_line() -> float:
	return hero.position.y - 46.0 if wall.broken else wall.front_y()


func _process_field(delta: float) -> void:
	if _boss_delay > 0.0:
		_boss_delay -= delta
		if _boss_delay <= 0.0:
			_start_boss()
		return
	if GameState.boss_ready() and GameState.auto_boss:
		for z in _zombies():
			z.retreat()
		_target = null
		_boss_delay = 0.8
		DamagePopup.spawn(_fx_layer, Vector2(360, 300), "보스 좀비 등장!", Color("ffb4b4"), true)
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0 and _zombies().size() < MAX_ON_FIELD:
		_spawn_timer = SPAWN_GAP * randf_range(0.7, 1.3)
		_spawn_zombie(false)


func _spawn_zombie(as_boss: bool) -> Zombie:
	var stage := GameState.stage
	var hp := Balance.monster_hp(stage)
	var kind := ""
	if as_boss:
		var bt := Balance.boss_type(stage)
		hp = Balance.boss_hp(stage) * float(bt["hp"])
		kind = bt["name"]
	var z := Zombie.new()
	_spawn_count += 1
	z.setup(hp, as_boss, _spawn_count, kind)
	var x := (ROAD_LEFT + ROAD_RIGHT) / 2.0 if as_boss else randf_range(ROAD_LEFT + 30, ROAD_RIGHT - 30)
	z.position = Vector2(x, SPAWN_Y + (90.0 if as_boss else 0.0))
	z.stop_y = _stop_line()
	if as_boss:
		z.attack_interval = Balance.BOSS_ATTACK_INTERVAL
	z.attacked.connect(_on_zombie_attack.bind(z))
	_entities.add_child(z)
	return z


func _on_zombie_attack(z: Zombie) -> void:
	if not z.alive:
		return
	var dmg := Balance.zombie_damage(GameState.stage)
	if z.is_boss:
		dmg = Balance.boss_damage(GameState.stage) * float(Balance.boss_type(GameState.stage)["atk"])
	var to_hero := 0.0
	if wall.broken:
		to_hero = dmg
	else:
		wall.take_damage(dmg)
	if to_hero > 0.0:
		_hero_hp -= to_hero
		hero.hurt()
		_shake = maxf(_shake, 5.0)
		DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -110), Balance.format_num(to_hero), Color("ff6b6b"))
		if _hero_hp <= 0.0:
			_on_hero_down()


func _on_wall_broke() -> void:
	DamagePopup.spawn(_fx_layer, WALL_POS + Vector2(0, -60), "방벽 붕괴!", Color("ffb4b4"), true)
	_shake = 10.0
	for z in _zombies():
		z.set_stop_y(_stop_line())


func _on_wall_rebuilt() -> void:
	for z in _zombies():
		if z.position.y < wall.front_y():
			z.set_stop_y(_stop_line())
		elif z.position.y < WALL_POS.y + 20.0:
			z.position.y = wall.front_y()
			z.set_stop_y(_stop_line())


# --- Defenses --------------------------------------------------------------

func _process_wire(delta: float) -> void:
	for z in _zombies():
		if wire.covers(z.position):
			z.speed_mult = 1.0 - Balance.wire_slow(wire.level)
			if z.take_dot(_hero_dps() * Balance.wire_ratio(wire.level) * delta):
				wire.twang()
				_on_zombie_dead(z, z.is_boss)
		else:
			z.speed_mult = 1.0


func _process_turret(delta: float) -> void:
	if turret.level <= 0:
		return
	var z := _closest_zombie()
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


func _mines() -> Array[Mine]:
	var out: Array[Mine] = []
	for c in _ground_fx.get_children():
		if c is Mine:
			out.append(c)
	return out


func _process_mines(delta: float) -> void:
	var lv := int(GameState.defenses["mine"])
	if lv <= 0:
		return
	var mines := _mines()
	_mine_timer -= delta
	if _mine_timer <= 0.0 and mines.size() < Balance.MINE_MAX_ACTIVE:
		_mine_timer = Balance.MINE_COOLDOWN
		var m := Mine.new()
		m.position = Vector2(randf_range(MINE_ZONE.position.x, MINE_ZONE.end.x), randf_range(MINE_ZONE.position.y, MINE_ZONE.end.y))
		_ground_fx.add_child(m)
	for m in mines:
		if not m.armed:
			continue
		for z in _zombies():
			if z.position.distance_to(m.position) <= Mine.TRIGGER_RADIUS:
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


# --- Survivor --------------------------------------------------------------

func _process_hero(delta: float) -> void:
	_hero_hp = minf(_hero_hp + _hero_hp_max * Balance.HERO_REGEN_PER_SEC * delta, _hero_hp_max)
	hero.hp_ratio = _hero_hp / _hero_hp_max
	if _target == null or not is_instance_valid(_target) or not _target.alive:
		_target = _closest_zombie()
	if _target == null:
		hero.facing = Hero.Facing.UP
		hero.aim_angle = lerp_angle(hero.aim_angle, -PI / 2.0, minf(delta * 6.0, 1.0))
		return
	hero.aim_at(_aim_point(_target))
	_attack_timer += delta
	if _attack_timer >= float(GameState.weapon_info()["interval"]) and not hero.firing:
		_attack_timer = 0.0
		_fire_at(_target)


func _closest_zombie() -> Zombie:
	if in_boss and boss != null and boss.alive:
		return boss
	var best: Zombie = null
	var best_d := INF
	for z in _zombies():
		var d := z.position.distance_squared_to(hero.position)
		if d < best_d:
			best_d = d
			best = z
	return best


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
			if other != z and targets.size() < 3 and other.position.distance_to(z.position) < 130.0:
				targets.append(other)
	for i in pellets:
		var t: Zombie = targets[0] if i < 3 or targets.size() == 1 else targets[1 + i % (targets.size() - 1)]
		var crit := randf() < GameState.crit_chance()
		var dmg := GameState.attack_power() * float(w["dmg"]) * randf_range(0.9, 1.1) * (Balance.CRIT_MULT if crit else 1.0)
		var to := _aim_point(t)
		if pellets > 1:
			to += Vector2(randf_range(-10, 10), randf_range(-8, 8))
		Bullet.fire(_fx_layer, from, to, _on_bullet_hit.bind(t, dmg, crit, true))
	_shake = maxf(_shake, 2.0 if pellets == 1 else 5.0)


func _on_bullet_hit(z: Zombie, dmg: float, crit: bool, from_hero: bool) -> void:
	if not is_instance_valid(z) or not z.alive:
		return
	var at := _aim_point(z) + Vector2(0, -40)
	if crit:
		DamagePopup.spawn(_fx_layer, at, "헤드샷 " + Balance.format_num(dmg), Color("ffd84d"), true)
		_shake = 12.0
		_hit_stop(0.07)
	else:
		DamagePopup.spawn(_fx_layer, at, Balance.format_num(dmg), Color.WHITE if from_hero else Color("9fd3ff"))
	_spark(_aim_point(z))
	var was_boss := z.is_boss
	var killed := z.take_hit(dmg)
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
	var mult := Balance.BOSS_REWARD_MULT if was_boss else 1.0
	var gold_gain := Balance.kill_gold(stage) * mult
	DamagePopup.spawn(_fx_layer, z.position + Vector2(0, -20), "+" + Balance.format_num(gold_gain) + " G", Color("f2c94c"))
	GameState.add_rewards(Balance.kill_exp(stage) * mult, gold_gain)
	if _target == z:
		_target = null
	if was_boss:
		_end_boss(true)
		DamagePopup.spawn(_fx_layer, Vector2(360, 300), "스테이지 클리어!", Color("9be7a8"), true)
	else:
		GameState.register_kill()


func _on_hero_down() -> void:
	hero_down.emit()
	DamagePopup.spawn(_fx_layer, Vector2(360, 330), "후퇴! 이전 스테이지로", Color("ffb4b4"), true)
	_shake = 14.0
	for z in _zombies():
		z.retreat()
	for m in _mines():
		m.queue_free()
	var was_boss := in_boss
	in_boss = false
	boss = null
	_target = null
	_boss_delay = 0.0
	GameState.retreat_stage()
	queue_redraw()
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	wall.refill()
	_spawn_timer = 2.0
	if was_boss:
		boss_ended.emit(false)


# --- Boss ------------------------------------------------------------------

func _start_boss() -> void:
	in_boss = true
	_boss_time = Balance.BOSS_TIME_LIMIT
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	wall.refill()
	boss = _spawn_zombie(true)
	_target = boss
	DamagePopup.spawn(_fx_layer, Vector2(360, 360), "%s형 보스" % boss.boss_kind, Color("ffd0a0"), true)
	boss_started.emit()
	_emit_boss_update()


func _process_boss(delta: float) -> void:
	if boss == null or not boss.alive:
		return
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
		queue_redraw()
	else:
		GameState.boss_failed()
		if boss != null and boss.alive:
			boss.retreat()
		DamagePopup.spawn(_fx_layer, Vector2(360, 300), "보스 도전 실패", Color("ffb4b4"), true)
	boss = null
	_target = null
	_spawn_timer = 1.0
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

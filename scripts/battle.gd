class_name Battle
extends Node2D
## Top-down street battle. Zombies shamble down the road toward the
## survivor, who runs to the best cover on their own and shoots the
## closest zombie automatically. After enough kills a boss zombie comes;
## the survivor has a time limit and takes less damage while in cover.
## Headshots (crits) add hit stop and a small screen shake.

signal boss_started
signal boss_updated(boss_ratio: float, hero_ratio: float, time_left: float)
signal boss_ended(cleared: bool)

const AREA_TOP := 110.0
const AREA_BOTTOM := 720.0
const ROAD_LEFT := 190.0
const ROAD_RIGHT := 530.0
const SPAWN_Y := AREA_TOP + 70.0
const MAX_ON_FIELD := 5
const SPAWN_GAP := 0.9
const RUN_SPEED := 300.0
const COVER_CHECK_SEC := 4.0

var hero: Hero
var in_boss := false
var boss: Zombie = null

var _entities: Node2D
var _fx_layer: Node2D
var _covers: Array[Cover] = []
var _cover: Cover = null
var _attack_timer := 0.0
var _spawn_timer := 0.0
var _cover_timer := 0.0
var _boss_delay := 0.0
var _boss_time := 0.0
var _hero_hp := 0.0
var _hero_hp_max := 1.0
var _shake := 0.0
var _target: Zombie = null
var _spawn_count := 0


func _ready() -> void:
	_entities = Node2D.new()
	_entities.y_sort_enabled = true
	add_child(_entities)
	_covers.append(Cover.make(Cover.Kind.SANDBAGS, Vector2(285, 600)))
	_covers.append(Cover.make(Cover.Kind.CAR, Vector2(450, 590)))
	for c in _covers:
		_entities.add_child(c)
	hero = Hero.new()
	hero.scale = Vector2.ONE * 1.25
	_cover = _covers[0]
	hero.position = _cover.hide_spot()
	hero.in_cover = true
	_entities.add_child(hero)
	_fx_layer = Node2D.new()
	add_child(_fx_layer)


func _draw() -> void:
	var chapter := Balance.chapter(GameState.stage)
	var tint := Color.from_hsv(fmod(0.05 + (chapter - 1) * 0.13, 1.0), 0.25, 1.0)
	var h := AREA_BOTTOM - AREA_TOP
	# Sidewalks and road.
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
	# Buildings on both sides (roofs seen from above).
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
	# A few crates on the sidewalk.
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
	_process_hero(delta)


# --- Zombies ---------------------------------------------------------------

func _zombies() -> Array[Zombie]:
	var out: Array[Zombie] = []
	for c in _entities.get_children():
		if c is Zombie and c.alive:
			out.append(c)
	return out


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
	var hp := Balance.boss_hp(stage) if as_boss else Balance.monster_hp(stage)
	var z := Zombie.new()
	_spawn_count += 1
	z.setup(hp, as_boss, _spawn_count)
	var x := (ROAD_LEFT + ROAD_RIGHT) / 2.0 if as_boss else randf_range(ROAD_LEFT + 30, ROAD_RIGHT - 30)
	z.position = Vector2(x, SPAWN_Y + (90.0 if as_boss else 0.0))
	z.stop_y = _nearest_cover_to(z.position.x).front_y()
	z.attacked.connect(_on_zombie_attack.bind(z))
	_entities.add_child(z)
	return z


func _nearest_cover_to(x: float) -> Cover:
	var best := _covers[0]
	for c in _covers:
		if absf(c.position.x - x) < absf(best.position.x - x):
			best = c
	return best


func _on_zombie_attack(z: Zombie) -> void:
	if not z.alive:
		return
	var c := _nearest_cover_to(z.position.x)
	c.bump()
	if in_boss and z == boss:
		var exposed := hero.running or c != _cover
		var dmg := Balance.boss_damage(GameState.stage) * (1.0 if exposed else Balance.COVER_DAMAGE_MULT)
		_hero_hp -= dmg
		hero.hurt()
		_shake = maxf(_shake, 6.0)
		DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -110), Balance.format_num(dmg), Color("ff6b6b"))


# --- Survivor --------------------------------------------------------------

## Pick the cover closest to where the zombies are, so the survivor
## visibly repositions as the horde shifts.
func _best_cover() -> Cover:
	var zs := _zombies()
	if zs.is_empty():
		return _cover
	var avg := 0.0
	for z in zs:
		avg += z.position.x
	avg /= zs.size()
	return _nearest_cover_to(avg)


func _process_hero(delta: float) -> void:
	_cover_timer -= delta
	if _cover_timer <= 0.0 and not in_boss:
		_cover_timer = COVER_CHECK_SEC
		_cover = _best_cover()

	var spot := _cover.hide_spot()
	var to_spot := spot - hero.position
	if to_spot.length() > 4.0:
		hero.running = true
		hero.in_cover = false
		hero.face_towards(to_spot)
		hero.aim_angle = to_spot.angle()
		hero.position += to_spot.normalized() * minf(RUN_SPEED * delta, to_spot.length())
		_attack_timer = minf(_attack_timer, Balance.ATTACK_INTERVAL * 0.5)
		return
	hero.running = false
	hero.in_cover = true

	if _target == null or not is_instance_valid(_target) or not _target.alive:
		_target = _closest_zombie()
	if _target == null:
		hero.facing = Hero.Facing.UP
		hero.aim_angle = lerp_angle(hero.aim_angle, -PI / 2.0, minf(delta * 6.0, 1.0))
		return
	hero.aim_at(_aim_point(_target))
	_attack_timer += delta
	if _attack_timer >= Balance.ATTACK_INTERVAL and not hero.firing:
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
	return z.position + Vector2(0, -32.0 * z.scale.y * (1.8 if z.is_boss else 1.0))


func _fire_at(z: Zombie) -> void:
	hero.shoot()
	var crit := randf() < GameState.crit_chance()
	var dmg := GameState.attack_power() * randf_range(0.9, 1.1) * (Balance.CRIT_MULT if crit else 1.0)
	Bullet.fire(_fx_layer, hero.muzzle_position(), _aim_point(z), _on_bullet_hit.bind(z, dmg, crit))
	_shake = maxf(_shake, 2.0)


func _on_bullet_hit(z: Zombie, dmg: float, crit: bool) -> void:
	if not is_instance_valid(z) or not z.alive:
		return
	var at := _aim_point(z) + Vector2(0, -40)
	if crit:
		DamagePopup.spawn(_fx_layer, at, "헤드샷 " + Balance.format_num(dmg), Color("ffd84d"), true)
		_shake = 12.0
		_hit_stop(0.07)
	else:
		DamagePopup.spawn(_fx_layer, at, Balance.format_num(dmg), Color.WHITE)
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
	_target = null
	if was_boss:
		_end_boss(true)
		DamagePopup.spawn(_fx_layer, Vector2(360, 300), "스테이지 클리어!", Color("9be7a8"), true)
	else:
		GameState.register_kill()


# --- Boss ------------------------------------------------------------------

func _start_boss() -> void:
	in_boss = true
	_boss_time = Balance.BOSS_TIME_LIMIT
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	boss = _spawn_zombie(true)
	boss.attack_interval = Balance.BOSS_ATTACK_INTERVAL
	_target = boss
	_cover = _nearest_cover_to(boss.position.x)
	boss_started.emit()
	_emit_boss_update()


func _process_boss(delta: float) -> void:
	if boss == null or not boss.alive:
		return
	_boss_time -= delta
	_emit_boss_update()
	if _hero_hp <= 0.0 or _boss_time <= 0.0:
		_end_boss(false)


func _emit_boss_update() -> void:
	if boss == null:
		return
	boss_updated.emit(boss.hp / boss.max_hp, maxf(_hero_hp, 0.0) / _hero_hp_max, maxf(_boss_time, 0.0))


func _end_boss(cleared: bool) -> void:
	in_boss = false
	if cleared:
		GameState.boss_cleared()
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

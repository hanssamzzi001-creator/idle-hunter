class_name Battle
extends Node2D
## Top-down auto battle. Slimes wander the field; the hero walks to the
## nearest one and attacks. After enough kills the field clears and the
## stage boss chases the hero on a time limit. Crits add hit stop and a
## small screen shake.

signal boss_started
signal boss_updated(boss_ratio: float, hero_ratio: float, time_left: float)
signal boss_ended(cleared: bool)

const AREA_TOP := 110.0
const AREA_BOTTOM := 720.0
const FIELD := Monster.FIELD
const HERO_START := Vector2(360, 470)
const MAX_ON_FIELD := 4
const SPAWN_GAP := 0.6
const WALK_SPEED := 260.0
const ATTACK_RANGE := 96.0

var hero: Hero
var in_boss := false
var boss: Monster = null

var _entities: Node2D
var _fx_layer: Node2D
var _attack_timer := 0.0
var _spawn_timer := 0.0
var _boss_delay := 0.0
var _boss_time := 0.0
var _boss_attack_timer := 0.0
var _hero_hp := 0.0
var _hero_hp_max := 1.0
var _shake := 0.0
var _target: Monster = null


func _ready() -> void:
	_entities = Node2D.new()
	_entities.y_sort_enabled = true
	add_child(_entities)
	hero = Hero.new()
	hero.position = HERO_START
	hero.scale = Vector2.ONE * 1.3
	_entities.add_child(hero)
	hero.hit_frame.connect(_on_hit_frame)
	_fx_layer = Node2D.new()
	add_child(_fx_layer)


func _draw() -> void:
	var chapter := Balance.chapter(GameState.stage)
	var hue := fmod(0.27 + (chapter - 1) * 0.11, 1.0)
	var grass := Color.from_hsv(hue, 0.42, 0.62)
	draw_rect(Rect2(0, AREA_TOP, 720, AREA_BOTTOM - AREA_TOP), grass)
	var rng := RandomNumberGenerator.new()
	rng.seed = chapter * 7919
	for i in 26:
		var p := Vector2(rng.randf_range(10, 710), rng.randf_range(AREA_TOP + 10, AREA_BOTTOM - 10))
		var r := rng.randf_range(30, 70)
		draw_circle(p, r, grass.lightened(0.05) if i % 2 == 0 else grass.darkened(0.05))
	for i in 40:
		var p := Vector2(rng.randf_range(10, 710), rng.randf_range(AREA_TOP + 10, AREA_BOTTOM - 10))
		var tuft := grass.darkened(0.22)
		draw_line(p, p + Vector2(-4, -9), tuft, 2.0)
		draw_line(p, p + Vector2(0, -11), tuft, 2.0)
		draw_line(p, p + Vector2(4, -9), tuft, 2.0)
	for i in 10:
		var p := Vector2(rng.randf_range(20, 700), rng.randf_range(AREA_TOP + 20, AREA_BOTTOM - 20))
		draw_circle(p, 4.0, Color.from_hsv(rng.randf(), 0.5, 1.0))
		draw_circle(p, 1.8, Color("fff3b0"))
	for i in 5:
		var p := Vector2(rng.randf_range(30, 690), rng.randf_range(AREA_TOP + 30, AREA_BOTTOM - 30))
		draw_circle(p + Vector2(0, 4), 13.0, Color(0, 0, 0, 0.15))
		draw_circle(p, 12.0, Color("9aa3ad"))
		draw_circle(p + Vector2(-3, -4), 4.0, Color("c3cad2"))


func _process(delta: float) -> void:
	_update_shake(delta)
	if in_boss:
		_process_boss(delta)
	else:
		_process_field(delta)
	_process_hero(delta)


# --- Field -----------------------------------------------------------------

func _field_monsters() -> Array[Monster]:
	var out: Array[Monster] = []
	for c in _entities.get_children():
		if c is Monster and c.alive:
			out.append(c)
	return out


func _process_field(delta: float) -> void:
	if _boss_delay > 0.0:
		_boss_delay -= delta
		if _boss_delay <= 0.0:
			_start_boss()
		return
	if GameState.boss_ready() and GameState.auto_boss:
		for m in _field_monsters():
			m.retreat()
		_target = null
		_boss_delay = 0.6
		DamagePopup.spawn(_fx_layer, Vector2(360, 300), "보스 등장!", Color("ffb4b4"), true)
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0 and _field_monsters().size() < MAX_ON_FIELD:
		_spawn_timer = SPAWN_GAP
		_spawn_monster(false)


func _random_spawn_point() -> Vector2:
	var p := Vector2.ZERO
	for i in 12:
		p = Vector2(randf_range(FIELD.position.x, FIELD.end.x), randf_range(FIELD.position.y, FIELD.end.y))
		if p.distance_to(hero.position) > 170.0:
			break
	return p


func _spawn_monster(as_boss: bool) -> Monster:
	var stage := GameState.stage
	var hp := Balance.boss_hp(stage) if as_boss else Balance.monster_hp(stage)
	var hue := fmod(0.45 + Balance.chapter(stage) * 0.17 + randf_range(-0.05, 0.05), 1.0)
	var m := Monster.new()
	m.setup(hp, as_boss, hue)
	m.position = Vector2(360, FIELD.position.y + 150) if as_boss else _random_spawn_point()
	_entities.add_child(m)
	return m


# --- Hero ------------------------------------------------------------------

func _nearest_monster() -> Monster:
	var best: Monster = null
	var best_d := INF
	for m in _field_monsters():
		var d := m.position.distance_squared_to(hero.position)
		if d < best_d:
			best_d = d
			best = m
	return best


func _process_hero(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or not _target.alive:
		_target = boss if in_boss and boss != null and boss.alive else _nearest_monster()
	if _target == null:
		hero.walking = false
		return
	var to_target := _target.position - hero.position
	var reach := ATTACK_RANGE * (1.5 if _target.is_boss else 1.0)
	if to_target.length() > reach and not hero.attacking:
		hero.walking = true
		hero.face_towards(to_target)
		var step := to_target.normalized() * WALK_SPEED * delta
		hero.position = (hero.position + step).clamp(FIELD.position, FIELD.end)
		_attack_timer = maxf(_attack_timer, Balance.ATTACK_INTERVAL * 0.6)
	else:
		hero.walking = false
		if not hero.attacking:
			hero.face_towards(to_target)
		_attack_timer += delta
		if _attack_timer >= Balance.ATTACK_INTERVAL and not hero.attacking:
			_attack_timer = 0.0
			hero.attack()


func _on_hit_frame() -> void:
	if _target == null or not is_instance_valid(_target) or not _target.alive:
		return
	var m := _target
	var crit := randf() < GameState.crit_chance()
	var dmg := GameState.attack_power() * randf_range(0.9, 1.1) * (Balance.CRIT_MULT if crit else 1.0)
	var at := m.position + Vector2(0, -95 if not m.is_boss else -170)
	if crit:
		DamagePopup.spawn(_fx_layer, at, "치명 " + Balance.format_num(dmg), Color("ffd84d"), true)
		_shake = 12.0
		_hit_stop(0.07)
	else:
		DamagePopup.spawn(_fx_layer, at, Balance.format_num(dmg), Color.WHITE)
		_shake = maxf(_shake, 3.0)
	var was_boss := m.is_boss
	var killed := m.take_hit(dmg, hero.position)
	if in_boss:
		_emit_boss_update()
	if killed:
		_on_monster_dead(m, was_boss)


func _on_monster_dead(m: Monster, was_boss: bool) -> void:
	var stage := GameState.stage
	var mult := Balance.BOSS_REWARD_MULT if was_boss else 1.0
	var gold_gain := Balance.kill_gold(stage) * mult
	DamagePopup.spawn(_fx_layer, m.position + Vector2(0, -30), "+" + Balance.format_num(gold_gain) + " G", Color("f2c94c"))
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
	_boss_attack_timer = Balance.BOSS_ATTACK_INTERVAL + 0.5
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	boss = _spawn_monster(true)
	boss.chase = hero
	_target = boss
	boss_started.emit()
	_emit_boss_update()


func _process_boss(delta: float) -> void:
	if boss == null or not boss.alive:
		return
	_boss_time -= delta
	var close := boss.position.distance_to(hero.position) < ATTACK_RANGE * 1.7
	if close:
		_boss_attack_timer -= delta
	if _boss_attack_timer <= 0.0:
		_boss_attack_timer += Balance.BOSS_ATTACK_INTERVAL
		var dmg := Balance.boss_damage(GameState.stage)
		_hero_hp -= dmg
		boss.lunge_at(hero.position)
		hero.hurt()
		_shake = maxf(_shake, 6.0)
		DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -120), Balance.format_num(dmg), Color("ff6b6b"))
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
	_spawn_timer = 0.8
	boss_ended.emit(cleared)


# --- Effects ---------------------------------------------------------------

func celebrate_level_up(new_level: int) -> void:
	hero.level_up_hop()
	DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -150), "LEVEL UP! Lv.%d" % new_level, Color("8fd3ff"), true)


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

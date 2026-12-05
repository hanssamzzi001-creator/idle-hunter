class_name Battle
extends Node2D
## Runs the automatic fight: the hero swings on a timer, monsters respawn,
## and after enough kills the stage boss appears on a time limit.
## Adds hit stop on crits and a small screen shake for impact.

signal boss_started
signal boss_updated(boss_ratio: float, hero_ratio: float, time_left: float)
signal boss_ended(cleared: bool)

const AREA_TOP := 110.0
const GROUND_Y := 600.0
const AREA_BOTTOM := 720.0
const HERO_POS := Vector2(220, GROUND_Y)
const MONSTER_POS := Vector2(510, GROUND_Y)

var hero: Hero
var monster: Monster
var in_boss := false

var _attack_timer := 0.0
var _respawn_timer := 0.0
var _boss_time := 0.0
var _boss_attack_timer := 0.0
var _hero_hp := 0.0
var _hero_hp_max := 1.0
var _shake := 0.0
var _fx_layer: Node2D


func _ready() -> void:
	hero = Hero.new()
	hero.home = HERO_POS
	hero.position = HERO_POS
	add_child(hero)
	hero.hit_frame.connect(_on_hit_frame)
	_fx_layer = Node2D.new()
	add_child(_fx_layer)
	_spawn_next()


func _draw() -> void:
	var chapter := Balance.chapter(GameState.stage)
	var hue := fmod(0.58 + chapter * 0.13, 1.0)
	draw_rect(Rect2(0, AREA_TOP, 720, GROUND_Y - AREA_TOP), Color.from_hsv(hue, 0.35, 0.92))
	draw_circle(Vector2(160, GROUND_Y + 30), 220, Color.from_hsv(hue, 0.3, 0.8))
	draw_circle(Vector2(560, GROUND_Y + 60), 260, Color.from_hsv(hue, 0.28, 0.75))
	draw_rect(Rect2(0, GROUND_Y - 6, 720, AREA_BOTTOM - GROUND_Y + 6), Color.from_hsv(0.27, 0.45, 0.55))
	draw_rect(Rect2(0, GROUND_Y - 6, 720, 8), Color(0, 0, 0, 0.12))


func _process(delta: float) -> void:
	_update_shake(delta)
	if monster == null or not monster.alive:
		if _respawn_timer > 0.0:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_spawn_next()
		return

	_attack_timer += delta
	if _attack_timer >= Balance.ATTACK_INTERVAL and not hero.attacking:
		_attack_timer = 0.0
		hero.attack()

	if in_boss:
		_process_boss(delta)


func _spawn_next() -> void:
	queue_redraw()
	if GameState.boss_ready() and GameState.auto_boss:
		_start_boss()
	else:
		_spawn_monster(false)


func _spawn_monster(boss: bool) -> void:
	var stage := GameState.stage
	var hp := Balance.boss_hp(stage) if boss else Balance.monster_hp(stage)
	var hue := fmod(0.33 + Balance.chapter(stage) * 0.17 + randf_range(-0.04, 0.04), 1.0)
	monster = Monster.new()
	monster.setup(hp, boss, hue)
	monster.home = MONSTER_POS
	monster.position = MONSTER_POS
	add_child(monster)
	move_child(monster, _fx_layer.get_index())
	_attack_timer = Balance.ATTACK_INTERVAL * 0.5


func _start_boss() -> void:
	in_boss = true
	_boss_time = Balance.BOSS_TIME_LIMIT
	_boss_attack_timer = Balance.BOSS_ATTACK_INTERVAL
	_hero_hp_max = GameState.max_hp()
	_hero_hp = _hero_hp_max
	_spawn_monster(true)
	boss_started.emit()
	_emit_boss_update()


func _process_boss(delta: float) -> void:
	_boss_time -= delta
	_boss_attack_timer -= delta
	if _boss_attack_timer <= 0.0:
		_boss_attack_timer += Balance.BOSS_ATTACK_INTERVAL
		var dmg := Balance.boss_damage(GameState.stage)
		_hero_hp -= dmg
		monster.lunge()
		hero.hurt()
		_shake = maxf(_shake, 6.0)
		DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -170), Balance.format_num(dmg), Color("ff6b6b"))
	_emit_boss_update()
	if _hero_hp <= 0.0 or _boss_time <= 0.0:
		_end_boss(false)


func _emit_boss_update() -> void:
	if monster == null:
		return
	boss_updated.emit(monster.hp / monster.max_hp, maxf(_hero_hp, 0.0) / _hero_hp_max, maxf(_boss_time, 0.0))


func _end_boss(cleared: bool) -> void:
	in_boss = false
	if cleared:
		GameState.boss_cleared()
	else:
		GameState.boss_failed()
		if monster != null and monster.alive:
			monster.retreat()
		DamagePopup.spawn(_fx_layer, Vector2(360, 300), "보스 도전 실패", Color("ffb4b4"), true)
	monster = null
	_respawn_timer = 0.8
	boss_ended.emit(cleared)


func _on_hit_frame() -> void:
	if monster == null or not monster.alive:
		return
	var crit := randf() < GameState.crit_chance()
	var dmg := GameState.attack_power() * randf_range(0.9, 1.1) * (Balance.CRIT_MULT if crit else 1.0)
	var at := monster.position + Vector2(0, -130 if not monster.is_boss else -200)
	if crit:
		DamagePopup.spawn(_fx_layer, at, "치명 " + Balance.format_num(dmg), Color("ffd84d"), true)
		_shake = 12.0
		_hit_stop(0.07)
	else:
		DamagePopup.spawn(_fx_layer, at, Balance.format_num(dmg), Color.WHITE)
		_shake = maxf(_shake, 4.0)
	var was_boss := monster.is_boss
	if in_boss:
		_emit_boss_update()
	if monster.take_hit(dmg):
		_on_monster_dead(was_boss)


func _on_monster_dead(was_boss: bool) -> void:
	var stage := GameState.stage
	var mult := Balance.BOSS_REWARD_MULT if was_boss else 1.0
	var gold_gain := Balance.kill_gold(stage) * mult
	DamagePopup.spawn(_fx_layer, MONSTER_POS + Vector2(0, -60), "+" + Balance.format_num(gold_gain) + " G", Color("f2c94c"))
	GameState.add_rewards(Balance.kill_exp(stage) * mult, gold_gain)
	if was_boss:
		_end_boss(true)
		DamagePopup.spawn(_fx_layer, Vector2(360, 300), "스테이지 클리어!", Color("9be7a8"), true)
	else:
		GameState.register_kill()
		monster = null
		_respawn_timer = Balance.RESPAWN_DELAY


func celebrate_level_up(new_level: int) -> void:
	hero.level_up_hop()
	DamagePopup.spawn(_fx_layer, hero.position + Vector2(0, -210), "LEVEL UP! Lv.%d" % new_level, Color("8fd3ff"), true)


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

class_name Zombie
extends Node2D
## A zombie on the searched floor. It shuffles around its own room until
## it notices the survivor (a sound close enough, or being shot), then
## charges along the doors, stops at deployed cover and bangs on it, or
## goes for the survivor. Flinches when shot and falls when it dies.

signal attacked
signal alerted

enum State { WANDER, CHASE, ATTACK }

const SKIN := Color("8fcf7a")
const SHIRTS: Array[Color] = [Color("5b8fd8"), Color("d8735b"), Color("9b6bd1"), Color("d8b45b"), Color("5bbfa8")]

var max_hp := 1.0
var hp := 1.0
var is_boss := false
var alive := true
var speed := 46.0
var wander_speed := 14.0
var attack_interval := Balance.ZOMBIE_ATTACK_INTERVAL
## Set every frame by the battle (a drone's 전기 충격 slows zombies down).
var speed_mult := 1.0
## 전기 충격: seconds still slowed, and by how much (0..1).
var zap_left := 0.0
var zap_slow := 0.0
var state := State.WANDER
var home_room := FloorMap.HALL
## Set by the battle while chasing: where to go next, and what it hits on arrival.
var goal := Vector2.ZERO
var reach := 30.0
## True while it stands at the cover instead of the survivor.
var at_cover := false
## Crouched in a corner, still and unseen, until the survivor comes close
## (or makes noise); then it screams and lunges.
var lurking := false
## Stuck check (Battle._check_stuck): where it last made headway and how
## long it has been trying to leave that spot.
var stuck_anchor := Vector2.INF
var stuck_t := 0.0
## Seconds left of the scream before the lunge, and of the lunge itself.
var windup := 0.0
var lunge := 0.0
const WINDUP_TIME := 0.55
const LUNGE_TIME := 1.6
const LUNGE_MULT := 2.3

## Animated pose values.
var flash := 0.0
var fall := 0.0
var lean := 0.0

var _shirt := Color("5b8fd8")
var _size := 1.0
var _phase := 0.0
var _attack_timer := 0.0
var _stagger := 0.0
## 1 right after a hit, eases to 0: the 3D body jerks back in place.
var flinch := 0.0
var _wander_to := Vector2.ZERO
var _pause := 0.0
var _rng := RandomNumberGenerator.new()


var boss_kind := ""
## Floor zombie kind (Balance.ZOMBIE_KINDS key); bosses keep "walker".
var kind := "walker"
## Multiplier on hits against the wall (brutes smash cover).
var wall_mult := 1.0
## Elite (변이) prefix key in Balance.ELITE_TYPES, or "".
var elite := ""
var regen := 0.0
## Crawler poured out of a dead brood (no stage kill, small reward).
var spawned := false
## Kind skills, driven by the battle: stands its ground (spitter,
## screamer), crouching before a leap, in the air, scream wind-up,
## cooldown, and a speed boost from a scream.
var hold := false
var crouch := 0.0
var leap := 0.0
var leap_from := Vector2.ZERO
var leap_to := Vector2.ZERO
var scream := 0.0
var skill_cd := 0.0
var boost := 0.0
## Final boss: seconds left winding up a pattern (stands still, no swing),
## its phase (1..3) and whether it is enraged.
var cast := 0.0
var phase := 1
var is_final := false


func setup(hp_value: float, boss: bool, shirt_index: int, kind_name := "") -> void:
	max_hp = hp_value
	hp = hp_value
	is_boss = boss
	boss_kind = kind_name if boss else ""
	_size = 1.8 if boss else 1.0
	_shirt = SHIRTS[shirt_index % SHIRTS.size()]
	speed = randf_range(62.0, 78.0)
	wander_speed = randf_range(10.0, 16.0)
	if boss and kind_name == Balance.BOSS_TANK["name"]:
		_size = 2.0
		_shirt = Color("6b7a5a")
		speed = 44.0  # 이드: bosses faster (was 26)
	elif boss and kind_name == Balance.BOSS_FINAL["name"]:
		is_final = true
		_size = 2.3
		_shirt = Color("4a0d14")
		speed = 60.0
	elif boss:
		_size = 1.6
		_shirt = Color("c0392b")
		speed = 92.0  # was 58
	if not boss and Balance.ZOMBIE_KINDS.has(kind_name):
		kind = kind_name
		var k: Dictionary = Balance.ZOMBIE_KINDS[kind]
		speed *= float(k["speed"])
		wall_mult = float(k["wall_dmg"])
		if kind == "brute":
			_size = 1.35
			_shirt = Color("6a4a3a")
		elif kind == "runner":
			_size = 0.9
		elif kind == "bloater":
			_size = 1.3
		elif kind == "burner":
			_shirt = Color("d35400")
		elif kind == "crawler":
			_size = 0.8
		elif kind == "brood":
			_size = 1.3
		elif kind == "riot":
			_size = 1.1
		# Spitters, screamers and leapers start their skill a little late.
		skill_cd = randf_range(0.5, 1.5)
	_rng.randomize()


func _ready() -> void:
	scale = Vector2.ONE * 1.2
	_phase = randf() * TAU
	_attack_timer = randf_range(0.2, 0.8)
	_wander_to = position
	_pause = randf_range(0.0, 2.0)


## Heard or saw the survivor: charge from now on.
func alert() -> void:
	if alive and state == State.WANDER:
		state = State.CHASE
		goal = position
		reach = 0.0
		if lurking:
			lurking = false
			windup = WINDUP_TIME
			lunge = LUNGE_TIME
		alerted.emit()


## Screaming before the lunge.
func is_screaming() -> bool:
	return alive and windup > 0.0


func is_alert() -> bool:
	return alive and state != State.WANDER


## Speed it is moving at right now, for the walk animation.
func current_speed() -> float:
	if not alive or _stagger > 0.0 or state == State.ATTACK or windup > 0.0:
		return 0.0
	if state == State.WANDER:
		return 0.0 if _pause > 0.0 or lurking else wander_speed
	if hold or crouch > 0.0 or scream > 0.0 or cast > 0.0:
		return 0.0
	return speed * Balance.CHASE_MULT * speed_mult * (LUNGE_MULT if lunge > 0.0 else 1.0) \
			* (Balance.SCREAM_BOOST if boost > 0.0 else 1.0)


## Adds an elite (변이) prefix: tougher or faster, glows purple.
func make_elite(key: String) -> void:
	var e: Dictionary = Balance.ELITE_TYPES[key]
	elite = key
	max_hp *= float(e["hp"])
	hp = max_hp
	speed *= float(e["speed"])
	regen = float(e.get("regen", 0.0))


func _process(delta: float) -> void:
	queue_redraw()
	if not alive:
		return
	_phase += delta * (5.0 if state != State.ATTACK else 8.0)
	if regen > 0.0:
		hp = minf(hp + max_hp * regen * delta, max_hp)
	skill_cd = maxf(skill_cd - delta, 0.0)
	boost = maxf(boost - delta, 0.0)
	if leap > 0.0 or cast > 0.0:
		return  # the battle flies it / it is winding up a pattern
	if _stagger > 0.0:
		_stagger -= delta
		return
	match state:
		State.WANDER:
			_wander(delta)
		State.CHASE:
			if windup > 0.0:
				windup -= delta
				return
			lunge = maxf(lunge - delta, 0.0)
			if hold or crouch > 0.0 or scream > 0.0:
				return
			var d := goal - position
			var step := current_speed() * delta
			if d.length() <= reach:
				state = State.ATTACK
			else:
				position += d.normalized() * minf(step, d.length())
		State.ATTACK:
			if position.distance_to(goal) > reach + 12.0:
				state = State.CHASE
				return
			_attack_timer -= delta
			if _attack_timer <= 0.0:
				_attack_timer = attack_interval
				_swing()


func _wander(delta: float) -> void:
	if lurking:
		return
	if _pause > 0.0:
		_pause -= delta
		return
	var d := _wander_to - position
	if d.length() < 4.0:
		_pause = _rng.randf_range(1.0, 3.5)
		_wander_to = FloorMap.wander_spot(home_room, position, _rng)
		return
	position += d.normalized() * minf(wander_speed * delta, d.length())


## Direction it faces (for the 3D body).
func heading() -> Vector2:
	if lurking:
		return FloorMap.ROOMS[home_room].get_center() - position
	if state == State.WANDER:
		return _wander_to - position
	if windup > 0.0 and target_hint != Vector2.ZERO:
		return target_hint - position
	return goal - position


## Where the survivor is, so a screaming zombie faces them.
var target_hint := Vector2.ZERO


func is_at_cover() -> bool:
	return state == State.ATTACK


func _swing() -> void:
	var t := create_tween()
	t.tween_property(self, "lean", 1.0, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void: attacked.emit())
	t.tween_property(self, "lean", 0.0, 0.25).set_trans(Tween.TRANS_SINE)


## Returns true when this shot kills the zombie.
func take_hit(damage: float, _from := Vector2.ZERO) -> bool:
	if not alive:
		return false
	hp = maxf(hp - damage, 0.0)
	flash = 1.0
	_stagger = 0.12 if not is_boss else 0.05
	alert()
	if crouch > 0.0:
		# Hit while crouching: the leap is off.
		crouch = 0.0
		_stagger = 0.5
		skill_cd = Balance.LEAP_COOLDOWN * 0.5
	var t := create_tween()
	t.tween_property(self, "flash", 0.0, 0.15)
	# No knock-back (이드: being shoved back by a bullet looked wrong). The
	# zombie stops for a moment (_stagger) and its body jerks back in place.
	flinch = 1.0 if not is_boss else 0.5
	t.parallel().tween_property(self, "flinch", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if hp <= 0.0:
		_die()
		return true
	return false


## Damage over time (barbed wire): no flash or knockback.
## Blinded (flashbang): stands still, no attacks, for t seconds.
## Lost the survivor: back to shuffling around its room.
func calm() -> void:
	if not alive or is_boss:
		return
	state = State.WANDER
	lurking = false
	windup = 0.0
	lunge = 0.0
	hold = false
	crouch = 0.0
	scream = 0.0
	_wander_to = FloorMap.random_spot(home_room, _rng)
	_pause = _rng.randf_range(0.3, 1.2)


func stun(t: float) -> void:
	if alive:
		_stagger = maxf(_stagger, t)


func take_dot(amount: float) -> bool:
	if not alive:
		return false
	hp = maxf(hp - amount, 0.0)
	if hp <= 0.0:
		_die()
		return true
	return false


func _die() -> void:
	alive = false
	var t := create_tween()
	t.tween_property(self, "fall", 1.0, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.35)
	t.tween_property(self, "modulate:a", 0.0, 0.35)
	t.tween_callback(queue_free)


## Leaves without dying (boss fight lost, survivor fell, floor reset).
func retreat() -> void:
	alive = false
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.6)
	t.tween_callback(queue_free)


func _ellipse(c: Vector2, r: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, color)


func _draw() -> void:
	if Battle.use_3d:
		return
	var s := _size
	_ellipse(Vector2.ZERO, Vector2(20, 7) * s, Color(0, 0, 0, 0.25 * (1.0 - fall * 0.5)))

	draw_set_transform(Vector2.ZERO, fall * PI * 0.5 + sin(_phase) * 0.06 * (1.0 - fall), Vector2.ONE * s)
	var bob := absf(sin(_phase)) * 2.0 * (1.0 - fall)
	var lunge := Vector2(0, lean * 10.0)
	var skin := SKIN.lerp(Color.WHITE, flash * 0.75)
	var shirt := _shirt.lerp(Color.WHITE, flash * 0.75)

	# Legs shuffle.
	var step := sin(_phase) * 4.0 * (1.0 - fall)
	_ellipse(Vector2(-7, -4 + step), Vector2(5, 5), Color("4a4a5a"))
	_ellipse(Vector2(7, -4 - step), Vector2(5, 5), Color("4a4a5a"))
	# Arms reach toward the survivor (down the screen).
	var arm_swing := sin(_phase * 0.8) * 3.0
	draw_line(Vector2(-12, -22 - bob), Vector2(-10, -4 - bob + arm_swing) + lunge, skin, 6.0)
	draw_line(Vector2(12, -22 - bob), Vector2(10, -4 - bob - arm_swing) + lunge, skin, 6.0)
	# Body and head.
	_ellipse(Vector2(0, -22 - bob) + lunge * 0.4, Vector2(14, 13), shirt)
	draw_line(Vector2(-6, -30 - bob), Vector2(4, -16 - bob), shirt.darkened(0.25), 2.0)
	var head := Vector2(0, -42 - bob) + lunge * 0.6
	draw_circle(head, 14.0, skin)
	_ellipse(head + Vector2(-3, -8), Vector2(10, 6), Color("3d5a32"))
	draw_circle(head + Vector2(-5, 2), 3.2, Color.WHITE)
	draw_circle(head + Vector2(5, 3), 2.4, Color.WHITE)
	draw_circle(head + Vector2(-5, 3), 1.5, Color("7a1f1f"))
	draw_circle(head + Vector2(5, 3.5), 1.2, Color("7a1f1f"))
	draw_line(head + Vector2(-4, 9), head + Vector2(4, 8), Color("3d3d3d"), 2.0)
	draw_set_transform(Vector2.ZERO)

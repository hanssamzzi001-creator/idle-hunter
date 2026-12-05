class_name Zombie
extends Node2D
## Cartoon zombie seen from above. Shambles toward the survivor's cover
## with a swaying walk and reaching arms, bangs on the cover when it
## arrives, flinches back when shot and topples over when it dies.
## A boss zombie is bigger, tougher and has a red shirt.

signal reached_cover
signal attacked

const SKIN := Color("8fcf7a")
const SHIRTS: Array[Color] = [Color("5b8fd8"), Color("d8735b"), Color("9b6bd1"), Color("d8b45b"), Color("5bbfa8")]

var max_hp := 1.0
var hp := 1.0
var is_boss := false
var alive := true
var speed := 46.0
var stop_y := 600.0
var attack_interval := Balance.ZOMBIE_ATTACK_INTERVAL
## Set every frame by the battle (barbed wire slows zombies down).
var speed_mult := 1.0

## Animated pose values.
var flash := 0.0
var fall := 0.0
var lean := 0.0

var _shirt := Color("5b8fd8")
var _size := 1.0
var _phase := 0.0
var _attack_timer := 0.0
var _at_cover := false
var _stagger := 0.0


var boss_kind := ""


func setup(hp_value: float, boss: bool, shirt_index: int, kind := "") -> void:
	max_hp = hp_value
	hp = hp_value
	is_boss = boss
	boss_kind = kind
	_size = 1.8 if boss else 1.0
	_shirt = SHIRTS[shirt_index % SHIRTS.size()]
	speed = randf_range(28.0, 40.0)
	if boss and kind == Balance.BOSS_TANK["name"]:
		_size = 2.0
		_shirt = Color("6b7a5a")
		speed = 22.0
	elif boss:
		_size = 1.6
		_shirt = Color("c0392b")
		speed = 50.0


func _ready() -> void:
	scale = Vector2.ONE * 1.2
	_phase = randf() * TAU
	_attack_timer = randf_range(0.2, 0.8)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)


func _process(delta: float) -> void:
	queue_redraw()
	if not alive:
		return
	_phase += delta * (5.0 if not _at_cover else 8.0)
	if _stagger > 0.0:
		_stagger -= delta
		return
	if not _at_cover:
		position.y += speed * speed_mult * delta
		position.x += sin(_phase * 0.5) * 6.0 * delta
		if position.y >= stop_y:
			position.y = stop_y
			_at_cover = true
			reached_cover.emit()
	else:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attack_timer = attack_interval
			_swing()


func is_at_cover() -> bool:
	return _at_cover


## Move the stopping line (the wall broke, or was rebuilt behind them).
func set_stop_y(y: float) -> void:
	if y > position.y + 1.0:
		_at_cover = false
	stop_y = y


func _swing() -> void:
	var t := create_tween()
	t.tween_property(self, "lean", 1.0, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void: attacked.emit())
	t.tween_property(self, "lean", 0.0, 0.25).set_trans(Tween.TRANS_SINE)


## Returns true when this shot kills the zombie.
func take_hit(damage: float) -> bool:
	if not alive:
		return false
	hp = maxf(hp - damage, 0.0)
	flash = 1.0
	_stagger = 0.12 if not is_boss else 0.05
	var t := create_tween()
	t.tween_property(self, "flash", 0.0, 0.15)
	if not _at_cover:
		t.parallel().tween_property(self, "position:y", position.y - (6.0 if is_boss else 16.0), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if hp <= 0.0:
		_die()
		return true
	return false


## Damage over time (barbed wire): no flash or knockback.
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


## Leaves without dying (boss fight lost).
func retreat() -> void:
	alive = false
	var t := create_tween()
	t.tween_property(self, "position:y", position.y - 140.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(self, "modulate:a", 0.0, 0.6)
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

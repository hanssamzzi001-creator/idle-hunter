class_name SkillButton
extends Button
## An agent skill as a round button (bottom left): icon + name, a dark
## pie while it cools down, a red ring while it is active, a lock (with
## the stage it opens at) before it is unlocked.

var key := ""
var battle: Battle
var diameter := 96.0
var _font: Font
var _state := ""


func _init(skill_key: String, b: Battle, d: float) -> void:
	key = skill_key
	battle = b
	diameter = d
	size = Vector2(d, d)
	flat = true
	focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	pressed.connect(_on_pressed)
	set_meta("no_click", true)
	UiKit.add_tip(self, func() -> String:
		var info: Dictionary = Balance.AGENT_SKILLS[key]
		var head := "%s · %d초마다" % [info["name"], int(info["cd"])]
		if not b.skill_unlocked(key):
			head += " · %s 해금" % Balance.stage_label(int(info["unlock"]))
		return head + "\n" + str(info["desc"]))


func _ready() -> void:
	_font = get_theme_default_font()


func _on_pressed() -> void:
	if battle.cast_skill(key):
		queue_redraw()


func _process(_delta: float) -> void:
	# Redraw on every pie step and every whole second left, and once more
	# when the cooldown ends (a ratio rounded to 0.00 used to leave the
	# last "1" on the button).
	var left: float = battle.skill_cd[key]
	var st := "%s/%.2f/%d/%s/%s" % [battle.skill_unlocked(key), battle.skill_cooldown_ratio(key), ceili(left), left > 0.0, battle.skill_active(key)]
	if st != _state:
		_state = st
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := diameter / 2.0
	var built := battle.skill_unlocked(key)
	var info: Dictionary = Balance.AGENT_SKILLS[key]
	var cd := battle.skill_cooldown_ratio(key)
	var active := battle.skill_active(key)
	draw_circle(c, r, Color(0.04, 0.04, 0.05, 0.72 if built else 0.85))
	var ring := UiKit.ACCENT if active else UiKit.WHITE
	if not built:
		ring = Color(1, 1, 1, 0.3)
	draw_arc(c, r - 2.0, 0.0, TAU, 56, ring, 4.0 if active else 3.0, true)
	var ic := UiKit.icon("lock" if not built else key, int(diameter * 0.42), UiKit.WHITE if built else Color(1, 1, 1, 0.45), 2.2)
	var dim := 0.25 if built and cd > 0.0 else 1.0
	# Unlocked: icon only (its name is on a long press). Locked: the stage.
	var lift := 0.0 if built else diameter * 0.08
	draw_texture(ic, c - ic.get_size() / 2.0 - Vector2(0, lift), Color(1, 1, 1, dim))
	if built and cd > 0.0:
		# Cooldown: a dark pie that unwinds clockwise from the top.
		var pts := PackedVector2Array([c])
		var n := 40
		for i in n + 1:
			var a := -PI / 2.0 + TAU * cd * i / n
			pts.append(c + Vector2(cos(a), sin(a)) * (r - 4.0))
		if pts.size() >= 3:
			draw_colored_polygon(pts, Color(0, 0, 0, 0.72))
		var secs := ceili(float(battle.skill_cd[key]))
		_text(str(secs), c + Vector2(0, 0), 34, UiKit.WHITE)
	if not built:
		_text(Balance.stage_label(int(info["unlock"])), c + Vector2(0, r * 0.6), 19, Color(1, 1, 1, 0.9))


func _text(s: String, center: Vector2, px: int, col: Color) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x
	var at := center + Vector2(-w / 2.0, px * 0.35)
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color.BLACK)
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

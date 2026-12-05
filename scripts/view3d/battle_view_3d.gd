class_name BattleView3D
extends SubViewportContainer
## Draws the battle in 3D (Mixamo characters, low-poly defenses).
## Battle logic still runs on the flat 2D field in screen pixels. Every
## frame this view mirrors it: each 2D point is projected onto the 3D
## ground under the same screen pixel, so the 2D overlays (health bars,
## damage numbers, tracers) stay lined up with the 3D bodies.

const HERO_SCENE := preload("res://assets/models/hero.glb")
const ZOMBIE_SCENE := preload("res://assets/models/zombie.glb")
const DEF := "res://assets/models/defense/"
## Characters are drawn at half life size so more of the street shows.
const HERO_HEIGHT := 0.93
const ZOMBIE_HEIGHT := 0.88
## Props shrink by the same amount in height and depth; walls still span the road.
const PROP_SCALE := 0.5
## Root motion of the zombie clips in model units per second, measured
## from the source FBX, so feet don't slide when the speed changes.
const CLIP_SPEED := {"walk": 1.4708 / 4.0333, "run": 2.6696 / 0.8}
const CORPSE_TIME := 2.6

var battle: Battle
var viewport: SubViewport
var camera: Camera3D
var world: Node3D
var hero3d: Character3D

var _zombies := {}
var _dying: Array[Dictionary] = []
var _mines := {}
var _time := 0.0
var _last_hp := 1.0
var _hero_dead := 0.0
var _hurt_flash := 0.0

var _wall_root: Node3D
var _wall_model: Node3D
var _wall_tier := -1
var _rubble: Node3D
var _wire_root: Node3D
var _wire_tier := -1
var _turret_root: Node3D
var _turret_head: Node3D
var _turret_tier := -1
var _hero_light: OmniLight3D
var _gun_tip: Node3D
var _gun: Node3D
var _arm_aim: ArmAim
var _gun_rest := Vector3.ZERO
var _turret_light: OmniLight3D
var _building_mats: Array[StandardMaterial3D] = []
var _chapter := -1
var _sun: DirectionalLight3D
## Darkness with a flashlight cone, drawn as a cheap 2D layer over the 3D
## view instead of real spot lights and shadows. The battle adds it.
var dark_overlay: ColorRect

const DARK_SHADER := """
shader_type canvas_item;
uniform vec2 field_size = vec2(720.0, 720.0);
uniform vec2 hero = vec2(360.0, 655.0);
uniform vec2 aim = vec2(0.0, -1.0);
void fragment() {
	vec2 d = UV * field_size - hero;
	float dist = length(d);
	float facing = dot(d / max(dist, 0.001), aim);
	float cone = smoothstep(0.82, 0.93, facing) * (1.0 - smoothstep(380.0, 640.0, dist));
	float halo = 1.0 - smoothstep(50.0, 130.0, dist);
	float light = clamp(max(cone, halo * 0.85), 0.0, 1.0);
	COLOR = vec4(0.015, 0.015, 0.03, mix(0.9, 0.0, light));
}
"""


func _init(b: Battle) -> void:
	battle = b
	dark_overlay = ColorRect.new()
	dark_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dark_overlay.size = Vector2(720, Battle.AREA_BOTTOM)
	var sh := Shader.new()
	sh.code = DARK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("field_size", dark_overlay.size)
	dark_overlay.material = mat
	dark_overlay.visible = false


# --- Quality settings (performance test panel) -------------------------------

func set_shadows(on: bool) -> void:
	_sun.shadow_enabled = on


func set_render_scale(scale_3d: float) -> void:
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = scale_3d


func set_dark(on: bool) -> void:
	dark_overlay.visible = on
	_sun.light_energy = 0.5 if on else 1.25


func _update_dark() -> void:
	if not dark_overlay.visible:
		return
	var mat := dark_overlay.material as ShaderMaterial
	mat.set_shader_parameter("hero", battle.hero.position + Vector2(0, -20))
	mat.set_shader_parameter("aim", Vector2.from_angle(battle.hero.aim_angle))


func _ready() -> void:
	process_priority = 100
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	size = Vector2(720, Battle.AREA_BOTTOM)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.size = Vector2i(720, int(Battle.AREA_BOTTOM))
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	_build_lights_and_camera()
	_build_street()
	_build_defenses()
	_build_hero()
	# Debug: "-- closeup" looks at the survivor from close by (projection
	# still uses the main camera).
	if "closeup" in OS.get_cmdline_user_args():
		var close := Camera3D.new()
		close.fov = 32.0
		world.add_child(close)
		var hp := hero3d.position
		if "turret" in OS.get_cmdline_user_args():
			hp = ground(Battle.TURRET_POS)
		if "zombies" in OS.get_cmdline_user_args():
			hp = ground(Vector2(360, 300))
		close.look_at_from_position(hp + Vector3(1.6, 2.4, 2.2), hp + Vector3(0, 0.4, -0.8))
		close.current = true
	battle.hero.shot_fired.connect(_on_hero_shot)
	battle.hero_down.connect(_on_hero_down)
	battle.mine_exploded.connect(_on_mine_exploded)
	GameState.changed.connect(_apply_chapter)
	_apply_chapter()


## The point on the 3D ground under a pixel of the 2D battle field.
func ground(p: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(p)
	var dir := camera.project_ray_normal(p)
	if absf(dir.y) < 0.0001:
		return origin
	return origin + dir * (-origin.y / dir.y)


func _heading(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(d.x, d.z)


# --- Building the scene ----------------------------------------------------

func _build_lights_and_camera() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1b1f27")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8a9ab4")
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.light_color = Color("e6ecff")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0
	world.add_child(sun)
	sun.look_at_from_position(Vector3(-5, 12, 4), Vector3.ZERO)

	camera = Camera3D.new()
	camera.fov = 32.0
	camera.near = 1.0
	camera.far = 120.0
	world.add_child(camera)
	camera.look_at_from_position(Vector3(0, 12.74, 7.52), Vector3.ZERO)
	camera.current = true


func _mat(color: Color, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _box(size3: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size3
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	(parent if parent else world).add_child(mi)
	return mi


func _road_half_width() -> float:
	var y := Battle.WALL_POS.y
	return (ground(Vector2(Battle.ROAD_RIGHT, y)).x - ground(Vector2(Battle.ROAD_LEFT, y)).x) / 2.0


func _build_street() -> void:
	var cx := ground(Vector2(360, Battle.WALL_POS.y)).x
	var hw := _road_half_width()
	_box(Vector3(80, 0.1, 90), Vector3(cx, -0.05, -20), _mat(Color("8d8a83")))
	_box(Vector3(hw * 2.0, 0.1, 90), Vector3(cx, 0.0, -20), _mat(Color("43464d")))
	var curb := _mat(Color("b9b4aa"))
	for side in [-1.0, 1.0]:
		_box(Vector3(0.25, 0.18, 90), Vector3(cx + side * (hw + 0.12), 0.09, -20), curb)
	var dash := _mat(Color("e2b93b"), 0.6)
	var z := -60.0
	while z < 20.0:
		_box(Vector3(0.14, 0.02, 1.1), Vector3(cx, 0.06, z), dash)
		z += 2.2
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	var crack := _mat(Color("2f3237"))
	for i in 10:
		var c := _box(Vector3(rng.randf_range(0.6, 1.4), 0.02, 0.05), Vector3(cx + rng.randf_range(-hw + 0.5, hw - 0.5), 0.055, rng.randf_range(-22, 8)), crack)
		c.rotation.y = rng.randf_range(0, PI)
	# Buildings line both sides; their colours follow the chapter.
	for side in [-1.0, 1.0]:
		var bz := -46.0
		var k := 0
		while bz < 16.0:
			var depth := rng.randf_range(4.5, 7.0)
			var h := rng.randf_range(3.5, 8.5) * PROP_SCALE
			var m := _mat(Color.WHITE)
			_building_mats.append(m)
			var x: float = cx + side * (hw + 1.0 + 3.5)
			var b := _box(Vector3(7.0, h, depth - 0.3), Vector3(x, h / 2.0, bz + depth / 2.0), m)
			b.set_meta("k", k)
			_box(Vector3(6.2, 0.15, depth - 1.0), Vector3(x, h + 0.08, bz + depth / 2.0), _mat(Color("2b2b2b")))
			if rng.randf() < 0.6:
				_box(Vector3(0.5, 0.3, 0.4), Vector3(x + rng.randf_range(-2, 2), h + 0.3, bz + depth / 2.0), _mat(Color("8a8d90"), 0.6, 0.3))
			var lit := rng.randf() < 0.35
			var win := _mat(Color("ffcf7a") if lit else Color("1a2026"), 0.4)
			if lit:
				win.emission_enabled = true
				win.emission = Color("ffb050")
				win.emission_energy_multiplier = 0.8
			_box(Vector3(0.05, 0.9, 1.2), Vector3(x - side * 3.52, h * 0.55, bz + depth / 2.0), win)
			bz += depth
			k += 1
	# A few wrecked cars and crates on the sidewalks.
	var car_cols: Array[Color] = [Color("7a2e2a"), Color("2e4f7a"), Color("6b6b6b")]
	for i in 3:
		var side := -1.0 if i % 2 == 0 else 1.0
		var car := Node3D.new()
		world.add_child(car)
		var body := _mat(car_cols[i], 0.5, 0.4)
		_box(Vector3(1.8, 0.55, 4.0), Vector3(0, 0.45, 0), body, car)
		_box(Vector3(1.6, 0.5, 2.0), Vector3(0, 0.95, -0.1), _mat(Color("20262c"), 0.2, 0.6), car)
		car.scale = Vector3.ONE * PROP_SCALE
		car.position = Vector3(cx + side * (hw + 0.9), 0, -14.0 + i * 7.5)
		car.rotation.y = side * 0.25 + rng.randf_range(-0.1, 0.1)
	var crate := _mat(Color("8a6332"))
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var c := _box(Vector3(0.35, 0.35, 0.35), Vector3(cx + side * (hw + 0.5), 0.18, rng.randf_range(-18, 6)), crate)
		c.rotation.y = rng.randf_range(0, 1)
	# Warm street light behind the survivor.
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ffb050")
	lamp.light_energy = 2.2
	lamp.omni_range = 7.0
	lamp.position = ground(Vector2(150, 690)) + Vector3(0, 2.5, 0)
	world.add_child(lamp)
	for n in world.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _apply_chapter() -> void:
	var chapter := Balance.chapter(GameState.stage)
	if chapter == _chapter:
		return
	_chapter = chapter
	var palette: Array[Color] = [Color("8a5a50"), Color("5b6f8c"), Color("8c7a4f"), Color("5f7f63"), Color("7d6080")]
	var hue_shift := fmod(0.05 + (chapter - 1) * 0.13, 1.0)
	for i in _building_mats.size():
		var c := palette[(i + chapter) % palette.size()]
		c.h = fmod(c.h + hue_shift * 0.3, 1.0)
		_building_mats[i].albedo_color = c


func _load_model(file: String) -> Node3D:
	var n := (load(DEF + file) as PackedScene).instantiate() as Node3D
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return n


## Width of a model along X (in its own units).
func _model_width(n: Node3D) -> float:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := Transform3D()
		var p: Node = m
		while p != n:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		var b := t * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return maxf(box.size.x, 0.01)


func _build_defenses() -> void:
	_wall_root = Node3D.new()
	world.add_child(_wall_root)
	_wall_root.position = ground(Battle.WALL_POS)
	_rubble = Node3D.new()
	_wall_root.add_child(_rubble)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var hw := _road_half_width()
	var stone := _mat(Color("5f5a52"))
	for i in 14:
		var s := rng.randf_range(0.12, 0.25)
		var r := _box(Vector3(s, s * 0.6, s), Vector3(rng.randf_range(-hw, hw), s * 0.3, rng.randf_range(-0.4, 0.4)), stone, _rubble)
		r.rotation = Vector3(rng.randf(), rng.randf() * 3.0, rng.randf())
	_rubble.visible = false

	_wire_root = Node3D.new()
	world.add_child(_wire_root)
	_wire_root.position = ground(Battle.WIRE_POS)

	_turret_root = Node3D.new()
	world.add_child(_turret_root)
	_turret_root.position = ground(Battle.TURRET_POS)
	_turret_light = OmniLight3D.new()
	_turret_light.light_color = Color("ffc070")
	_turret_light.omni_range = 4.0
	_turret_light.light_energy = 0.0
	_turret_light.position = Vector3(0, 0.8, -1.0)
	_turret_root.add_child(_turret_light)


func _sync_defenses(delta: float) -> void:
	var w := battle.wall
	var tier := 1 if w.level < 5 else 2 if w.level < 10 else 3 if w.level < 20 else 4 if w.level < 40 else 5
	if tier != _wall_tier:
		_wall_tier = tier
		if _wall_model:
			_wall_model.queue_free()
		_wall_model = _load_model("cover_lv%d.glb" % tier)
		_wall_root.add_child(_wall_model)
		var ws := _road_half_width() * 2.0 / _model_width(_wall_model)
		_wall_model.scale = Vector3(ws, ws * PROP_SCALE, ws * PROP_SCALE)
	_wall_model.visible = not w.broken
	_rubble.visible = w.broken
	_wall_model.position.x = randf_range(-1.0, 1.0) * w._shake * 0.06

	var wire_lv := battle.wire.level
	var wt := 0 if wire_lv <= 0 else 1 if wire_lv < 10 else 2 if wire_lv < 30 else 3
	if wt != _wire_tier:
		_wire_tier = wt
		for c in _wire_root.get_children():
			c.queue_free()
		if wt > 0:
			var m := _load_model("wire_lv%d.glb" % wt)
			_wire_root.add_child(m)
			var s := _road_half_width() * 2.0 / _model_width(m)
			m.scale = Vector3(s, s * PROP_SCALE, s * PROP_SCALE)
	_wire_root.rotation.z = sin(_time * 30.0) * battle.wire._wobble * 0.03

	var tu := battle.turret
	var tt := 0 if tu.level <= 0 else 1 if tu.level < 10 else 2 if tu.level < 30 else 3
	if tt != _turret_tier:
		_turret_tier = tt
		for c in _turret_root.get_children():
			if c != _turret_light:
				c.queue_free()
		_turret_head = null
		if tt > 0:
			var holder := Node3D.new()
			holder.scale = Vector3.ONE * 0.011 * 0.65
			_turret_root.add_child(holder)
			holder.add_child(_load_model("turret_base.glb"))
			_turret_head = Node3D.new()
			holder.add_child(_turret_head)
			var head := _load_model("turret_head_lv%d.glb" % tt)
			# The exported head carries a stray 90-degree tilt on its root that
			# points the barrel at the sky; its height (58) is already built in.
			if head.get_child_count() > 0 and head.get_child(0) is Node3D:
				(head.get_child(0) as Node3D).rotation = Vector3.ZERO
			_turret_head.add_child(head)
	if _turret_head:
		var target := ground(tu.position + Vector2(0, -14) + Vector2.from_angle(tu.aim_angle) * 80.0)
		_turret_head.rotation.y = _heading(_turret_root.position, target) + PI
		_turret_head.get_child(0).position.z = tu.recoil * 12.0
	_turret_light.light_energy = tu.flash * 3.0
	if _turret_head:
		_turret_light.position = Vector3(0, 0.5, 0) + Vector3(0, 0, -0.8).rotated(Vector3.UP, _turret_head.rotation.y)

	# Mines.
	var lv := int(GameState.defenses["mine"])
	var seen := {}
	for m in battle.mines():
		var id := m.get_instance_id()
		seen[id] = true
		if not _mines.has(id):
			var node := _load_model("mine_lv%d.glb" % (1 if lv < 20 else 3))
			world.add_child(node)
			_mines[id] = node
		var n: Node3D = _mines[id]
		n.position = ground(m.position)
		n.scale = Vector3.ONE * 0.008 * m.scale.x
		var led := n.find_child("led", true, false) as Node3D
		if led:
			led.visible = m.armed and fmod(_time + float(id % 7) * 0.1, 0.8) < 0.4
	for id in _mines.keys():
		if not seen.has(id):
			(_mines[id] as Node3D).queue_free()
			_mines.erase(id)


func _flash_at(pos: Vector3, color: Color, energy: float, radius: float, time: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.position = pos + Vector3(0, 0.8, 0)
	world.add_child(l)
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, time)
	t.tween_callback(l.queue_free)


func _on_mine_exploded(at: Vector2) -> void:
	_flash_at(ground(at), Color("ff9a40"), 6.0, 6.0, 0.45)


# --- Survivor ----------------------------------------------------------------

func _build_hero() -> void:
	hero3d = Character3D.new(HERO_SCENE, HERO_HEIGHT)
	world.add_child(hero3d)
	hero3d.position = ground(battle.hero.position)
	hero3d.rotation.y = PI
	hero3d.play("idle", 0.0)
	_attach_gun()
	_hero_light = OmniLight3D.new()
	_hero_light.light_color = Color("ffd08a")
	_hero_light.omni_range = 4.5
	_hero_light.light_energy = 0.0
	world.add_child(_hero_light)
	var rim := OmniLight3D.new()
	rim.light_color = Color("6ad0ff")
	rim.light_energy = 0.8
	rim.omni_range = 3.0
	rim.position = hero3d.position + Vector3(0, 0.8, 0.4)
	world.add_child(rim)


## The packed clips have no two-handed rifle pose, so the rifle is fixed
## to the chest, pointing where the body faces, ArmAim brings both hands
## onto it, and the survivor kneels behind the barricade while firing.
func _attach_gun() -> void:
	var chest := hero3d.bone_attachment("mixamorig_Spine2")
	if chest == null:
		return
	var skel := chest.get_parent() as Skeleton3D
	var rest := skel.get_bone_global_rest(skel.find_bone("mixamorig_Spine2"))
	var k := (HERO_HEIGHT / 1.85) / hero3d.model_scale  # meters on a 1.85 m person -> model units
	var gun := Node3D.new()
	chest.add_child(gun)
	# Barrel (-Z) toward the model's front (+Z), raised to make up for the
	# kneeling pose leaning forward.
	var want := Basis.looking_at(Vector3(0, 0.5, 1).normalized(), Vector3.UP)
	gun.basis = (rest.basis.inverse() * want).scaled(Vector3.ONE * k)
	gun.position = rest.basis.inverse() * (Vector3(0.0, -0.1, 0.16) * k)
	var metal := _mat(Color("23272e"), 0.4, 0.6)
	_box(Vector3(0.06, 0.09, 0.62), Vector3(0, 0.02, -0.16), metal, gun)
	_box(Vector3(0.04, 0.04, 0.22), Vector3(0, 0.03, -0.56), metal, gun)
	_box(Vector3(0.05, 0.13, 0.06), Vector3(0, -0.08, -0.08), metal, gun)
	_box(Vector3(0.06, 0.1, 0.22), Vector3(0, 0.0, 0.22), _mat(Color("3a3f48"), 0.6), gun)
	_gun = gun
	# Both arms reach forward to hold it.
	_arm_aim = ArmAim.new()
	_arm_aim.grip_offset = Vector3(0, -0.1, 0.42) * k
	_arm_aim.influence = 0.0
	skel.add_child(_arm_aim)
	_gun_tip = Node3D.new()
	_gun_tip.position = Vector3(0, 0.03, -0.68)
	gun.add_child(_gun_tip)


## Screen point of the rifle's muzzle, for tracers.
func hero_muzzle() -> Vector2:
	if _gun_tip:
		return camera.unproject_position(_gun_tip.global_position)
	return battle.hero.position + Vector2(0, -20)


## Screen point of a zombie's chest, where shots aim.
func aim_point(z: Zombie) -> Vector2:
	var c: Character3D = _zombies.get(z.get_instance_id())
	if c:
		return camera.unproject_position(c.global_position + Vector3(0, c.height * 0.75, 0))
	return z.position + Vector2(0, -20)


## Screen point of the turret's barrel end.
func turret_muzzle() -> Vector2:
	if _turret_head:
		return camera.unproject_position(_turret_root.global_position + _turret_light.position)
	return battle.turret.position


func _on_hero_shot(_muzzle: Vector2) -> void:
	_hero_light.light_energy = 2.5


func _on_hero_down() -> void:
	_hero_dead = 2.2
	hero3d.replay("death", 0.15, 1.6)


func _sync_hero(delta: float) -> void:
	var h := battle.hero
	# Stand a step back so the body clears the barricade.
	hero3d.position = ground(h.position) + Vector3(0, 0, 0.15)
	var target := ground(h.position + Vector2.from_angle(h.aim_angle) * 120.0)
	hero3d.rotation.y = lerp_angle(hero3d.rotation.y, _heading(hero3d.position, target), minf(delta * 14.0, 1.0))
	_hero_light.light_energy = move_toward(_hero_light.light_energy, 0.0, delta * 14.0)
	_hero_light.position = hero3d.position + Vector3(0, 0.8, 0) + Vector3(0, 0, 0.6).rotated(Vector3.UP, hero3d.rotation.y)
	if h.hp_ratio < _last_hp - 0.001:
		_hurt_flash = 1.0
	_last_hp = h.hp_ratio
	_hurt_flash = move_toward(_hurt_flash, 0.0, delta * 5.0)
	hero3d.set_flash(_hurt_flash * 0.6)
	if _hero_dead > 0.0:
		_hero_dead -= delta
		return
	var any_target := not battle.zombies().is_empty()
	hero3d.play("crouch" if any_target else "idle", 0.3)
	if _arm_aim:
		_arm_aim.influence = move_toward(_arm_aim.influence, 1.0 if any_target else 0.0, delta * 4.0)
	# Recoil: the rifle kicks back along its own axis on each shot.
	if _gun:
		if _gun_rest == Vector3.ZERO:
			_gun_rest = _gun.position
		var back := _gun.basis.z.normalized() * battle.hero.recoil * 0.06 / hero3d.model_scale
		_gun.position = _gun_rest + back


# --- Zombies -------------------------------------------------------------------

func _new_zombie(z: Zombie) -> Character3D:
	var height := ZOMBIE_HEIGHT
	var tint := Color.WHITE.darkened(randf_range(0.0, 0.2))
	if z.is_boss and z.boss_kind == Balance.BOSS_TANK["name"]:
		height *= 1.45
		tint = Color(0.75, 0.95, 0.6)
	elif z.is_boss:
		height *= 1.3
		tint = Color(1.0, 0.55, 0.5)
	var c := Character3D.new(ZOMBIE_SCENE, height)
	world.add_child(c)
	c.position = ground(z.position)
	c.rotation.y = 0.0
	if tint != Color.WHITE:
		c.tint(tint)
	c.play("run" if _is_charger(z) else "walk", 0.0)
	if c.anim:
		c.anim.seek(randf() * c.anim.current_animation_length, true)
	return c


func _is_charger(z: Zombie) -> bool:
	return z.is_boss and z.boss_kind != Balance.BOSS_TANK["name"]


func _sync_zombies(delta: float) -> void:
	var seen := {}
	for z in battle.all_zombies():
		var id := z.get_instance_id()
		seen[id] = true
		if not _zombies.has(id):
			# A dead zombie stays in the field for its fall; its body is
			# already in _dying, so never build a second one for it.
			if not z.alive and z.hp <= 0.0:
				continue
			_zombies[id] = _new_zombie(z)
		var c: Character3D = _zombies[id]
		var pos := ground(z.position)
		var speed := (pos - c.position).length() / maxf(delta, 0.0001)
		c.position = pos
		c.set_flash(z.flash)
		if z.alive:
			c.rotation.y = lerp_angle(c.rotation.y, _heading(pos, hero3d.position), minf(delta * 6.0, 1.0))
			if z.is_at_cover():
				c.play("attack", 0.2, 1.5)
			else:
				var clip := "run" if _is_charger(z) else "walk"
				var ref: float = CLIP_SPEED[clip] * c.model_scale
				c.play(clip, 0.25, clampf(speed / ref, 0.6, 3.0) if speed > 0.01 else 1.0)
		elif z.hp <= 0.0:
			_zombies.erase(id)
			c.set_flash(0.0)
			c.play("death" if randf() < 0.5 else "death2", 0.12, 1.3)
			_dying.append({"c": c, "t": 0.0})
		else:
			# Leaving (the boss fight was lost or the survivor fell).
			c.rotation.y = lerp_angle(c.rotation.y, PI, minf(delta * 8.0, 1.0))
			c.play("run", 0.2, 1.0)
	for id in _zombies.keys():
		if not seen.has(id):
			(_zombies[id] as Character3D).queue_free()
			_zombies.erase(id)
	for d in _dying.duplicate():
		d["t"] += delta
		var c: Character3D = d["c"]
		if d["t"] > CORPSE_TIME - 0.8:
			c.position.y -= delta * 1.2
		if d["t"] > CORPSE_TIME:
			c.queue_free()
			_dying.erase(d)


func _process(delta: float) -> void:
	_time += delta
	_sync_hero(delta)
	_sync_zombies(delta)
	_sync_defenses(delta)
	_update_dark()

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
const HERO_HEIGHT := 1.25  # 68% of a 1.85 m person (이드: 50% read small; raised for the tier looks)
const ZOMBIE_HEIGHT := 1.06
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
var _loot: Node3D
var _time := 0.0
var _last_hp := 1.0
var _hero_dead := 0.0
var _hurt_flash := 0.0

var _hero_light: OmniLight3D
var _gun_tip: Node3D
var _gun: Node3D
var _arm_aim: ArmAim
## Debug "-- standidle": keep the standing idle pose (to check the gun).
## 0 kneeling/aiming .. 1 standing idle (gun carried low-ready).
var _stand := 0.0
const AIM_PITCH_DOWN := 0.5
const AIM_PITCH_UP := 0.3
const AIM_SWING := 0.7  # rad the muzzle may point off the body's facing
const STAND_TURN := 0.9  # rad the muzzle turns toward the left hand when standing
const STAND_DIP := 0.45  # rad the muzzle drops when standing (low ready: butt stays in the shoulder)
var _debug_walk := "walkpose" in OS.get_cmdline_user_args()
var _debug_stand := "standidle" in OS.get_cmdline_user_args()
var _gun_rest := Vector3.ZERO
var _env: Environment
## The survivor's flashlight: the only real shadowed light in the scene.
var _flash: SpotLight3D
## A faint additive beam on the floor that sells the flashlight.
var _beam: MeshInstance3D
var _halo: OmniLight3D
var _dark := true
## Daylight look (이드 chose it 2026-12-12): sunlit abandoned building in
## natural colours. "-- night" brings back the dark flashlight search.
var _day := not "night" in OS.get_cmdline_user_args()
var _sun: DirectionalLight3D
## Rooms of the floor being searched; each lights up once it is cleared.
var _rooms: Array[Dictionary] = []
var _stage := -1
var _blood: Array[Dictionary] = []
## 2D layer above the 3D view (laser sight). The battle adds it.
var overlay: Control

const RED := Color("e0202a")
func _init(b: Battle) -> void:
	battle = b
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.size = Vector2(720, Battle.AREA_BOTTOM)


# --- Quality settings (performance test panel) -------------------------------

func set_shadows(on: bool) -> void:
	_flash.shadow_enabled = on


func set_render_scale(scale_3d: float) -> void:
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = scale_3d


## Off = every room lit, for checking the layout.
func set_dark(on: bool) -> void:
	_dark = on
	if _day:
		return
	_env.ambient_light_energy = 0.025 if on else 0.9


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
	_build_floor()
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
			hp = ground(battle.turret.position)
		if "zombies" in OS.get_cmdline_user_args():
			hp = ground(Vector2(360, 330))
		if "wide" in OS.get_cmdline_user_args():
			close.fov = 40.0
			close.look_at_from_position(hp + Vector3(0.6, 5.2, 3.2), hp + Vector3(0, 0, -1.4))
		elif "mid" in OS.get_cmdline_user_args():
			close.look_at_from_position(hp + Vector3(1.2, 2.6, 2.8), hp + Vector3(0, 0.45, 0))
		elif "front" in OS.get_cmdline_user_args():
			close.look_at_from_position(hp + Vector3(0.8, 2.0, -1.6), hp + Vector3(0, 0.35, -0.3))
		elif "side" in OS.get_cmdline_user_args():
			close.look_at_from_position(hp + Vector3(5.0, 1.6, 0.0), hp + Vector3(0, 0.9, 0))
		elif "rear" in OS.get_cmdline_user_args():
			close.look_at_from_position(hp + Vector3(2.0, 3.0, 4.5), hp + Vector3(0, 0.9, 0))
		else:
			close.look_at_from_position(hp + Vector3(1.6, 2.4, 2.2), hp + Vector3(0, 0.4, -0.8))
		close.current = true
		if "front" in OS.get_cmdline_user_args() or "orbit" in OS.get_cmdline_user_args() or "profile" in OS.get_cmdline_user_args():
			_close_cam = close
		if "boss" in OS.get_cmdline_user_args():
			_boss_cam = close  # "-- closeup boss": follows the final boss
	battle.hero.shot_fired.connect(_on_hero_shot)
	battle.hero_down.connect(_on_hero_down)
	battle.mine_exploded.connect(_on_mine_exploded)
	battle.drone_ability.connect(_on_drone_ability)
	battle.zombie_hit.connect(_on_zombie_hit)


## The point on the 3D ground under a world pixel. The camera is
## orthographic, so this is a fixed linear map, and scrolling the camera
## by some world pixels moves everything on screen by exactly that much.
func ground(p: Vector2) -> Vector3:
	return _g0 + _gx * p.x + _gy * p.y


var _g0 := Vector3.ZERO
var _gx := Vector3.RIGHT
var _gy := Vector3.BACK
var _cam_home := Vector3.ZERO


func _ground_ray(cam: Camera3D, p: Vector2) -> Vector3:
	var origin := cam.project_ray_origin(p)
	var dir := cam.project_ray_normal(p)
	return origin + dir * (-origin.y / dir.y)


## The crouch and walk clips twist the chest, so the gun (carried on the
## chest) is turned every frame in world space. It follows the survivor's
## aim heading (which swings at the gun's turn rate) and tilts to the
## target's chest height; a red laser runs from the muzzle to where it
## points, with a dot that lights up once it lies on the zombie.
func _point_gun(_yaw: float) -> void:
	if _gun == null or not _gun.is_inside_tree():
		return
	var h := battle.hero
	var end2d := battle.laser_end()
	var end3d := ground(end2d) + Vector3(0, HERO_HEIGHT * 0.62, 0)
	var tg: Zombie = battle.aim_subject
	if tg != null:
		var c: Character3D = _zombies.get(tg.get_instance_id())
		if c:
			end3d.y = c.global_position.y + c.height * 0.6
	var dir := end3d - _gun.global_position
	if dir.length() < 0.3:
		dir = ground(h.position + Vector2.from_angle(h.aim_angle) * 60.0) - ground(h.position)
	var sc := _gun.global_basis.get_scale()
	# Where the gun points, as yaw from where the body faces and pitch.
	# The butt stays in the right shoulder, so the muzzle may only swing
	# so far either side of the chest (the body turns for the rest; a gun
	# aimed behind the shooter swung through the body). Standing, it is
	# carried low ready: muzzle down and in toward the left hand.
	var body := Vector3(hero3d.global_basis.z.x, 0, hero3d.global_basis.z.z).normalized()
	var flat := Vector3(dir.x, 0, dir.z)
	var yaw_off := body.signed_angle_to(flat.normalized(), Vector3.UP) if flat.length() > 0.001 else 0.0
	yaw_off = clampf(yaw_off, -AIM_SWING, AIM_SWING)
	# Kept near level: a close target below had the muzzle 45 degrees down
	# and the gun read as held at the hip.
	var pitch := clampf(atan2(dir.y, flat.length()), -AIM_PITCH_DOWN, AIM_PITCH_UP)
	_dbg_aim = Vector2(yaw_off, pitch)
	yaw_off = lerpf(yaw_off, STAND_TURN, _stand)
	pitch = lerpf(pitch, -STAND_DIP, _stand)
	var f := body.rotated(Vector3.UP, yaw_off)
	dir = f * cos(pitch) + Vector3.UP * sin(pitch)
	# The gun's barrel runs along its -Z.
	_gun.global_basis = Basis.looking_at(dir.normalized(), Vector3.UP).scaled(sc)
	_sync_laser(end3d)


var _laser: MeshInstance3D
var _laser_dot: MeshInstance3D


func _laser_mat(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 0.12, 0.12, alpha)
	m.no_depth_test = false
	return m


func _sync_laser(end3d: Vector3) -> void:
	if _gun_tip == null:
		return
	if _laser == null:
		_laser = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.03, 0.03, 1.0)
		_laser.mesh = bm
		_laser.material_override = _laser_mat(0.55)
		_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hero3d.get_parent().add_child(_laser)
		_laser_dot = MeshInstance3D.new()
		var sm := SphereMesh.new()
		# A small point, not a ball: a big additive sphere half sunk into
		# the body lit the whole chest red.
		sm.radius = 0.022
		sm.height = 0.044
		_laser_dot.mesh = sm
		_laser_dot.material_override = _laser_mat(0.95)
		_laser_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hero3d.get_parent().add_child(_laser_dot)
	var from := _gun_tip.global_position
	var v := end3d - from
	# Straight out of the barrel: the gun's aim is clamped (butt in the
	# shoulder), and a beam drawn to the target bent at the muzzle.
	v = -_gun.global_basis.z.normalized() * v.length()
	end3d = from + v
	# Only while the gun is on a zombie it can see (not into empty rooms).
	# Only while the gun is on a live zombie: on a dying one the dot stayed
	# on its chest as a glowing red patch (이드 2026-12-22).
	var tg: Zombie = battle.aim_subject
	var show := v.length() > 0.2 and _hero_dead <= 0.0 and tg != null and tg.hp > 0.0
	_laser.visible = show
	_laser_dot.visible = show
	if not show:
		return
	_laser.global_transform = Transform3D(Basis.looking_at(v.normalized(), Vector3.UP).scaled_local(Vector3(1, 1, v.length())), from + v / 2.0)
	_laser_dot.global_position = end3d
	var lock := battle.aim_locked
	_laser_dot.scale = Vector3.ONE * (1.3 if lock else 0.9)
	(_laser.material_override as StandardMaterial3D).albedo_color.a = 0.95 if lock else 0.6


## World pixel -> screen pixel, for 2D things drawn over the view.
func to_screen(p: Vector2) -> Vector2:
	return battle.to_screen(p)


func _heading(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(d.x, d.z)


# --- Building the scene ----------------------------------------------------

func _build_lights_and_camera() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("050506")
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("b8c0d0")
	_env.ambient_light_energy = 0.025
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if _day:
		# Daylight: warm sun from the upper left, soft sky fill.
		_env.background_color = Color("5c5446")
		_env.ambient_light_color = Color("cfd6df")
		_env.ambient_light_energy = 0.45
		_sun = DirectionalLight3D.new()
		_sun.light_color = Color("ffe6c2")
		_sun.light_energy = 0.9
		_sun.shadow_enabled = true
		_sun.shadow_bias = 0.05
		_sun.shadow_blur = 1.5
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun.directional_shadow_max_distance = 30.0
		_sun.rotation = Vector3(deg_to_rad(-68.0), deg_to_rad(-35.0), 0.0)
		world.add_child(_sun)
	var we := WorldEnvironment.new()
	we.environment = _env
	world.add_child(we)

	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8.6 * Battle.AREA_BOTTOM / 720.0  # same scale whatever the field height
	camera.near = 1.0
	camera.far = 60.0
	world.add_child(camera)
	# Almost straight down, like searching a floor plan.
	camera.look_at_from_position(Vector3(0, 14.2, 4.3), Vector3.ZERO)
	camera.current = true
	_cam_home = camera.position
	_g0 = _ground_ray(camera, Vector2.ZERO)
	_gx = _ground_ray(camera, Vector2(100, 0)) - _g0
	_gx /= 100.0
	_gy = _ground_ray(camera, Vector2(0, 100)) - _g0
	_gy /= 100.0
	# Zoom about the middle of the view (the floor mapping above stays at
	# the base scale; Battle.to_screen/to_world add the zoom).
	camera.size /= Battle.zoom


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


## Meters per battle-field pixel near the middle of the floor.
func _px_m() -> float:
	return (ground(Vector2(460, 450)).x - ground(Vector2(360, 450)).x) / 100.0


## Small grey floor textures, made in code so the build stays light.
func _floor_texture(kind: String) -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	for y in n:
		for x in n:
			var v := 0.5
			match kind:
				"wood":
					var plank := y / 8
					v = 0.42 + float((plank * 37) % 5) * 0.03 + sin(float(x + plank * 13) * 0.4) * 0.015
					if y % 8 == 0 or (x + plank * 23) % 64 == 0:
						v = 0.2
				"tile":
					v = 0.62 if ((x / 16) + (y / 16)) % 2 == 0 else 0.55
					if x % 16 == 0 or y % 16 == 0:
						v = 0.32
				"check":
					v = 0.72 if ((x / 8) + (y / 8)) % 2 == 0 else 0.4
				"paving":
					# Interlocking blocks in a running bond.
					var row := y / 10
					v = 0.6 + float((row * 7 + (x + row * 10) / 20) % 3) * 0.03
					if y % 10 == 0 or (x + (row % 2) * 10) % 20 == 0:
						v = 0.38
				"asphalt":
					v = 0.5
				"marble":
					v = 0.8 + sin(float(x + y) * 0.35 + sin(float(y) * 0.5) * 2.0) * 0.03
					if x % 32 == 0 or y % 32 == 0:
						v = 0.6
				"terrazzo":
					v = 0.66 + (0.16 if (x * 13 + y * 29) % 17 == 0 else 0.0) - (0.18 if (x * 7 + y * 31) % 23 == 0 else 0.0)
					if x % 32 == 0 or y % 32 == 0:
						v = 0.48
				"carpet":
					# Woven squares turned a quarter each time.
					var cb := ((x / 16) + (y / 16)) % 2 == 0
					v = 0.6 + (0.05 if ((x if cb else y) / 2) % 2 == 0 else -0.03)
				"metal":
					# Tread plate: short raised bars, alternately slanted.
					var cx2 := x % 8
					var cy2 := y % 8
					var bar := cx2 == cy2 if ((x / 8) + (y / 8)) % 2 == 0 else cx2 == 7 - cy2
					v = 0.78 if bar and cx2 > 1 and cx2 < 6 else 0.6
					if x % 64 == 0 or y % 64 == 0:
						v = 0.36
				"epoxy", "clean":
					v = 0.66
					if x == 0 or y == 0:
						v = 0.56
				"bath":
					v = 0.72 if x % 6 != 0 and y % 6 != 0 else 0.5
				"clay":
					v = 0.62 + sin(float(x) * 0.5) * sin(float(y) * 0.43) * 0.05
				"lino":
					v = 0.62 + (0.05 if (x / 32 + y / 32) % 2 == 0 else 0.0)
				"wetstone":
					var rw := y / 16
					v = 0.5 + float((rw * 5 + (x + rw * 12) / 24) % 4) * 0.05
					if y % 16 == 0 or (x + rw * 12) % 24 == 0:
						v = 0.24
				"dirt":
					v = 0.68 + sin(float(x) * 0.7 + float(y) * 0.3) * 0.02 + (0.06 if (x * 7 + y * 13) % 29 == 0 else 0.0)
				_:
					v = 0.45
			v += rng.randf_range(-0.03, 0.03)
			img.set_pixel(x, y, Color(v, v, v))
	if kind == "concrete":
		# Two hairline cracks that wander (short equal dashes read as a
		# printed pattern once the floor is seen whole).
		for i in 2:
			var cx := rng.randi() % n
			var cy := rng.randi() % n
			for k in 26:
				cx = (cx + 1) % n
				cy = (cy + rng.randi_range(-1, 1) + n) % n
				img.set_pixel(cx, cy, Color(0.37, 0.37, 0.37))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A material whose own glow is the room's light. Rooms are lit by
## emission instead of real lights, which costs almost nothing.
func _room_mat(tex: Texture2D, color := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.0
	m.set_meta("base", color)
	if tex:
		m.albedo_texture = tex
		m.emission_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


## Ground quad under a rectangle of the battle field; UVs follow world
## meters so tiles keep one size.
func _floor_quad(r: Rect2, mat: Material, tile := 1.6, parent: Node3D = null) -> MeshInstance3D:
	var pts: Array[Vector3] = [ground(r.position), ground(Vector2(r.end.x, r.position.y)), ground(r.end), ground(Vector2(r.position.x, r.end.y))]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = pts[i]
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(p.x, p.z) / tile)
		st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	(parent if parent else world).add_child(mi)
	return mi


## A wall along the floor between two field points: black block with a
## grey rim, like a floor plan. Boxes are collected and merged into a few
## meshes (big generated floors have well over a hundred walls).
func _wall(a: Vector2, b: Vector2, boxes: Dictionary) -> void:
	var p := ground(a)
	var q := ground(b)
	var len := p.distance_to(q)
	var t := Transform3D(Basis(Vector3.UP, _heading(p, q)), (p + q) / 2.0)
	boxes["rim"].append([Vector3(0.2, 0.5, len + 0.2), t * Transform3D(Basis(), Vector3(0, 0.25, 0))])
	boxes["top"].append([Vector3(0.12, 0.5, len + 0.12), t * Transform3D(Basis(), Vector3(0, 0.255, 0))])
	# Unseen, tall shadow caster so the flashlight stops at walls.
	boxes["shadow"].append([Vector3(0.14, 3.0, len), t * Transform3D(Basis(), Vector3(0, 1.5, 0))])


## One mesh from many boxes ([size, transform]).
func _merged(boxes: Array, mat: Material, parent: Node3D) -> MeshInstance3D:
	if boxes.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bx in boxes:
		if bx.size() > 2:
			# Round piece: a cylinder (table, tank, plant pot).
			var cm := CylinderMesh.new()
			var sz: Vector3 = bx[0]
			cm.top_radius = minf(sz.x, sz.z) / 2.0
			cm.bottom_radius = cm.top_radius
			cm.height = sz.y
			cm.radial_segments = 20
			cm.rings = 1
			st.append_from(cm, 0, bx[1])
			continue
		var bm := BoxMesh.new()
		bm.size = bx[0]
		st.append_from(bm, 0, bx[1])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


var _wall_rim: StandardMaterial3D
var _floor_root: Node3D
var _wall_top: StandardMaterial3D


func _build_floor() -> void:
	_floor_root = Node3D.new()
	world.add_child(_floor_root)
	world.move_child(_floor_root, 0)
	_rooms.clear()
	_drum_lights.clear()
	_wall_rim = StandardMaterial3D.new()
	_wall_rim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wall_rim.albedo_color = Color("6c6c70")
	_wall_top = StandardMaterial3D.new()
	_wall_top.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wall_top.albedo_color = Color("070708")
	if _day:
		_wall_rim.albedo_color = MapLook.color("rim")
		_wall_top.albedo_color = MapLook.color("wall")
		_apply_light()
	if RuinMap.active():
		for i in FloorMap.ROOMS.size():
			_rooms.append({"mats": [], "lit": 0.2, "level": 0.0})
		RuinView.new(self).build()
		_build_hazards()
		return
	var textures := {}
	for i in FloorMap.ROOMS.size():
		var kind: String = FloorMap.FLOORS[i]
		if not textures.has(kind):
			textures[kind] = _floor_texture(kind)
		var m := _room_mat(textures[kind], MapLook.floor_color(kind) if _day else Color.WHITE)
		_floor_quad(FloorMap.ROOMS[i].grow(4.0), m, 0.9 if kind == "check" else 1.6, _floor_root).layers = room_layer(i)
		_rooms.append({"mats": [m], "lit": 0.2 if i == FloorMap.START else 0.26, "level": 0.0})
	_build_site()
	if FloorMap.YARD.has_area():
		# The start yard: the ground of whatever lies in front of this
		# building (street, plaza, car park, alley, underground hall...).
		var yard_look := MapLook.yard()
		var street := _room_mat(_floor_texture(yard_look[0]), yard_look[1] if _day else Color("6a6a70"))
		street.emission_energy_multiplier = 0.12
		_floor_quad(FloorMap.YARD, street, 1.6, _floor_root).layers = room_layer(FloorMap.START)
	var wall_boxes := {"rim": [], "top": [], "shadow": []}
	for seg in FloorMap.walls():
		# A complex's yard walls are fences (SiteBuilder draws them).
		if SiteBuilder.wall_kind(seg) == 2:
			continue
		_wall(seg[0], seg[1], wall_boxes)
	_merged(wall_boxes["rim"], _wall_rim, _floor_root)
	_merged(wall_boxes["top"], _wall_top, _floor_root)
	var sc := _merged(wall_boxes["shadow"], _wall_top, _floor_root)
	if sc:
		sc.set_meta("shadow_only", true)
	# Door frames: a light post across the wall at each side of every
	# doorway, so an open door reads as a gap (light through it is real).
	var jambs := {"rim": [], "top": [], "shadow": []}
	for g in FloorMap.doorways():
		var along := Vector2(0, 1) if g[1] else Vector2(1, 0)
		var across := Vector2(along.y, along.x)
		for sgn in [-1.0, 1.0]:
			var e: Vector2 = g[0] + along * sgn * (float(g[2]) / 2.0 - 3.0)
			_wall(e - across * 16.0, e + across * 16.0, jambs)
	var jamb_mat := StandardMaterial3D.new()
	jamb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	jamb_mat.albedo_color = MapLook.color("jamb") if _day else Color("b4b4ba")
	_merged(jambs["rim"], jamb_mat, _floor_root)
	# Solid wall blocks inside rooms (L-shapes, pillars, half walls).
	var solid := {"rim": [], "top": [], "shadow": []}
	for r in FloorMap.SOLIDS:
		var p := ground(r.position)
		var q := ground(r.end)
		var c := Vector3((p.x + q.x) / 2.0, 0.0, (p.z + q.z) / 2.0)
		var sz := Vector3(absf(q.x - p.x), 0.0, absf(q.z - p.z))
		solid["rim"].append([sz + Vector3(0.08, 0.5, 0.08), Transform3D(Basis(), c + Vector3(0, 0.25, 0))])
		solid["top"].append([sz - Vector3(0.0, -0.5, 0.0), Transform3D(Basis(), c + Vector3(0, 0.255, 0))])
		solid["shadow"].append([sz - Vector3(0.04, -3.0, 0.04), Transform3D(Basis(), c + Vector3(0, 1.5, 0))])
	_merged(solid["rim"], _wall_rim, _floor_root)
	_merged(solid["top"], _wall_top, _floor_root)
	var ssc := _merged(solid["shadow"], _wall_top, _floor_root)
	if ssc:
		ssc.set_meta("shadow_only", true)
	_build_polys()
	_build_decals()
	# Make the effect textures now, not on the first kill (a hitch in the web build).
	for i in FxKit.SPLATS:
		FxKit.splat(i)
	FxKit.star()
	FxKit.puff()
	FxKit.drop()
	# Furniture, grey, part of its room's light: one mesh per room and look.
	var grey := _floor_texture("concrete")
	var rug := _floor_texture("check")
	var per_room := {}
	var outline: Array = []
	var ruin := "B" in MapDecor.style
	for f in FloorMap.FURNITURE:
		var rr: Rect2 = f[1]
		var h: float = f[2]
		var look: String = f[3] if f.size() > 3 else ""
		if h < 0.05 and look == "":
			look = "rug"
		var p := ground(rr.position)
		var q := ground(rr.end)
		var k := [int(f[0]), "" if look == "tilt" else look]
		if not per_room.has(k):
			per_room[k] = []
		var w := absf(q.x - p.x)
		var d := absf(q.z - p.z)
		var c := Vector3((p.x + q.x) / 2.0, h / 2.0, (p.z + q.z) / 2.0)
		if look == "rubble":
			_heap(per_room[k], rr, h)
			continue
		if look.begins_with("stairs"):
			# Steps rising along the flight's long side.
			var along_x := w >= d
			var n := maxi(3, int((w if along_x else d) / 0.28))
			var up := look.ends_with("+")
			for j in n:
				var o := (float(j) + 0.5) / float(n) - 0.5
				var sh := h * (float(j + 1) if up else float(n - j)) / float(n)
				var sz := Vector3(w / n * 0.96, sh, d) if along_x else Vector3(w, sh, d / n * 0.96)
				var off := Vector3(o * w, sh / 2.0 - h / 2.0, 0) if along_x else Vector3(0, sh / 2.0 - h / 2.0, o * d)
				per_room[k].append([sz, Transform3D(Basis(), c + off)])
			outline.append([Vector3(w + 0.16, 0.012, d + 0.16), Transform3D(Basis(), Vector3(c.x, 0.006, c.z))])
			continue
		if look == "steps":
			# Three treads, the highest by the door (the rect's top edge).
			for j in 3:
				var o := (float(j) + 0.5) / 3.0 - 0.5
				var sh := 0.016 * float(3 - j)
				var sz := Vector3(w / 3.0 * 0.96, sh, d) if w < d else Vector3(w, sh, d / 3.0 * 0.96)
				var off := Vector3(o * w, sh / 2.0 - h / 2.0, 0) if w < d else Vector3(0, sh / 2.0 - h / 2.0, o * d)
				per_room[k].append([sz, Transform3D(Basis(), c + off)])
			continue
		if look == "goal":
			# Two posts and the crossbar, a low net frame behind.
			var long_x := w > d
			var ln := w if long_x else d
			for sgn in [-0.5, 0.5]:
				var off := Vector3(ln * sgn, 0, 0) if long_x else Vector3(0, 0, ln * sgn)
				per_room[k].append([Vector3(0.06, h, 0.06), Transform3D(Basis(), c + off)])
			per_room[k].append([Vector3(ln, 0.06, 0.06) if long_x else Vector3(0.06, 0.06, ln), Transform3D(Basis(), c + Vector3(0, h / 2.0, 0))])
			per_room[k].append([Vector3(ln, 0.03, d * 0.9) if long_x else Vector3(w * 0.9, 0.03, ln), Transform3D(Basis(), Vector3(c.x, 0.02, c.z))])
			continue
		if look == "fountain":
			per_room[k].append([Vector3(w, h, d), Transform3D(Basis(), c), true])
			var kw := [int(f[0]), "water_f"]
			if not per_room.has(kw):
				per_room[kw] = []
			per_room[kw].append([Vector3(w * 0.86, 0.04, d * 0.86), Transform3D(Basis(), Vector3(c.x, h + 0.01, c.z)), true])
			per_room[k].append([Vector3(w * 0.16, h * 2.2, d * 0.16), Transform3D(Basis(), Vector3(c.x, h * 1.1, c.z)), true])
			outline.append([Vector3(w + 0.16, 0.012, d + 0.16), Transform3D(Basis(), Vector3(c.x, 0.006, c.z)), true])
			continue
		if look == "car" or look == "ambulance":
			# Body with a cabin on top, the long side along the bay; cars
			# in a few paint colours.
			if look == "car":
				k = [int(f[0]), "car%d" % (absi(hash(rr.position)) % 4)]
				if not per_room.has(k):
					per_room[k] = []
			var long_x := w > d
			per_room[k].append([Vector3(w, h * 0.55, d), Transform3D(Basis(), Vector3(c.x, h * 0.275, c.z))])
			var cab := Vector3(w * 0.5, h * 0.45, d * 0.84) if long_x else Vector3(w * 0.84, h * 0.45, d * 0.5)
			var shift := Vector3(-w * 0.06, 0, 0) if long_x else Vector3(0, 0, -d * 0.06)
			if absi(hash(rr.position)) % 2 == 0:
				shift = -shift
			var kt := [int(f[0]), "car_top"]
			if not per_room.has(kt):
				per_room[kt] = []
			per_room[kt].append([cab, Transform3D(Basis(), Vector3(c.x, h * 0.55 + cab.y / 2.0, c.z) + shift)])
			if look == "ambulance":
				# Box body behind a short cab, a light bar on the cab.
				var kb := [int(f[0]), "amb_bar"]
				if not per_room.has(kb):
					per_room[kb] = []
				var bar := Vector3(w * 0.14, 0.05, d * 0.7) if long_x else Vector3(w * 0.7, 0.05, d * 0.14)
				per_room[kb].append([bar, Transform3D(Basis(), Vector3(c.x, h * 0.55 + cab.y + 0.03, c.z) + shift * 2.0)])
			outline.append([Vector3(w + 0.16, 0.012, d + 0.16), Transform3D(Basis(), Vector3(c.x, 0.006, c.z))])
			continue
		# Turned a little (or knocked askew), shrunk to stay in its box.
		var seed_f := absi(hash(rr.position)) % 1000 / 1000.0
		var ang := 0.0
		if look == "tilt":
			ang = (0.2 + 0.25 * seed_f) * (1.0 if seed_f > 0.5 else -1.0)
		elif ruin and h >= 0.05 and look == "":
			ang = (seed_f - 0.5) * 0.12
		var fit := 1.0
		if ang != 0.0:
			var cs := absf(cos(ang))
			var sn := absf(sin(ang))
			fit = minf(1.0, minf(w / (w * cs + d * sn), d / (w * sn + d * cs)))
		var b := Basis(Vector3.UP, ang) * Basis.from_scale(Vector3(fit, 1.0, fit))
		if look == "pool":
			# A tiled rim, the water just below its top.
			per_room[k].append([Vector3(w, h, d), Transform3D(Basis(), c)])
			var kw := [int(f[0]), "pool_w"]
			if not per_room.has(kw):
				per_room[kw] = []
			per_room[kw].append([Vector3(w - 0.24, 0.02, d - 0.24), Transform3D(Basis(), Vector3(c.x, h + 0.005, c.z))])
			outline.append([Vector3(w + 0.16, 0.012, d + 0.16), Transform3D(Basis(), Vector3(c.x, 0.006, c.z))])
			continue
		if look == "cineseat" or look == "seat":
			# A row of separate seats with backs.
			var long_x := w > d
			var ln := w if long_x else d
			var n := maxi(1, int(ln / 0.42))
			for j in n:
				var o := ((float(j) + 0.5) / float(n) - 0.5) * ln
				var off := Vector3(o, 0, 0) if long_x else Vector3(0, 0, o)
				var one := ln / n * 0.86
				per_room[k].append([Vector3(one, h, d) if long_x else Vector3(w, h, one), Transform3D(Basis(), c + off)])
				var back := Vector3(0, h * 0.35, d * 0.36) if long_x else Vector3(w * 0.36, h * 0.35, 0)
				per_room[k].append([Vector3(one, h * 1.4, d * 0.26) if long_x else Vector3(w * 0.26, h * 1.4, one), Transform3D(Basis(), c + off + back)])
			outline.append([Vector3(w + 0.16, 0.012, d + 0.16), Transform3D(Basis(), Vector3(c.x, 0.006, c.z))])
			continue
		if look == "rack" or look == "goods":
			# Uprights and a shelf with boxes of different heights on it.
			var long_x := w > d
			var ln := w if long_x else d
			per_room[k].append([Vector3(w, h * 0.55, d), Transform3D(Basis(), Vector3(c.x, h * 0.275, c.z))])
			var kb := [int(f[0]), "box"]
			if not per_room.has(kb):
				per_room[kb] = []
			var n := maxi(1, int(ln / 0.55))
			for j in n:
				var hh := h * (0.16 + 0.1 * float(absi(hash(rr.position) + j * 7) % 4))
				var o := ((float(j) + 0.5) / float(n) - 0.5) * ln
				var off := Vector3(o, 0, 0) if long_x else Vector3(0, 0, o)
				var one := ln / n * 0.78
				per_room[kb].append([Vector3(one, hh, d * 0.8) if long_x else Vector3(w * 0.8, hh, one), Transform3D(Basis(), Vector3(c.x, h * 0.55 + hh / 2.0, c.z) + off)])
			outline.append([Vector3(w + 0.16, 0.012, d + 0.16), Transform3D(Basis(), Vector3(c.x, 0.006, c.z))])
			continue
		if look in ["round", "tank", "plant"]:
			per_room[k].append([Vector3(w, h, d), Transform3D(Basis(), c), true])
			outline.append([Vector3(w + 0.16, 0.012, d + 0.16), Transform3D(Basis(), Vector3(c.x, 0.006, c.z)), true])
			continue
		per_room[k].append([Vector3(w, h, d), Transform3D(b, c)])
		# Dark contact edge under the piece: outlines it on a light floor.
		outline.append([Vector3(w + 0.16, 0.012, d + 0.16), Transform3D(b, Vector3(c.x, 0.006, c.z))])
		if look == "bed" or look == "bunk":
			# Pillow and blanket fold, so a bed reads as a bed.
			var long_x := w > d
			var pil := Vector3(w * 0.22, 0.06, d * 0.8) if long_x else Vector3(w * 0.8, 0.06, d * 0.22)
			var head := Vector3(-w * 0.36, 0, 0) if long_x else Vector3(0, 0, -d * 0.36)
			if absi(hash(rr.position)) % 2 == 0:
				head = -head
			per_room[k].append([pil, Transform3D(Basis(), c + head + Vector3(0, h / 2.0 + 0.03, 0))])
		elif look == "chair":
			per_room[k].append([Vector3(w, h * 1.6, d * 0.25), Transform3D(Basis(), c + Vector3(0, h * 0.3, d * 0.38))])
		if look == "container":
			# Ribbed sides: thin slats across the long side.
			var along_x := w >= d
			var n := int((w if along_x else d) / 0.22)
			for j in n:
				var o := (float(j) + 0.5) / float(n) - 0.5
				var off := Vector3(o * w, 0.02, 0) if along_x else Vector3(0, 0.02, o * d)
				per_room[k].append([Vector3(0.05, h + 0.02, d + 0.04) if along_x else Vector3(w + 0.04, h + 0.02, 0.05), Transform3D(Basis(), c + off)])
	# Furniture reads darker than the floor (beds, fixtures and fridges
	# lighter), so pieces stand out once a room is lit.
	var looks := {
		"": Color(0.5, 0.5, 0.53), "tilt": Color(0.5, 0.5, 0.53), "rug": Color(0.5, 0.5, 0.54),
		"rubble": Color(0.5, 0.49, 0.47), "container": Color(0.36, 0.38, 0.42), "pallet": Color(0.55, 0.5, 0.42),
		"sofa": Color(0.3, 0.3, 0.34), "counter": Color(0.42, 0.43, 0.46), "gurney": Color(0.92, 0.92, 0.95),
		"curtain": Color(0.72, 0.8, 0.84), "locker": Color(0.4, 0.42, 0.46), "desk": Color(0.5, 0.46, 0.4),
		"chair": Color(0.24, 0.24, 0.27), "table": Color(0.52, 0.47, 0.4), "partition": Color(0.3, 0.31, 0.35),
		"fixture": Color(0.95, 0.95, 0.97), "screen": Color(0.14, 0.14, 0.16), "plant": Color(0.36, 0.44, 0.36),
		"fridge": Color(0.86, 0.86, 0.88), "round": Color(0.5, 0.46, 0.4), "machine": Color(0.32, 0.34, 0.37),
		"bed": Color(0.95, 0.95, 0.97), "shelf": Color(0.36, 0.35, 0.33), "tank": Color(0.4, 0.42, 0.44),
		"box": Color(0.56, 0.5, 0.4), "bench": Color(0.44, 0.4, 0.36),
		"stairs+": Color(0.46, 0.46, 0.48), "stairs-": Color(0.46, 0.46, 0.48), "lift": Color(0.62, 0.64, 0.68),
		"car": Color(0.56, 0.58, 0.62), "car_top": Color(0.16, 0.17, 0.2),
		"car0": Color(0.7, 0.7, 0.72), "car1": Color(0.5, 0.52, 0.55), "car2": Color(0.32, 0.34, 0.38), "car3": Color(0.4, 0.4, 0.42),
		"steps": Color(0.62, 0.62, 0.64), "cheek": Color(0.5, 0.5, 0.52), "tree": Color(0.46, 0.46, 0.48),
		"fountain": Color(0.6, 0.6, 0.62), "water_f": Color(0.3, 0.34, 0.38), "goal": Color(0.92, 0.92, 0.94),
		"hoop": Color(0.4, 0.42, 0.45), "ambulance": Color(0.9, 0.9, 0.92), "amb_bar": Color(0.7, 0.7, 0.74),
	}
	for k in per_room:
		if (per_room[k] as Array).is_empty():
			continue
		var look: String = k[1]
		var col: Color = looks.get(look, looks[""])
		if _day:
			col = MapLook.furniture(look, DAY_LOOKS.get(look, _warm(col)))
		var m := _room_mat(rug if look == "rug" else grey, col)
		_rooms[k[0]]["mats"].append(m)
		_merged(per_room[k], m, _floor_root).layers = room_layer(k[0])
	var om := StandardMaterial3D.new()
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.albedo_color = Color(0.1, 0.08, 0.06, 0.55) if _day else Color("141416")
	if _day:
		om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var omi := _merged(outline, om, _floor_root)
	if omi:
		omi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_rubble()
	SiteBuilder.new(self).build()
	for n in _floor_root.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
				if n.has_meta("shadow_only") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if n.has_meta("flat"):
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _day and n.has_meta("shadow_only"):
			# Sun shadows of walls about a storey's height, not 3 m.
			(n as MeshInstance3D).scale.y = 0.5
	_build_hazards()
	if _day:
		_build_day_extras()


# --- Map look (MapDecor): floor marks, rubble ----------------------------------

## Extruded field polygon from y0 to y1 (sides and top) into st.
func _extrude(st: SurfaceTool, pts: PackedVector2Array, y0: float, y1: float) -> void:
	var g: Array[Vector3] = []
	for q in pts:
		g.append(ground(q))
	var n := g.size()
	var cx := Vector3.ZERO
	for v in g:
		cx += v
	cx /= float(n)
	for k in n:
		var a := g[k]
		var b := g[(k + 1) % n]
		var nrm := Vector3(b.z - a.z, 0, a.x - b.x).normalized()
		if nrm.dot((a + b) / 2.0 - cx) < 0.0:
			nrm = -nrm
		for v in [Vector3(a.x, y0, a.z), Vector3(b.x, y0, b.z), Vector3(b.x, y1, b.z), Vector3(a.x, y0, a.z), Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z)]:
			st.set_normal(nrm)
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	var tri := Geometry2D.triangulate_polygon(pts)
	for idx in tri:
		var v := g[idx]
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(v.x, v.z) / 1.6)
		st.add_vertex(Vector3(v.x, y1, v.z))


## Shaped blocks: rounded and cut corners, round pillars (wall look), and
## curved counters (furniture look, lit with their room).
func _build_polys() -> void:
	if FloorMap.POLYS.is_empty():
		return
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sh := SurfaceTool.new()
	sh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := {}
	var any_wall := false
	for pl in FloorMap.POLYS:
		var pts: PackedVector2Array = pl[0]
		var h: float = pl[1]
		if is_equal_approx(h, FloorMap.CUT_H):
			continue  # drawn as outside ground (_build_site); its wall comes from FloorMap.walls()
		if h >= 2.0:
			any_wall = true
			var grown := Geometry2D.offset_polygon(pts, 5.0, Geometry2D.JOIN_MITER)
			_extrude(rim, grown[0] if not grown.is_empty() else pts, 0.0, 0.5)
			_extrude(top, pts, 0.0, 0.505)
			_extrude(sh, pts, 0.0, 3.0)
		else:
			var room: int = pl[2]
			if not low.has(room):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				low[room] = st
			_extrude(low[room], pts, 0.0, h)
	if any_wall:
		for pair in [[rim, _wall_rim], [top, _wall_top], [sh, _wall_top]]:
			var mi := MeshInstance3D.new()
			mi.mesh = (pair[0] as SurfaceTool).commit()
			mi.material_override = pair[1]
			if pair[0] == sh:
				mi.set_meta("shadow_only", true)
			_floor_root.add_child(mi)
	var grey := _floor_texture("concrete")
	for room in low:
		var m := _room_mat(grey, Color(0.84, 0.8, 0.72) if _day else Color(0.92, 0.92, 0.94))
		_rooms[room]["mats"].append(m)
		var mi := MeshInstance3D.new()
		mi.mesh = (low[room] as SurfaceTool).commit()
		mi.material_override = m
		mi.layers = room_layer(room)
		_floor_root.add_child(mi)

## A heap of fallen ceiling: chunks piled inside the rect.
func _heap(out: Array, r: Rect2, h: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(r.position)
	for j in 9:
		var at := Vector2(rng.randf_range(r.position.x + 10, r.end.x - 10), rng.randf_range(r.position.y + 10, r.end.y - 10))
		var g := ground(at)
		var size_px := rng.randf_range(18.0, 40.0) * (1.3 if j < 3 else 1.0)
		var sz := Vector3(size_px, 0.0, size_px * rng.randf_range(0.5, 1.0)) * _px_m()
		var hh := h * rng.randf_range(0.5, 1.4) if j < 4 else h * rng.randf_range(0.25, 0.6)
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25))
		out.append([Vector3(sz.x, hh, sz.z), Transform3D(b, Vector3(g.x, hh * 0.4, g.z))])


## Loose debris and broken wall stubs (no collision), per room.
func _build_rubble() -> void:
	var per := {}
	var pm := _px_m()
	for d in FloorMap.RUBBLE:
		var room: int = d[0]
		if not per.has(room):
			per[room] = []
		var g := ground(d[1])
		var sz: Vector2 = d[2]
		var hh: float = d[3]
		per[room].append([Vector3(sz.x * pm, hh, sz.y * pm), Transform3D(Basis(Vector3.UP, d[4]), Vector3(g.x, hh / 2.0, g.z))])
	var grey := _floor_texture("concrete")
	for room in per:
		var m := _room_mat(grey, Color(0.68, 0.63, 0.56) if _day else Color(0.5, 0.5, 0.52))
		_rooms[room]["mats"].append(m)
		_merged(per[room], m, _floor_root).layers = room_layer(room)


## Soft irregular blot (stains, blood, dust).
func _blot_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.09
	for y in n:
		for x in n:
			var v := Vector2(x - n / 2.0, y - n / 2.0).length() / (n / 2.0)
			var a := clampf((1.0 - v) * 1.6 + noise.get_noise_2d(x, y) * 1.1 - 0.25, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _hatch_texture() -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			img.set_pixel(x, y, Color(1, 1, 1, 0.85 if (x + y) % 16 < 6 else 0.0))
	return ImageTexture.create_from_image(img)


## Flat marks on the floor, lit with their room.
func _build_decals() -> void:
	var blot := _blot_texture()
	var hatch := _hatch_texture()
	var carpet := _floor_texture("tile")
	var groups := {}
	for d in FloorMap.DECALS:
		var k := [int(d[0]), str(d[2])]
		if not groups.has(k):
			groups[k] = []
		groups[k].append(d)
	for k in groups:
		var kind: String = k[1]
		var m: StandardMaterial3D
		var y := 0.006
		var uv_tile := 0.0
		match kind:
			"paint", "ring":
				m = _room_mat(null, Color(0.86, 0.86, 0.8))
			"tactile":
				m = _room_mat(null, Color(0.86, 0.68, 0.16))
			"redline":
				# Second guide line, a cooler grey (no red marks on the floor).
				m = _room_mat(null, Color(0.55, 0.62, 0.68))
			"cross":
				m = _room_mat(null, Color(0.75, 0.1, 0.13))
			"hatch":
				m = _room_mat(hatch, Color(0.85, 0.82, 0.7))
				uv_tile = 0.6
			"rug":
				m = _room_mat(_floor_texture("check"), Color(0.42, 0.4, 0.44))
				uv_tile = 0.5
				y = 0.004
			"carpet":
				m = _room_mat(carpet, Color(0.62, 0.64, 0.7))
				uv_tile = 0.7
				y = 0.003
			"stain":
				m = _room_mat(blot, Color(0.08, 0.08, 0.08))
				y = 0.008
			"blood":
				m = _room_mat(blot, Color(0.42, 0.03, 0.05))
				y = 0.009
			_:
				m = _room_mat(blot, Color(0.6, 0.6, 0.6))
				y = 0.007
		if kind in ["hatch", "stain", "blood", "dust"]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_rooms[k[0]]["mats"].append(m)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for d in groups[k]:
			var r: Rect2 = d[1]
			if kind == "ring":
				_ring_strip(st, r, y)
				continue
			if kind == "cross":
				var c := r.get_center()
				_quad(st, Rect2(c - Vector2(r.size.x / 2.0, r.size.y / 6.0), Vector2(r.size.x, r.size.y / 3.0)), 0.0, y, 0.0)
				_quad(st, Rect2(c - Vector2(r.size.x / 6.0, r.size.y / 2.0), Vector2(r.size.x / 3.0, r.size.y)), 0.0, y, 0.0)
				continue
			_quad(st, r, float(d[3]), y, uv_tile)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = room_layer(k[0])
		_floor_root.add_child(mi)


## One floor quad of a field rect turned by ang around its centre.
## uv_tile 0 = texture stretched once over the quad.
func _quad(st: SurfaceTool, r: Rect2, ang: float, y: float, uv_tile: float) -> void:
	var c := r.get_center()
	var hx := r.size.x / 2.0
	var hy := r.size.y / 2.0
	var corners := [Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var pts: Array[Vector3] = []
	for v in corners:
		var g := ground(c + (v as Vector2).rotated(ang))
		pts.append(Vector3(g.x, y, g.z))
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(pts[i].x, pts[i].z) / uv_tile if uv_tile > 0.0 else uvs[i])
		st.add_vertex(pts[i])


func _ring_strip(st: SurfaceTool, r: Rect2, y: float) -> void:
	var c := r.get_center()
	var ro := r.size.x / 2.0
	var ri := ro - 6.0
	for j in 32:
		var a0 := TAU * j / 32.0
		var a1 := TAU * (j + 1) / 32.0
		var q: Array[Vector3] = []
		for pr in [[ro, a0], [ro, a1], [ri, a1], [ri, a0]]:
			var g := ground(c + Vector2(cos(pr[1]), sin(pr[1])) * float(pr[0]))
			q.append(Vector3(g.x, y, g.z))
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(q[i])


# --- Zone themes ----------------------------------------------------------------

var _water_mat: StandardMaterial3D
var _fire_mats: Array[StandardMaterial3D] = []
var _lamp_mat: StandardMaterial3D


## Flat quads over the floor at height y (field rects), merged in one mesh.
## The ground around the building, so its outline reads: bare earth,
## a paved strip hugging the walls (it follows every wing, notch and cut
## corner), patches of grass and tree tops in the open. All flat quads
## in three meshes, no lights.
func _build_site() -> void:
	var site := _room_mat(_floor_texture("concrete"), MapLook.site_color() if _day else Color("1e1e22"))
	site.emission_energy_multiplier = 0.1
	var out := Rect2(Vector2.ZERO, FloorMap.SIZE).grow(900.0)
	_flat([out], -0.03, site, 2.4).layers = room_layer(FloorMap.START)
	var pave := _room_mat(_floor_texture("tile"), Color("a59d8c") if _day else Color("2c2c31"))
	pave.emission_energy_multiplier = 0.1
	var strips: Array = []
	if FloorMap.FRONT != "under":
		for r in FloorMap.ROOMS:
			strips.append(r.grow(44.0))
		_flat(strips, -0.02, pave, 1.2).layers = room_layer(FloorMap.START)
	# Cut corners show the paving.
	var cut_st := SurfaceTool.new()
	cut_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any_cut := false
	for pl in FloorMap.POLYS:
		if is_equal_approx(float(pl[1]), FloorMap.CUT_H):
			any_cut = true
			var pts: PackedVector2Array = pl[0]
			var tri := Geometry2D.triangulate_polygon(pts)
			for k in tri:
				var g := ground(pts[k])
				cut_st.set_normal(Vector3.UP)
				cut_st.set_uv(Vector2(g.x, g.z) / 1.2)
				cut_st.add_vertex(Vector3(g.x, 0.012, g.z))
	if any_cut:
		var mi := MeshInstance3D.new()
		mi.mesh = cut_st.commit()
		mi.material_override = pave if FloorMap.FRONT != "under" else site
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = room_layer(FloorMap.START)
		_floor_root.add_child(mi)
	# Grass and tree tops in the open, away from the walls and the street.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([FloorMap.NAME, FloorMap.SIZE])
	var blot := _blot_texture()
	var grass := _room_mat(blot, Color("626a48") if _day else Color("1c2119"))
	grass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var crown := _room_mat(blot, Color("3c4a2c") if _day else Color("141912"))
	crown.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var g_st := SurfaceTool.new()
	g_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t_st := SurfaceTool.new()
	t_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trees := 0 if MapLook.green() else 99
	var area := out.grow(-500.0)
	var street := SiteBuilder.street_band()
	for k in 110 if MapLook.green() else 0:
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		var clear := true
		for r in FloorMap.ROOMS:
			if r.grow(80.0).has_point(p):
				clear = false
				break
		if not clear or (FloorMap.YARD.has_area() and FloorMap.YARD.grow(120.0).has_point(p)) or street.grow(90.0).has_point(p):
			continue
		var sz := rng.randf_range(90.0, 200.0)
		_quad(g_st, Rect2(p - Vector2(sz, sz) / 2.0, Vector2(sz, sz * rng.randf_range(0.6, 1.0))), rng.randf() * TAU, -0.01, 0.0)
		if trees < 24 and rng.randf() < 0.45:
			var far := true
			for r in FloorMap.ROOMS:
				if r.grow(170.0).has_point(p):
					far = false
					break
			if far:
				var cs := rng.randf_range(130.0, 190.0)
				_quad(t_st, Rect2(p - Vector2(cs, cs) / 2.0, Vector2(cs, cs)), rng.randf() * TAU, 2.2, 0.0)
				_quad(t_st, Rect2(p - Vector2(cs, cs) * 0.3 + Vector2(20, -15), Vector2(cs, cs) * 0.6), rng.randf() * TAU, 2.3, 0.0)
				trees += 1
	for pair in [[g_st, grass], [t_st, crown]] if MapLook.green() else []:
		var mi := MeshInstance3D.new()
		mi.mesh = (pair[0] as SurfaceTool).commit()
		mi.material_override = pair[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = room_layer(FloorMap.START)
		_floor_root.add_child(mi)


func _flat(rects: Array, y: float, mat: Material, tile := 1.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rects:
		var rr: Rect2 = r
		var pts: Array[Vector3] = [ground(rr.position), ground(Vector2(rr.end.x, rr.position.y)), ground(rr.end), ground(Vector2(rr.position.x, rr.end.y))]
		var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = pts[i]
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x, p.z) / tile if tile > 0.0 else uvs[i])
			st.add_vertex(Vector3(p.x, y, p.z))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_floor_root.add_child(mi)
	return mi


## Flames: small additive flakes rising and fading.
func _flames(at: Vector3, box: Vector3, amount: int, k: float) -> void:
	var fl := CPUParticles3D.new()
	fl.amount = amount
	fl.lifetime = 1.0
	fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fl.emission_box_extents = box
	fl.direction = Vector3.UP
	fl.spread = 12.0
	fl.gravity = Vector3(0, 0.6, 0)
	fl.initial_velocity_min = 0.4
	fl.initial_velocity_max = 0.9
	fl.scale_amount_min = 0.6
	fl.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	fl.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	grad.set_color(1, Color(0.9, 0.08, 0.05, 0.0))
	fl.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.6) * k
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.vertex_color_use_as_albedo = true
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.albedo_texture = _radial_texture()
	q.material = fm
	fl.mesh = q
	fl.position = at
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_floor_root.add_child(fl)


## Lights of the drums burning on a night floor.
var _drum_lights: Array[OmniLight3D] = []


func add_drum_fire(at: Vector3) -> void:
	_flames(at, Vector3(0.12, 0.05, 0.12), 14, 0.9)
	# A few lights without shadows, small enough not to overlap much.
	var l := OmniLight3D.new()
	l.light_color = Color("ffa850")
	l.light_energy = 1.7
	l.omni_range = 4.4
	l.omni_attenuation = 1.3
	l.position = at + Vector3(0, 1.5, 0)
	_floor_root.add_child(l)
	_drum_lights.append(l)


func _sync_drums() -> void:
	for i in _drum_lights.size():
		_drum_lights[i].light_energy = 1.7 + 0.22 * sin(_time * 9.0 + i * 2.1) + 0.16 * sin(_time * 23.0 + i)


func night() -> bool:
	return FloorMap.LIGHT == "moon"


func _build_hazards() -> void:
	_fire_mats.clear()
	_lamp_mat = null
	if not FloorMap.WATER.is_empty():
		# Dark standing water: glossy, so the flashlight glints on it.
		_water_mat = StandardMaterial3D.new()
		_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_water_mat.albedo_color = Color(0.16, 0.19, 0.23, 0.7)
		_water_mat.metallic = 0.4
		_water_mat.roughness = 0.05
		_water_mat.emission_enabled = true
		_water_mat.emission = Color(0.2, 0.26, 0.32)
		_water_mat.emission_energy_multiplier = 0.35
		var noise := FastNoiseLite.new()
		noise.frequency = 0.04
		var nt := NoiseTexture2D.new()
		nt.width = 128
		nt.height = 128
		nt.seamless = true
		nt.as_normal_map = true
		nt.bump_strength = 6.0
		nt.noise = noise
		_water_mat.normal_enabled = true
		_water_mat.normal_texture = nt
		_water_mat.normal_scale = 0.6
		if RuinMap.active():
			RuinView.puddles(self, _water_mat)
		else:
			_flat(FloorMap.WATER, 0.03, _water_mat, 2.5)
	if not FloorMap.FIRES.is_empty():
		var glow := _radial_texture()
		for r in FloorMap.FIRES:
			# Wide red glow on the floor, then a hot core.
			for layer in 2:
				var m := StandardMaterial3D.new()
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_texture = glow
				m.albedo_color = Color(1.0, 0.22, 0.06, 0.9) if layer == 0 else Color(1.0, 0.65, 0.3, 1.0)
				m.set_meta("base", m.albedo_color)
				m.set_meta("phase", randf() * TAU)
				var rr: Rect2 = r.grow(40.0) if layer == 0 else r.grow(-r.size.x * 0.15)
				_flat([rr], 0.04 + 0.01 * layer, m, 0.0)
				_fire_mats.append(m)
			var half := (ground(r.end) - ground(r.position)).abs() / 2.0
			_flames(ground(r.get_center()) + Vector3(0, 0.05, 0), Vector3(half.x * 0.8, 0.02, half.z * 0.8), 26, 1.0)
		# Charred floor under each fire.
		var soot := StandardMaterial3D.new()
		soot.albedo_color = Color(0.03, 0.03, 0.03, 0.55)
		soot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		soot.albedo_texture = glow
		_flat(FloorMap.FIRES.map(func(r: Rect2) -> Rect2: return r.grow(25.0)), 0.025, soot, 0.0)


var _radial: ImageTexture


## Soft round spot, bright in the middle.
func _radial_texture() -> ImageTexture:
	if _radial:
		return _radial
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() / (n / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_radial = ImageTexture.create_from_image(img)
	return _radial


## Fires flicker, lamps pulse, water drifts; darker floors reach less.
func _sync_hazards() -> void:
	for m in _fire_mats:
		var base: Color = m.get_meta("base")
		var ph: float = m.get_meta("phase")
		var f := 0.75 + 0.25 * sin(_time * 2.2) if m.has_meta("slow") \
				else 0.7 + 0.18 * sin(_time * 13.0 + ph) + 0.12 * sin(_time * 29.0 + ph * 2.0)
		m.albedo_color = Color(base.r, base.g, base.b, base.a * f)
	if _water_mat and not FloorMap.WATER.is_empty():
		_water_mat.uv1_offset = Vector3(_time * 0.02, _time * 0.013, 0)
	var reach := FloorMap.reach_mult()
	_flash.spot_range = 16.0 * reach
	_beam_length = 7.0 * reach


var _beam_length := 7.0


## A new stage in another building: swap the floor, walls and furniture.
func rebuild_floor() -> void:
	if _floor_root:
		_floor_root.queue_free()
		_floor_root = null
	_build_floor()


## Rooms ahead light up as the stage's kills come in; a new stage is a
## new, dark floor (the survivor's own room keeps a dim light).
func _sync_rooms(delta: float) -> void:
	_sync_drums()
	if _day:
		_sync_rooms_day(delta)
		return
	for i in _rooms.size():
		var r := _rooms[i]
		var on: bool = not _dark or _all_lit or (battle.room_cleared(i) and (FloorMap.HAZARD != "blackout" or i == FloorMap.START))
		var want: float = r["lit"] if on else 0.0
		r["level"] = move_toward(r["level"], want, delta * (0.8 if on else 2.0))
		var flicker := 1.0
		if on and r["level"] < want:
			flicker = 0.4 + 0.6 * float(fmod(_time * 13.0, 1.0) > 0.35)
		for m in r["mats"]:
			(m as StandardMaterial3D).emission_energy_multiplier = r["level"] * flicker


## Defenses are drawn in greys so red stays the only colour on screen.
func _load_model(file: String) -> Node3D:
	var n := (load(DEF + file) as PackedScene).instantiate() as Node3D
	for node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null:
				continue
			if _day:
				continue
			var m := src.duplicate() as BaseMaterial3D
			var v := src.albedo_color.get_luminance()
			var is_led := src.emission_enabled
			m.albedo_color = RED if is_led else Color(v, v, v).lerp(Color(0.55, 0.55, 0.58), 0.3)
			if is_led:
				m.emission = RED
			mi.set_surface_override_material(i, m)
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
	pass


## 3D look of one 진지 piece (keyed by the 2D piece's instance id).
var _pieces := {}

## 진지 looks (C 성장형, 2026-12-21): 5 tiers per kind, military at first, SF from
## tier 4. Models are in meters, built so a 1.8 m piece fills one camp cell, enemy
## side toward -Z. Tier by the kind's level (same steps for walls, wire and turrets).
const TIER_STEPS := [5, 10, 20, 40]
## 전투 드론 (12-23, replaces the turret models): hover height and nose-barrel
## muzzle per tier, model metres (drone_t1..5.glb from tools/jinji_models/dr.js).
const DRONE_HOVER := 1.95
## Speed (px/s) at which a flying drone dips its nose the most.
const DRONE_FLY_TOP := 400.0
const DRONE_TIP := [Vector3(0, -0.06, -0.4), Vector3(0, -0.07, -0.56), Vector3(0, -0.08, -0.56), Vector3(0.12, -0.04, -0.45), Vector3(0, -0.04, -0.82)]
## 에너지 실드 panel height (model m), colours, and the level where the amber
## grid becomes cyan hex cells (shield and shock field alike).
const SHIELD_H := 1.4
const SHIELD_LEAN := 0.85
## 전기장 arcs hang this high (model m) between their two posts.
const FIELD_Y := 0.45
var _shield_test := "shieldtest" in OS.get_cmdline_user_args()
const SHIELD_HEX_LV := 20
const SHIELD_AMBER := Color(1.0, 0.62, 0.18)
const SHIELD_HEX := Color(0.3, 0.85, 1.0)
const SHIELD_SHADER := preload("res://assets/shaders/energy_shield.gdshader")
const FIELD_SHADER := preload("res://assets/shaders/shock_field.gdshader")


static func defense_tier(level: int) -> int:
	var t := 1
	for s in TIER_STEPS:
		if level >= s:
			t += 1
	return t


## The survivor is drawn about twice life size against a camp cell, so pieces are
## made taller and deeper than one cell's true scale (width still fills the cell).
const PIECE_BULK := 1.5
## World units per model meter: a 1.8 m piece spans one camp cell.
func _m2w() -> float:
	return Balance.CAMP_CELL * _px_m() / 1.8


func _rubble_for(root: Node3D, half_width: float) -> Node3D:
	var rubble := Node3D.new()
	root.add_child(rubble)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var hw := half_width * _px_m()
	var stone := _mat(Color("5f5a52"))
	for i in 6:
		var s := rng.randf_range(0.1, 0.2)
		var r := _box(Vector3(s, s * 0.6, s), Vector3(rng.randf_range(-hw, hw), s * 0.3, rng.randf_range(-0.3, 0.3)), stone, rubble)
		r.rotation = Vector3(rng.randf(), rng.randf() * 3.0, rng.randf())
	rubble.visible = false
	return rubble


func _sync_defenses(delta: float) -> void:
	var seen := {}
	var k := _m2w()
	# 에너지 실드 (was the wall): one see-through panel per piece, almost invisible
	# until a zombie strikes it. A faint emitter line on the floor shows where it stands.
	var wall_lv := int(GameState.defenses["wall"])
	var hexed := wall_lv >= SHIELD_HEX_LV
	for w in battle.walls:
		if not is_instance_valid(w) or w.is_queued_for_deletion():
			continue
		var id := w.get_instance_id()
		seen[id] = true
		var p: Dictionary = _pieces.get(id, {})
		if p.is_empty():
			var root := Node3D.new()
			root.scale = Vector3.ONE * 0.001
			world.add_child(root)
			p = {"root": root, "hex": null, "panel": null, "line": null, "hp": w.hp, "glow": 0.0}
			_pieces[id] = p
		if p["hex"] != hexed:
			p["hex"] = hexed
			for c in (p["root"] as Node3D).get_children():
				c.queue_free()
			var width := w.half_width * 2.0 * _px_m() * 1.08
			var hgt := SHIELD_H * k * PIECE_BULK
			var panel := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(width, hgt)
			panel.mesh = q
			# Leaned out toward the zombies so the top-down camera sees its face.
			panel.rotation.x = -SHIELD_LEAN
			panel.position = Vector3(0, hgt * 0.5 * cos(SHIELD_LEAN), -hgt * 0.5 * sin(SHIELD_LEAN))
			var sm := ShaderMaterial.new()
			sm.shader = SHIELD_SHADER
			sm.set_shader_parameter("tint", SHIELD_HEX if hexed else SHIELD_AMBER)
			sm.set_shader_parameter("style", 1.0 if hexed else 0.0)
			sm.set_shader_parameter("cells", 5.0)
			panel.material_override = sm
			panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(p["root"] as Node3D).add_child(panel)
			var line := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(width, 0.03 * k * PIECE_BULK, 0.06 * k * PIECE_BULK)
			line.mesh = lb
			line.position.y = lb.size.y * 0.5
			var lm := StandardMaterial3D.new()
			lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lm.albedo_color = (SHIELD_HEX if hexed else SHIELD_AMBER)
			line.material_override = lm
			line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(p["root"] as Node3D).add_child(line)
			p["panel"] = sm
			p["line"] = lm
		if w.hp < float(p["hp"]) - 0.001:
			p["glow"] = 1.0
		elif w.hp > float(p["hp"]) + 0.001 and float(p["hp"]) <= 0.0:
			p["glow"] = 0.8  # recharged
		p["hp"] = w.hp
		p["glow"] = move_toward(float(p["glow"]), 0.0, delta * 2.0)
		# Debug "-- shieldtest": hold every panel lit to check the hit look.
		if _shield_test:
			p["glow"] = 1.0
		_place(p["root"], w, w.deployed, delta)
		var sm2: ShaderMaterial = p["panel"]
		sm2.set_shader_parameter("glow", 0.0 if w.broken else float(p["glow"]))
		(p["root"] as Node3D).get_child(0).visible = not w.broken
		var base: Color = SHIELD_HEX if hexed else SHIELD_AMBER
		(p["line"] as StandardMaterial3D).albedo_color = Color(0.35, 0.12, 0.1) if w.broken else base * (0.75 + 0.25 * sin(_time * 3.0))

	# 전기장 (was the barbed wire): a strip of crackling arcs between two emitters.
	var wire_lv := int(GameState.defenses["wire"])
	var wt := 0 if wire_lv <= 0 else (2 if wire_lv >= SHIELD_HEX_LV else 1)
	for w in battle.wires:
		if not is_instance_valid(w) or w.is_queued_for_deletion():
			continue
		var id := w.get_instance_id()
		seen[id] = true
		var p: Dictionary = _pieces.get(id, {})
		if p.is_empty():
			var root := Node3D.new()
			root.scale = Vector3.ONE * 0.001
			world.add_child(root)
			p = {"root": root, "tier": -1}
			_pieces[id] = p
		var root: Node3D = p["root"]
		if int(p["tier"]) != wt:
			p["tier"] = wt
			for c in root.get_children():
				c.queue_free()
			if wt > 0:
				var width := w.half_width * 2.0 * _px_m() * 1.1
				var col: Color = SHIELD_HEX if wt == 2 else SHIELD_AMBER
				var strip := MeshInstance3D.new()
				var pm := PlaneMesh.new()
				pm.size = Vector2(width, 0.55 * k * PIECE_BULK)
				strip.mesh = pm
				# Arcs strung at knee height between the posts, so steps or rubble
				# under the belt never hide them.
				strip.position.y = FIELD_Y * k * PIECE_BULK
				var sm := ShaderMaterial.new()
				sm.shader = FIELD_SHADER
				sm.set_shader_parameter("tint", col)
				sm.set_shader_parameter("seed", float(id % 97))
				strip.material_override = sm
				strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(strip)
				var dark := _mat(Color("2a2d31"))
				var lit := StandardMaterial3D.new()
				lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				lit.albedo_color = col
				for sx in [-1.0, 1.0]:
					var pod := MeshInstance3D.new()
					var cm := CylinderMesh.new()
					cm.top_radius = 0.06 * k * PIECE_BULK
					cm.bottom_radius = 0.12 * k * PIECE_BULK
					cm.height = (FIELD_Y + 0.06) * k * PIECE_BULK
					cm.radial_segments = 8
					pod.mesh = cm
					pod.material_override = dark
					pod.position = Vector3(sx * width * 0.5, cm.height * 0.5, 0)
					root.add_child(pod)
					var cap := MeshInstance3D.new()
					var cc := CylinderMesh.new()
					cc.top_radius = 0.05 * k * PIECE_BULK
					cc.bottom_radius = cc.top_radius
					cc.height = 0.03 * k * PIECE_BULK
					cc.radial_segments = 8
					cap.mesh = cc
					cap.material_override = lit
					cap.position = Vector3(sx * width * 0.5, cm.height + cc.height * 0.5, 0)
					root.add_child(cap)
		_place(root, w, w.deployed and w.level > 0, delta)

	# 전투 드론 (was the auto turret): a 쐐기 drone hovering by the survivor; the
	# whole drone turns to its target and the shot leaves its nose barrel.
	var tl := int(GameState.defenses["turret"])
	var tt := 0 if tl <= 0 else defense_tier(tl)
	for tu in battle.turrets:
		if not is_instance_valid(tu) or tu.is_queued_for_deletion():
			continue
		var id := tu.get_instance_id()
		seen[id] = true
		var p: Dictionary = _pieces.get(id, {})
		if p.is_empty():
			var root := Node3D.new()
			root.scale = Vector3.ONE * 0.001
			world.add_child(root)
			var light := OmniLight3D.new()
			light.light_color = Color("ffc070")
			light.omni_range = 4.0
			light.light_energy = 0.0
			root.add_child(light)
			p = {"root": root, "tier": -1, "head": null, "gun": null, "tip": null, "light": light}
			_pieces[id] = p
		var root: Node3D = p["root"]
		var light: OmniLight3D = p["light"]
		if int(p["tier"]) != tt:
			p["tier"] = tt
			for c in root.get_children():
				if c != light:
					c.queue_free()
			p["head"] = null
			if tt > 0:
				var holder := Node3D.new()
				holder.scale = Vector3.ONE * k * PIECE_BULK
				root.add_child(holder)
				var head := Node3D.new()
				head.position = Vector3(0, DRONE_HOVER, 0)
				holder.add_child(head)
				var gun := _load_model("drone_t%d.glb" % tt)
				head.add_child(gun)
				var tip := Node3D.new()
				tip.position = DRONE_TIP[tt - 1]
				gun.add_child(tip)
				p["head"] = head
				p["gun"] = gun
				p["tip"] = tip
		_place(root, tu, tu.deployed and tu.level > 0, delta)
		root.rotation.y = 0.0
		var head_node: Node3D = p["head"]
		if head_node:
			head_node.position.y = DRONE_HOVER + sin(_time * 2.2 + float(id % 7)) * 0.05
			_fly_turret_head(p, tu, delta)
			(p["gun"] as Node3D).position.z = tu.recoil * 0.08
			(p["gun"] as Node3D).rotation.z = sin(_time * 1.7 + float(id % 5)) * 0.06
			light.global_position = (p["tip"] as Node3D).global_position
		light.light_energy = tu.flash * 3.0
		light.light_cull_mask = _room_mask(root.global_position)

	for id in _pieces.keys():
		if not seen.has(id):
			(_pieces[id]["root"] as Node3D).queue_free()
			_pieces.erase(id)

	# Floor loot: a small grey case with a white glowing band, bobbing.
	if battle.loot_pos != Vector2.INF:
		if _loot == null:
			_loot = Node3D.new()
			var box := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.42, 0.22, 0.3)
			box.mesh = bm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("6c6c72")
			box.material_override = m
			box.position.y = 0.11
			_loot.add_child(box)
			var band := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(0.44, 0.05, 0.32)
			band.mesh = bb
			var bmat := StandardMaterial3D.new()
			bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bmat.albedo_color = Color("f2f2f2")
			band.material_override = bmat
			band.position.y = 0.16
			_loot.add_child(band)
			world.add_child(_loot)
		_loot.visible = true
		_loot.position = ground(battle.loot_pos) + Vector3(0, 0.04 + 0.04 * sin(_time * 3.0), 0)
		_loot.rotation.y = _time * 0.8
	elif _loot:
		_loot.visible = false
	# Mines.
	var lv := int(GameState.defenses["mine"])
	var seen_mines := {}
	for m in battle.mines():
		var id := m.get_instance_id()
		seen_mines[id] = true
		if not _mines.has(id):
			var node := _load_model("mine_t%d.glb" % (1 if lv < 10 else 2 if lv < 20 else 3 if lv < 40 else 4))
			world.add_child(node)
			_mines[id] = node
		var n: Node3D = _mines[id]
		n.position = ground(m.position)
		n.scale = Vector3.ONE * _m2w() * PIECE_BULK * 1.2 * m.scale.x
	for id in _mines.keys():
		if not seen_mines.has(id):
			(_mines[id] as Node3D).queue_free()
			_mines.erase(id)


func _place(root: Node3D, n: Node2D, on: bool, delta: float) -> void:
	root.position = ground(n.position)
	root.rotation.y = -n.rotation
	var k := move_toward(root.scale.x, 1.0 if on else 0.0, delta * 6.0)
	root.scale = Vector3.ONE * maxf(k, 0.001)
	root.visible = k > 0.01


## Render layer of a room's floor and furniture. Lights without shadows
## (muzzle flash, halo, turret, blasts) light only their own room's layer
## plus layer 1 (characters, walls), so they never shine through a wall.
static func room_layer(room: int) -> int:
	if room < 0:
		room = FloorMap.START
	return 1 << (1 + room % 19)


func _room_mask(p: Vector3) -> int:
	return 1 | room_layer(FloorMap.room_of(to_floor(p)))


func _flash_at(pos: Vector3, color: Color, energy: float, radius: float, time: float) -> void:
	var l := OmniLight3D.new()
	l.light_cull_mask = _room_mask(pos)
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.position = pos + Vector3(0, 0.8, 0)
	world.add_child(l)
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, time)
	t.tween_callback(l.queue_free)


func _on_mine_exploded(at: Vector2) -> void:
	_flash_at(ground(at), Color("ff7040"), 6.0, 6.0, 0.45)
	_splatter(ground(at), false)


# --- Drone abilities: 전기 충격 bolt and 미사일 ---------------------------------

const ZAP_COLOR := Color("bfe8ff")
const ZAP_TIME := 0.32
const MISSILE_ARC := 1.6
## Live effects: {"kind", "a", "b", "t", "node", ...}.
var _drone_fx: Array[Dictionary] = []
var _fx_unshaded := {}


func _fx_mat(c: Color, add := true) -> StandardMaterial3D:
	var key := "%s%s" % [c.to_html(), add]
	if not _fx_unshaded.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if add:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_receive_shadows = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_fx_unshaded[key] = m
	return _fx_unshaded[key]


## Where a drone ability leaves from: the drone's nose, else the survivor's gun.
func _ability_from(from: Vector2) -> Vector3:
	if from.distance_to(battle.hero.position) < 2.0:
		return ground(from) + Vector3(0, 1.1, 0)
	return ground(from) + Vector3(0, DRONE_HOVER, 0)


func _on_drone_ability(kind: String, from: Vector2, to: Vector2) -> void:
	var a := _ability_from(from)
	var b := ground(to) + Vector3(0, 0.6, 0)
	if kind == "zap":
		var mi := MeshInstance3D.new()
		mi.mesh = ImmediateMesh.new()
		mi.material_override = _fx_mat(ZAP_COLOR)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(mi)
		_drone_fx.append({"kind": "zap", "a": a, "b": b, "t": 0.0, "node": mi, "seed": randi()})
		_flash_at(ground(to), Color("7fd0ff"), 1.6, 3.0, 0.25)
	elif kind == "missile":
		var root := Node3D.new()
		var body := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.05
		cyl.bottom_radius = 0.07
		cyl.height = 0.42
		cyl.radial_segments = 6
		cyl.rings = 1
		body.mesh = cyl
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color("5a5e57")
		bm.roughness = 0.6
		body.material_override = bm
		body.rotation.x = -PI / 2
		root.add_child(body)
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.06
		cone.height = 0.14
		cone.radial_segments = 6
		cone.rings = 1
		tip.mesh = cone
		var tm := StandardMaterial3D.new()
		tm.albedo_color = Color("e2762e")
		tip.material_override = tm
		tip.rotation.x = -PI / 2
		tip.position.z = -0.27
		root.add_child(tip)
		var flame := MeshInstance3D.new()
		var fs := SphereMesh.new()
		fs.radius = 0.09
		fs.height = 0.26
		fs.radial_segments = 6
		fs.rings = 3
		flame.mesh = fs
		flame.material_override = _fx_mat(Color("ffb050"))
		flame.position.z = 0.28
		root.add_child(flame)
		root.scale = Vector3.ONE * 0.7
		world.add_child(root)
		root.position = a
		_drone_fx.append({"kind": "missile", "a": a, "b": ground(to) + Vector3(0, 0.15, 0), "t": 0.0, "node": root, "puff": 0.0})
		_flash_at(a, Color("ffb050"), 2.5, 2.5, 0.2)


func _sync_drone_fx(delta: float) -> void:
	for fx in _drone_fx.duplicate():
		fx["t"] = float(fx["t"]) + delta
		var t: float = fx["t"]
		var node: Node3D = fx["node"]
		match str(fx["kind"]):
			"zap":
				if t >= ZAP_TIME:
					node.queue_free()
					_drone_fx.erase(fx)
					continue
				_draw_bolt(node as MeshInstance3D, fx["a"], fx["b"], 1.0 - t / ZAP_TIME, int(fx["seed"]) + int(t * 30.0))
			"missile":
				var k := clampf(t / Balance.MISSILE_FLIGHT, 0.0, 1.0)
				var a: Vector3 = fx["a"]
				var b: Vector3 = fx["b"]
				var p := a.lerp(b, k) + Vector3(0, sin(k * PI) * MISSILE_ARC, 0)
				var dir := p - node.position
				node.position = p
				if dir.length() > 0.001:
					node.look_at(p + dir, Vector3.UP)
				fx["puff"] = float(fx["puff"]) - delta
				if float(fx["puff"]) <= 0.0:
					fx["puff"] = 0.05
					_smoke_puff(p - dir.normalized() * 0.3)
				if k >= 1.0:
					node.queue_free()
					_drone_fx.erase(fx)
			"puff":
				var life := 0.45
				if t >= life:
					node.queue_free()
					_drone_fx.erase(fx)
					continue
				node.scale = Vector3.ONE * (1.0 + t * 2.5)
				node.position.y += delta * 0.4
				((node as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 0.4 * (1.0 - t / life)


func _smoke_puff(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 10
	sm.rings = 4
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.7, 0.68, 0.64, 0.4)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)
	mi.position = at
	_drone_fx.append({"kind": "puff", "t": 0.0, "node": mi})


## A forked lightning bolt a->b as flat ribbons (facing the camera from above),
## plus a crackle of short arcs round the spot it hits.
func _draw_bolt(mi: MeshInstance3D, a: Vector3, b: Vector3, fade: float, seed_n: int) -> void:
	var im := mi.mesh as ImmediateMesh
	im.clear_surfaces()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [a]
	var n := 9
	var side := (b - a).cross(Vector3.UP).normalized()
	for i in range(1, n):
		var k := float(i) / n
		pts.append(a.lerp(b, k) + side * rng.randf_range(-0.28, 0.28) + Vector3(0, rng.randf_range(-0.15, 0.15), 0))
	pts.append(b)
	_ribbon(im, pts, 0.05, Color(ZAP_COLOR, fade * 0.7))
	_ribbon(im, pts, 0.016, Color(1, 1, 1, fade))
	# Crackle on the ground round the hit.
	var g := b - Vector3(0, 0.55, 0)
	for j in 6:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(0.5, 1.0)
		var q: Array[Vector3] = [g + Vector3(0, 0.1, 0)]
		for s in 3:
			var kk := float(s + 1) / 3.0
			q.append(g + Vector3(cos(ang) * r * kk + rng.randf_range(-0.15, 0.15), 0.1, sin(ang) * r * kk + rng.randf_range(-0.15, 0.15)))
		_ribbon(im, q, 0.022, Color(ZAP_COLOR, fade * 0.8))
	im.surface_end()


func _ribbon(im: ImmediateMesh, pts: Array[Vector3], w: float, c: Color) -> void:
	for i in pts.size() - 1:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var d := (p1 - p0)
		var off := Vector3(-d.z, 0, d.x).normalized() * w
		if off.length() < 0.001:
			off = Vector3(w, 0, 0)
		for v in [p0 - off, p0 + off, p1 + off, p0 - off, p1 + off, p1 - off]:
			im.surface_set_color(c)
			im.surface_add_vertex(v)


# --- Survivor ----------------------------------------------------------------

func _build_hero() -> void:
	hero3d = Character3D.new(HERO_SCENE, HERO_HEIGHT)
	world.add_child(hero3d)
	hero3d.position = ground(battle.hero.position)
	hero3d.rotation.y = PI
	hero3d.play("idle", 0.0)
	_attach_gun()
	# Muzzle flash.
	_hero_light = OmniLight3D.new()
	_hero_light.light_color = Color("ffd8b0")
	_hero_light.omni_range = 3.0
	_hero_light.light_energy = 0.0
	world.add_child(_hero_light)
	# Soft pool of light around the survivor (no shadow).
	_halo = OmniLight3D.new()
	_halo.light_color = Color("f2f0ea")
	_halo.light_energy = 2.2
	_halo.omni_range = 2.6
	_halo.omni_attenuation = 1.4
	world.add_child(_halo)
	# Flashlight: the one shadowed light.
	_flash = SpotLight3D.new()
	_flash.light_color = Color("fff6e6")
	_flash.light_energy = 2.4
	_flash.spot_range = 16.0
	_flash.spot_angle = 21.0
	_flash.spot_angle_attenuation = 0.6
	_flash.spot_attenuation = 0.7
	_flash.shadow_enabled = true
	_flash.shadow_bias = 0.04
	world.add_child(_flash)
	_beam = MeshInstance3D.new()
	_beam_im = ImmediateMesh.new()
	_beam.mesh = _beam_im
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.vertex_color_use_as_albedo = true
	bm.no_depth_test = false
	_beam.material_override = bm
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_beam)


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
	# Where the gun sits (the hold, as a shooter does it): a long gun's butt
	# in the right shoulder pocket, just inside and in front of the shoulder
	# joint (model right = -x); a pistol held out on the body's centre line
	# at shoulder height, both arms forward (isosceles). Kept in Spine2's
	# frame so it follows the body as it kneels or leans.
	var sh := skel.get_bone_global_rest(skel.find_bone("mixamorig_RightArm")).origin
	_pocket_long = rest.basis.inverse() * (sh + Vector3(POCKET.x, POCKET.y, POCKET.z) * k - rest.origin)
	var mid := Vector3(rest.origin.x, sh.y + PISTOL_AT.y * k, sh.z + PISTOL_AT.z * k)
	_pocket_pistol = rest.basis.inverse() * (mid - rest.origin)
	_gun = gun
	gun.position = _pocket_long
	_gun_home = gun.position
	_gun_k = k
	_build_gun_mesh()
	# Both hands hold it at all times (grip points set per gun).
	_arm_aim = ArmAim.new()
	_arm_aim.influence = 1.0
	_arm_aim.gun = _gun
	_arm_aim.right_grip = _right_grip
	_arm_aim.left_grip = _left_grip
	skel.add_child(_arm_aim)
	_build_armor()
	GameState.changed.connect(_on_gear_changed)


var _gun_kind := ""
## Butt in the shoulder pocket: from the right shoulder joint, m on a
## 1.85 m person (x inward, y up, z forward).
const POCKET := Vector3(0.045, -0.035, 0.085)
## Pistol hold point from the shoulder joints' height/depth (y up, z fwd).
const PISTOL_AT := Vector3(0.0, -0.06, 0.15)
## Held out in both hands on the centre line (no stock).
const HANDGUNS := ["pistol", "gl"]
const HANDGUN_GRIP := 0.2  # m from the hold point to a handgun's grip
## Furthest the support hand holds from the butt (m on a 1.85 m person).
const LEFT_REACH := 0.44
## Butt to pistol grip, at most (a real M4 with the stock in: ~0.3 m).
const RIGHT_REACH := 0.3
var _pocket_long := Vector3.ZERO
var _gun_back := 0.0  # z of the gun's back end (0 = butt at the origin)
var _pocket_pistol := Vector3.ZERO
## Where the hands hold the current gun (children of _gun).
var _right_grip: Node3D
var _left_grip: Node3D
const GRIPS := {
	"pistol": [Vector3(0.0, -0.08, -0.29), Vector3(0.0, -0.09, -0.31)],
	"smg": [Vector3(0.0, -0.06, -0.1), Vector3(0.0, -0.04, -0.28)],
	"shotgun": [Vector3(0.0, -0.04, 0.06), Vector3(0.0, -0.05, -0.33)],
	"rifle": [Vector3(0.0, -0.07, -0.04), Vector3(0.0, -0.04, -0.3)],
	"lmg": [Vector3(0.0, -0.08, -0.04), Vector3(0.0, -0.04, -0.42)],
	"sniper": [Vector3(0.0, -0.07, -0.02), Vector3(0.0, -0.03, -0.42)],
	"flame": [Vector3(0.0, -0.06, 0.04), Vector3(0.0, -0.05, -0.36)],
	"gl": [Vector3(0.0, -0.09, -0.22), Vector3(0.0, -0.08, -0.36)],
}
var _helmet_tier := -1
var _vest_tier := -1
var _boots_grade := -1
var _gun_grade := -1
var _armor_nodes: Array[Node3D] = []


func _gun_signature() -> String:
	var sig := GameState.weapon + str(GameState.gun_grade(GameState.weapon))
	for p in Balance.GUN_PARTS:
		sig += str(Balance.part_tier(GameState.equip[p]))
	return sig


func _on_gear_changed() -> void:
	if _gun_signature() != _gun_kind:
		_build_gun_mesh()
	if _look_signature() != _look_sig:
		_build_armor()


var _suit := ""


## Real CC0 gun models (tools/pack_guns.gd) per type: [back end z, muzzle
## z] in meters on a 1.85 m person for the type's reference model. Rifle,
## every type uses GunKit (a different design per grade); the reference
## model only sets the scale. Optional 4th value: longest gun allowed, as
## a multiple of the reference length (default 1.2).
## Seen from the top camera a true-size gun is a hairline, so it is drawn
## thicker; its LENGTH stays real (it was 1.37x, which pushed the stock
## through the body).
const GUN_READ_SCALE := Vector3(1.95, 1.7, 1.0)
const BULKY_GUNS := ["lmg", "flame", "gl"]
const BULKY_READ_SCALE := Vector3(1.5, 1.3, 1.0)
const REAL_GUNS := {
	"rifle": ["m4a1", 0.33, -0.68],
	"pistol": ["makarov", -0.27, -0.42],
	"smg": ["grease", 0.13, -0.51],
	"shotgun": ["pump", 0.32, -0.7],
	"sniper": ["sniper", 0.38, -0.84],
	"lmg": ["m4a1", 0.33, -0.68],
	"flame": ["m4a1", 0.33, -0.68],
	"gl": ["makarov", -0.27, -0.42, 2.6],
}


## Puts the worn gun's model on _gun; returns the muzzle z (0.0 = no model
## for this type). The reference model sets the scale, so a longer design
## (a marksman barrel, a suppressor) reaches further forward while the
## stock stays at the shoulder.
var _real_bore := 0.03


func _real_gun() -> float:
	var r: Array = REAL_GUNS.get(GameState.weapon, [])
	if r.is_empty():
		return 0.0
	var ref := load("res://assets/models/guns/%s.res" % r[0]) as Mesh
	if ref == null:
		return 0.0
	var rb := ref.get_aabb()
	var sc: float = (float(r[1]) - float(r[2])) / rb.size.z
	var gg := clampi(GameState.gun_grade(GameState.weapon), 0, 8)
	var node: Node3D
	var muzzle := rb.position.z
	node = GunKit.build(GameState.weapon, gg)
	muzzle = float(node.get_meta("muzzle", muzzle))
	# Back end at the shoulder, receiver top at 8 cm.
	var back := -INF
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		back = maxf(back, (mi.transform * mi.get_aabb()).end.z)
	# Long builds (marksman barrel, suppressor) shrink a little so the gun
	# stays at most 1.2x the reference length in the hands.
	var cap: float = r[3] if r.size() > 3 else 1.2
	sc = minf(sc, (float(r[1]) - float(r[2])) * cap / maxf(back - muzzle, 0.01))
	# Seen from above a true-to-scale gun is a hairline that seems to grow
	# out of the head (이드 2026-12-22): fatten it for reading, length almost
	# real so the hands still meet the grips.
	var fat := GUN_READ_SCALE
	if GameState.weapon in BULKY_GUNS:
		# Drums, tanks and ammo boxes are already wide: drawn as thick as a
		# rifle they turned into blocks bigger than the chest.
		fat = BULKY_READ_SCALE
	node.scale = Vector3(sc * fat.x, sc * fat.y, sc * fat.z)
	node.position = Vector3(0, 0.08 - rb.end.y * sc * fat.y, float(r[1]) - back * sc * fat.z)
	if node.has_meta("grip_z"):
		# Held like a pistol: the model's grip lands on the hand's grip.
		var g: Array = GRIPS[GameState.weapon]
		node.position.z = (g[0] as Vector3).z - float(node.get_meta("grip_z")) * sc * fat.z
	_gun.add_child(node)
	# Bore height in _gun space (the laser and flash start there).
	_real_bore = 0.03
	if node.has_meta("bore"):
		_real_bore = node.position.y + float(node.get_meta("bore")) * sc * fat.y
	return node.position.z + muzzle * sc * fat.z


## mi's transform in anc's space, walking up the parents (works before
## the nodes are in the tree).
func _local_to(anc: Node3D, mi: Node3D) -> Transform3D:
	var t := mi.transform
	var n := mi.get_parent() as Node3D
	while n != null and n != anc:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


## Gun shape follows the equipped weapon (meters on a 1.85 m person;
## barrel along -Z).
func _build_gun_mesh() -> void:
	_gun_kind = _gun_signature()
	for c in _gun.get_children():
		_gun.remove_child(c)
		c.queue_free()
	var metal := _mat(Color("23272e"), 0.4, 0.6)
	var dark := _mat(Color("3a3f48"), 0.6)
	var tip := -0.68
	var real := _real_gun()
	match "real" if real else GameState.weapon:
		"real":
			tip = real
		"pistol":
			_box(Vector3(0.045, 0.07, 0.2), Vector3(0, 0.0, -0.36), metal, _gun)
			_box(Vector3(0.04, 0.11, 0.05), Vector3(0, -0.07, -0.3), dark, _gun)
			tip = -0.47
		"smg":
			_box(Vector3(0.06, 0.1, 0.34), Vector3(0, 0.01, -0.2), metal, _gun)
			_box(Vector3(0.035, 0.035, 0.14), Vector3(0, 0.03, -0.43), metal, _gun)
			_box(Vector3(0.04, 0.2, 0.05), Vector3(0, -0.12, -0.18), dark, _gun)
			_box(Vector3(0.03, 0.05, 0.16), Vector3(0, 0.0, 0.05), dark, _gun)
			tip = -0.51
		"shotgun":
			_box(Vector3(0.07, 0.09, 0.42), Vector3(0, 0.02, -0.12), metal, _gun)
			_box(Vector3(0.06, 0.06, 0.36), Vector3(0, 0.04, -0.5), metal, _gun)
			_box(Vector3(0.075, 0.06, 0.16), Vector3(0, -0.03, -0.46), dark, _gun)
			_box(Vector3(0.07, 0.11, 0.24), Vector3(0, -0.01, 0.2), dark, _gun)
			tip = -0.7
		"lmg":
			_box(Vector3(0.08, 0.11, 0.7), Vector3(0, 0.02, -0.18), metal, _gun)
			_box(Vector3(0.05, 0.05, 0.3), Vector3(0, 0.03, -0.66), metal, _gun)
			_box(Vector3(0.1, 0.14, 0.14), Vector3(0, -0.11, -0.2), dark, _gun)  # ammo box
			_box(Vector3(0.015, 0.18, 0.015), Vector3(0.04, -0.09, -0.6), dark, _gun)  # bipod
			_box(Vector3(0.015, 0.18, 0.015), Vector3(-0.04, -0.09, -0.6), dark, _gun)
			_box(Vector3(0.07, 0.11, 0.22), Vector3(0, 0.0, 0.26), dark, _gun)
			tip = -0.82
		"sniper":
			_box(Vector3(0.055, 0.08, 0.7), Vector3(0, 0.02, -0.12), metal, _gun)
			_box(Vector3(0.035, 0.035, 0.36), Vector3(0, 0.03, -0.64), metal, _gun)
			_box(Vector3(0.05, 0.06, 0.26), Vector3(0, 0.1, -0.18), dark, _gun)  # scope
			_box(Vector3(0.05, 0.12, 0.05), Vector3(0, -0.08, -0.04), dark, _gun)
			_box(Vector3(0.06, 0.12, 0.24), Vector3(0, -0.01, 0.26), dark, _gun)
			tip = -0.84
		"flame":
			_box(Vector3(0.05, 0.05, 0.78), Vector3(0, 0.03, -0.3), metal, _gun)  # wand
			_box(Vector3(0.09, 0.09, 0.08), Vector3(0, 0.03, -0.68), dark, _gun)  # nozzle
			_box(Vector3(0.1, 0.16, 0.2), Vector3(0, -0.1, -0.16), _mat(Color("8a2a1e"), 0.6), _gun)  # fuel tank
			_box(Vector3(0.04, 0.12, 0.05), Vector3(0, -0.07, 0.02), dark, _gun)
			_box(Vector3(0.06, 0.08, 0.18), Vector3(0, 0.0, 0.18), dark, _gun)
			tip = -0.74
		"gl":
			_box(Vector3(0.1, 0.1, 0.3), Vector3(0, 0.03, -0.36), metal, _gun)  # fat barrel
			_box(Vector3(0.06, 0.08, 0.12), Vector3(0, -0.01, -0.2), dark, _gun)
			_box(Vector3(0.045, 0.12, 0.05), Vector3(0, -0.08, -0.2), dark, _gun)
			tip = -0.52
		_:
			_box(Vector3(0.06, 0.09, 0.62), Vector3(0, 0.02, -0.16), metal, _gun)
			_box(Vector3(0.04, 0.04, 0.22), Vector3(0, 0.03, -0.56), metal, _gun)
			_box(Vector3(0.05, 0.13, 0.06), Vector3(0, -0.08, -0.08), metal, _gun)
			_box(Vector3(0.06, 0.1, 0.22), Vector3(0, 0.0, 0.22), dark, _gun)
	# Parts: each shows once fitted and grows with its tier.
	var red := _mat(RED, 0.5)
	var bt := Balance.part_tier(GameState.equip["weapon"])
	if bt > 0 and not real:  # heavy barrel shroud with cooling slots
		_box(Vector3(0.07, 0.07, 0.12 + bt * 0.04), Vector3(0, 0.03, tip + 0.1), dark, _gun)
		if bt >= 3:
			_box(Vector3(0.075, 0.012, 0.1), Vector3(0, 0.07, tip + 0.1), red, _gun)
	var mt := Balance.part_tier(GameState.equip["gloves"])
	if mt > 0 and not real:  # longer magazine, a drum at the top tier
		if mt >= 3:
			_box(Vector3(0.12, 0.14, 0.14), Vector3(0, -0.12, tip * 0.45), metal, _gun)
		else:
			_box(Vector3(0.045, 0.14 + mt * 0.06, 0.06), Vector3(0, -0.1 - mt * 0.03, tip * 0.45), metal, _gun)
	# Real models (GunKit) carry their own scope and muzzle per grade: the
	# old box parts floated beside them as big black plates.
	var st := Balance.part_tier(GameState.equip["ring"])
	if st > 0 and not real:  # scope on top, red lens at the top tier
		_box(Vector3(0.05 + st * 0.01, 0.06, 0.16 + st * 0.05), Vector3(0, 0.1, tip * 0.4), metal, _gun)
		if st >= 3:
			_box(Vector3(0.05, 0.05, 0.01), Vector3(0, 0.1, tip * 0.4 - 0.12), red, _gun)
	var ct := Balance.part_tier(GameState.equip["silencer"])
	if ct > 0 and not real:  # suppressor on the muzzle
		var len := 0.14 + ct * 0.06
		_box(Vector3(0.06, 0.06, len), Vector3(0, 0.03, tip - len / 2.0), dark, _gun)
		tip -= len
	_gun_tip = Node3D.new()
	_gun_tip.position = Vector3(0, _real_bore if real else 0.03, tip)
	_gun.add_child(_gun_tip)
	var grips: Array = GRIPS.get(GameState.weapon, GRIPS["rifle"])
	_right_grip = Node3D.new()
	_right_grip.position = grips[0]
	_gun.add_child(_right_grip)
	_left_grip = Node3D.new()
	_left_grip.position = grips[1]
	_gun.add_child(_left_grip)
	if _arm_aim:
		_arm_aim.right_grip = _right_grip
		_arm_aim.left_grip = _left_grip
	# Gun grade: a stripe along the receiver in the grade colour (glowing from S).
	var gg := GameState.gun_grade(GameState.weapon)
	# Real models keep their own finish (the survivor's look shows the grade).
	if gg >= 1 and not real:
		var gm := _grade_mat(gg, 0.85)
		# On the receiver only (it used to reach 14 cm behind the gun, into
		# the wrist and chest).
		_box(Vector3(0.068, 0.014 + 0.002 * gg, minf(0.12 + 0.02 * gg, 0.2)), Vector3(0, 0.068, -0.2), gm, _gun)
		if gg >= 4:
			_box(Vector3(0.066, 0.03, 0.02), Vector3(0, 0.0, -0.06), gm, _gun)
	_muzzle_fx = _make_muzzle_flash()
	_gun_tip.add_child(_muzzle_fx)
	# The gun's origin is its butt (the hold point is the shoulder pocket):
	# slide everything so the back end of the stock is at z = 0. A pistol
	# keeps its layout and is held out in front.
	var pistol := GameState.weapon in HANDGUNS
	_gun_back = 0.0
	if pistol:
		# Held out in front: the grip a fixed reach ahead of the hold point,
		# so both arms meet on it and the back of the gun clears the chest.
		var hb := -INF
		for c in _gun.find_children("*", "MeshInstance3D", true, false):
			hb = maxf(hb, (_local_to(_gun, c) * (c as MeshInstance3D).get_aabb()).end.z)
		var shift := -HANDGUN_GRIP - _right_grip.position.z
		for c in _gun.get_children():
			(c as Node3D).position.z += shift
		_gun_back = hb + shift
	else:
		var back := -INF
		for c in _gun.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			var t := _local_to(_gun, mi)
			back = maxf(back, (t * mi.get_aabb()).end.z)
		if back > -INF:
			for c in _gun.get_children():
				(c as Node3D).position.z -= back
		# Support hand no further out than a real hold on the handguard
		# (arms are 0.6 m; a longer reach left the hand off the gun).
		_left_grip.position.z = maxf(_left_grip.position.z, -LEFT_REACH)
		_right_grip.position.z = maxf(_right_grip.position.z, -RIGHT_REACH)
	# Bore line at the origin's height: the model's body centred just
	# below it (some models came in with their body 0.3 m low, which put
	# the gun at the hip while the hold point was at the shoulder).
	var lo := INF
	var hi := -INF
	for c in _gun.find_children("*", "MeshInstance3D", true, false):
		if _gun_tip.is_ancestor_of(c):
			continue
		var ab := _local_to(_gun, c) * (c as MeshInstance3D).get_aabb()
		lo = minf(lo, ab.position.y)
		hi = maxf(hi, ab.end.y)
	if hi > lo:
		var dy := -0.02 - (lo + hi) / 2.0
		for c in _gun.get_children():
			if c != _right_grip and c != _left_grip:
				(c as Node3D).position.y += dy
	_gun.position = _pocket_pistol if pistol else _pocket_long
	if "posemark" in OS.get_cmdline_user_args():
		for spec in [[_gun, Vector3(0, 0, _gun_back), Color.RED], [_gun, _gun_tip.position, Color.BLUE]]:
			var mk := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.04
			sm.height = 0.08
			mk.mesh = sm
			var mm := StandardMaterial3D.new()
			mm.albedo_color = spec[2]
			mm.no_depth_test = true
			mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mk.material_override = mm
			mk.position = spec[1]
			(spec[0] as Node3D).add_child(mk)
		var sh_att := hero3d.bone_attachment("mixamorig_RightArm")
		var mk2 := MeshInstance3D.new()
		var sm2 := SphereMesh.new()
		sm2.radius = 0.04 * _gun_k
		sm2.height = 0.08 * _gun_k
		mk2.mesh = sm2
		var mm2 := StandardMaterial3D.new()
		mm2.albedo_color = Color.GREEN
		mm2.no_depth_test = true
		mm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mk2.material_override = mm2
		sh_att.add_child(mk2)
	_gun_home = _gun.position
	_gun_rest = _gun.position


## The survivor's look follows the worn gear: HeroLook turns the average
## grade into a tier (survivor -> regular -> special ops -> exo-suit ->
## prototype) and dresses the body for it. Debug "-- herotier=N" forces one.
func _build_armor() -> void:
	if hero3d.has_meta("concept"):
		return  # debug concept suit: keep it (a re-dress put the old kit back)
	for n in _armor_nodes:
		n.queue_free()
	_armor_nodes.clear()
	_helmet_tier = GameState.armor_grade("helmet")
	_vest_tier = GameState.armor_grade("armor")
	_boots_grade = GameState.armor_grade("boots")
	_suit = GameState.suit
	_look_sig = _look_signature()
	var t := HeroLook.tier_for(_worn_grades())
	var slots := {}
	for slot in HeroLook.SLOTS:
		slots[slot] = GameState.armor_grade(slot)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("herotier="):
			t = int(a.substr(9))
			slots = {}
	if _look == null:
		_look = HeroLook.new(hero3d, HERO_HEIGHT)
		hero3d.add_child(_look)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("concept="):
			# Concept suits replace every worn piece: no HeroLook kit.
			t = 0
			slots = {}
			for slot in HeroLook.SLOTS:
				slots[slot] = -1
	_look.apply(t, slots)
	# Debug "-- concept=a cgrade=2": a redesign concept suit, for battle shots.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("concept=") and not hero3d.has_meta("concept"):
			hero3d.set_meta("concept", true)
			var cg := 0
			for b in OS.get_cmdline_user_args():
				if b.begins_with("cgrade="):
					cg = int(b.substr(7))
			var olds := {}
			for n in hero3d.find_children("*", "MeshInstance3D", true, false):
				olds[n] = (n as MeshInstance3D).mesh
			ArmorConcepts.dress(hero3d, a.substr(8), cg)
			var dressed: Mesh = null
			for n in olds:
				if (n as MeshInstance3D).mesh != olds[n]:
					dressed = (n as MeshInstance3D).mesh
			# Other copies of the old body (e.g. a second pass) go.
			for n in olds:
				var mi := n as MeshInstance3D
				if mi.mesh == olds[n] and mi.mesh and mi.mesh.get_surface_count() >= 2:
					print("CONCEPT hide ", mi.get_path())
					mi.visible = false
	if _hero_ring:
		_hero_ring.queue_free()
	_hero_ring = _look.make_ring()
	hero3d.add_child(_hero_ring)
	if _hero_dead > 0.0:
		_hero_ring.visible = false


var _look: HeroLook
var _look_sig := ""


## Grades of the gun and the six armour parts (-1 = empty slot).
func _worn_grades() -> Array:
	var gs: Array = []
	var g := GameState.worn_item("gun")
	gs.append(-1 if g.is_empty() else int(g["grade"]))
	for slot in ["helmet", "shoulder", "armor", "hands", "knee", "boots"]:
		gs.append(GameState.armor_grade(slot))
	return gs


func _look_signature() -> String:
	return str(_worn_grades()) + GameState.suit


## Material in a grade's colour: `amount` of the colour over dark steel;
## S and above glow.
func _grade_mat(g: int, amount: float) -> StandardMaterial3D:
	var c := Balance.grade_color(g)
	var m := _mat(Color("2c2e33").lerp(c, amount), 0.55, 0.3)
	if g >= Balance.GRADE_GLOW_FROM:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = [0.6, 0.5, 0.3][mini(g - Balance.GRADE_GLOW_FROM, 2)]
	return m


## A node riding a bone, offset in meters in the model's rest frame, with
## the bone's rest rotation undone so boxes line up with the body.
func _part(bone: String, offset_m: Vector3, k: float) -> Node3D:
	var ba := hero3d.bone_attachment(bone)
	if ba == null:
		return null
	var skel := ba.get_parent() as Skeleton3D
	var rest := skel.get_bone_global_rest(skel.find_bone(bone))
	var node := Node3D.new()
	node.basis = rest.basis.inverse().scaled(Vector3.ONE * k)
	node.position = rest.basis.inverse() * (offset_m * k)
	ba.add_child(node)
	_armor_nodes.append(ba)
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node


## Screen point of the rifle's muzzle, for tracers.
func hero_muzzle() -> Vector2:
	if _gun_tip:
		return battle.to_world(camera.unproject_position(_gun_tip.global_position))
	return battle.hero.position + Vector2(0, -20)


## Screen point of a zombie's chest, where shots aim.
func aim_point(z: Zombie) -> Vector2:
	var c: Character3D = _zombies.get(z.get_instance_id())
	if c:
		return battle.to_world(camera.unproject_position(c.global_position + Vector3(0, c.height * 0.75, 0)))
	return z.position + Vector2(0, -20)


## Screen point of the turret's barrel end.
## Point the barrel (-Z) so that, on screen, it lies on the line from the muzzle
## to the aim point (shots are drawn tip -> aim in screen space): the aim's
## screen ray meets the muzzle's height at the spot the head faces.
## How a drone carries itself between shots: nose turned smoothly onto its
## target while it has one, else along where it flies, dipping the nose with
## speed and banking into turns.
func _fly_turret_head(p: Dictionary, tu: Turret, delta: float) -> void:
	var head_node: Node3D = p["head"]
	var want := head_node.rotation
	var rate := 7.0
	var aiming := tu.aim_hold > 0.0 and tu.aim_at != Vector2.INF
	if aiming:
		var keep := head_node.rotation
		_aim_turret_head(p, tu)
		want = head_node.rotation
		head_node.rotation = keep
		rate = 16.0
	var speed := tu.vel.length()
	if not aiming and speed > 30.0:
		var d := ground(tu.position + tu.vel) - ground(tu.position)
		want.y = atan2(-d.x, -d.z)
		want.x = -0.28 * clampf(speed / DRONE_FLY_TOP, 0.0, 1.0)
	elif not aiming:
		want.x = 0.0
	var prev_yaw := head_node.rotation.y
	var k := minf(delta * rate, 1.0)
	var yaw := lerp_angle(prev_yaw, want.y, k)
	var turn := wrapf(yaw - prev_yaw, -PI, PI) / maxf(delta, 0.001)
	var bank := clampf(-turn * 0.12, -0.5, 0.5)
	head_node.rotation = Vector3(lerpf(head_node.rotation.x, want.x, k), yaw, lerpf(head_node.rotation.z, bank, minf(delta * 5.0, 1.0)))


func _aim_turret_head(p: Dictionary, tu: Turret) -> void:
	var head_node: Node3D = p["head"]
	var aim2d: Vector2 = tu.aim_at if tu.aim_at != Vector2.INF else tu.position + Vector2(0, -14) + Vector2.from_angle(tu.aim_angle) * 200.0
	var sp := battle.to_screen(aim2d)
	var ro := camera.project_ray_origin(sp)
	var rd := camera.project_ray_normal(sp)
	if absf(rd.y) < 0.001:
		return
	# The drone hovers above the fight: aim the whole drone (yaw + pitch) at the
	# floor point under the target, so the nose barrel points at it on screen even
	# when a zombie is right below it.
	var floor_y := ground(aim2d).y
	var at := ro + rd * ((floor_y - ro.y) / rd.y)
	var d := at - head_node.global_position
	var flat := Vector2(d.x, d.z).length()
	if flat > 0.02:
		head_node.rotation = Vector3(atan2(d.y, flat), atan2(-d.x, -d.z), 0.0)


func turret_muzzle(tu: Turret) -> Vector2:
	var p: Dictionary = _pieces.get(tu.get_instance_id(), {})
	if not p.is_empty() and p["head"] != null:
		_aim_turret_head(p, tu)  # this frame's target, before the shot leaves
		var tip3 := (p["tip"] as Node3D).global_position
		# Debug "-- aimcheck": prints, per shot, the on-screen angle between barrel and shot.
		if "aimcheck" in OS.get_cmdline_user_args() and tu.aim_at != Vector2.INF:
			var back := tip3 + (p["tip"] as Node3D).global_basis.z.normalized() * 0.5
			var a := camera.unproject_position(back)
			var b := camera.unproject_position(tip3)
			var c := battle.to_screen(tu.aim_at)
			print("AIMCHECK deg=%.2f" % rad_to_deg(absf((b - a).angle_to(c - b))), " ab=", (b - a).length(), " bc=", (c - b).length(), " h=", (p["head"] as Node3D).rotation)
		return battle.to_world(camera.unproject_position(tip3))
	return tu.position


## A short star of fire ahead of the muzzle (shown for a blink per shot).
func _make_muzzle_flash() -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.72, 0.28)
	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.albedo_color = Color(1.0, 0.97, 0.85)
	var root := MeshInstance3D.new()
	var outer := SphereMesh.new()
	outer.radius = 0.5
	outer.height = 1.0
	outer.radial_segments = 8
	outer.rings = 4
	root.mesh = null  # the camera-facing star below is the flash
	root.material_override = m
	root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := MeshInstance3D.new()
	body.mesh = outer
	body.material_override = m
	body.scale = Vector3(0.16, 0.1, 0.42)
	body.position = Vector3(0, 0, -0.2)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.visible = false  # blobby seen from the top camera; kept for a side view
	root.add_child(body)
	var side := MeshInstance3D.new()
	side.mesh = outer
	side.material_override = m
	side.scale = Vector3(0.36, 0.06, 0.1)
	side.position = Vector3(0, 0, -0.08)
	side.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	side.visible = false  # blobby seen from the top camera; kept for a side view
	root.add_child(side)
	var hot := MeshInstance3D.new()
	hot.mesh = outer
	hot.material_override = core
	hot.scale = Vector3(0.08, 0.11, 0.2)
	hot.position = Vector3(0, 0.01, -0.12)
	hot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hot.visible = false  # blobby seen from the top camera; kept for a side view
	root.add_child(hot)
	# The star facing the camera reads from the top view, where the flame
	# shapes above are seen end-on.
	var star := MeshInstance3D.new()
	star.name = "Star"
	star.mesh = FxKit.quad(1.0)
	star.material_override = FxKit.billboard_mat(FxKit.star(), Color(1, 1, 1, 1), true)
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star.position = Vector3(0, 0, -0.06)
	star.scale = Vector3.ONE * 0.22
	root.add_child(star)
	root.scale = Vector3.ONE
	root.mesh = null
	root.visible = false
	return root


## Floor point (world px) under a 3D point.
## Lights stay this far (px) from a wall in front: closer, the wall's
## shadow caster no longer catches the light and it leaks through.
const WALL_GAP := 34.0


## base + offset on the floor, pulled back (behind base if need be) to
## stay WALL_GAP short of the first wall ahead.
func _short_of_wall(base: Vector3, offset: Vector3) -> Vector3:
	var a := to_floor(base)
	var b := to_floor(base + offset)
	var probe := b + (b - a).normalized() * WALL_GAP
	var hit := FloorMap.clip(a, probe)
	if hit == probe:
		return base + offset
	var want := a.distance_to(b)
	var room := a.distance_to(hit) - WALL_GAP
	return base + offset * (room / maxf(want, 0.001))


func to_floor(v: Vector3) -> Vector2:
	var d := v - _g0
	var det := _gx.x * _gy.z - _gx.z * _gy.x
	return Vector2((d.x * _gy.z - d.z * _gy.x) / det, (_gx.x * d.z - _gx.z * d.x) / det)


## The flashlight's fan, each ray cut short where it meets a wall.
func _update_beam(origin: Vector3, yaw: float) -> void:
	_beam_im.clear_surfaces()
	_beam_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := _beam_length
	var half := deg_to_rad(21.0)
	var steps := 18
	var o2 := to_floor(Vector3(origin.x, 0, origin.z))
	var near := Color(1, 0.97, 0.9, 0.16)
	var ends: Array[Vector3] = []
	var fades: Array[float] = []
	for i in steps + 1:
		var a := yaw + lerpf(-half, half, float(i) / steps)
		var far3 := origin + Vector3(sin(a), 0, cos(a)) * length
		var hit := FloorMap.clip(o2, to_floor(Vector3(far3.x, 0, far3.z)))
		var p := ground(hit)
		ends.append(Vector3(p.x, 0.03, p.z))
		fades.append(clampf(Vector2(p.x - origin.x, p.z - origin.z).length() / length, 0.0, 1.0))
	var o := Vector3(origin.x, 0.03, origin.z) + Vector3(sin(yaw), 0, cos(yaw)) * 0.2
	for i in steps:
		_beam_im.surface_set_color(near)
		_beam_im.surface_add_vertex(o)
		_beam_im.surface_set_color(Color(1, 0.97, 0.9, 0.16 * (1.0 - fades[i + 1])))
		_beam_im.surface_add_vertex(ends[i + 1])
		_beam_im.surface_set_color(Color(1, 0.97, 0.9, 0.16 * (1.0 - fades[i])))
		_beam_im.surface_add_vertex(ends[i])
	_beam_im.surface_end()


var _beam_im: ImmediateMesh
var _muzzle_fx: MeshInstance3D
var _muzzle_t := 0.0
var _recoil := 0.0
var _gun_home := Vector3.ZERO
var _gun_k := 1.0
var _shells: Array = []
var _shell_mesh: BoxMesh
var _shell_mat: StandardMaterial3D


var _shot_at := -9.0


## Muzzle flash, the gun kicking back and a spent case flying out.
func _on_hero_shot(_muzzle: Vector2) -> void:
	_shot_at = _time
	_hero_light.light_energy = 4.0
	_muzzle_t = 0.07
	_recoil = 1.0
	if _muzzle_fx:
		_muzzle_fx.rotation.z = randf() * TAU
		_muzzle_fx.scale = Vector3.ONE * randf_range(1.6, 2.2)
		var st := _muzzle_fx.get_node_or_null("Star") as Node3D
		if st:
			st.scale = Vector3(randf_range(0.15, 0.21) * (1.0 if randf() < 0.5 else -1.0), randf_range(0.15, 0.21), 1.0)
		if _smoke_mat == null:
			_smoke_mat = FxKit.billboard_mat(FxKit.puff(), Color(0.78, 0.77, 0.75, 0.4), false)
		if _gun_tip and randf() < 0.6:
			var fwd := -_gun_tip.global_basis.z.normalized()
			_spawn_fx(_gun_tip.global_position + fwd * 0.08, _smoke_mat, 0.16, 2.2, 0.5, fwd * 0.5 + Vector3(0, 0.35, 0), -0.3)
	if _gun_tip == null:
		return
	if _shell_mesh == null:
		_shell_mesh = BoxMesh.new()
		_shell_mesh.size = Vector3(0.025, 0.025, 0.06)
		_shell_mat = StandardMaterial3D.new()
		_shell_mat.albedo_color = Color("c9b27a")
		_shell_mat.metallic = 0.6
		_shell_mat.roughness = 0.4
	var shell := MeshInstance3D.new()
	shell.mesh = _shell_mesh
	shell.material_override = _shell_mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(shell)
	var yaw := hero3d.rotation.y
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	shell.global_position = _gun.global_position + Vector3(0, 0.05, 0)
	var v := right * randf_range(1.2, 1.8) + Vector3(0, randf_range(1.6, 2.2), 0) - Vector3(sin(yaw), 0, cos(yaw)) * 0.4
	_shells.append({"n": shell, "v": v, "t": 0.0, "spin": Vector3(randf_range(-20, 20), randf_range(-20, 20), 0)})
	while _shells.size() > 24:
		(_shells.pop_front()["n"] as Node3D).queue_free()


func _sync_shot_fx(delta: float) -> void:
	_muzzle_t = maxf(_muzzle_t - delta, 0.0)
	if _muzzle_fx:
		_muzzle_fx.visible = _muzzle_t > 0.0
	_recoil = move_toward(_recoil, 0.0, delta * 7.0)
	if _gun:
		var back := ease(_recoil, 0.4)
		_gun.position = _gun_home + _gun.basis.z.normalized() * back * 0.06 * _gun_k
	for sh in _shells.duplicate():
		sh["t"] += delta
		var n: MeshInstance3D = sh["n"]
		if n.position.y > 0.02:
			sh["v"] += Vector3(0, -9.8, 0) * delta
			n.position += sh["v"] * delta
			n.rotation += sh["spin"] * delta
			if n.position.y <= 0.02:
				n.position.y = 0.02
				sh["v"] = Vector3.ZERO
		if sh["t"] > 2.5:
			n.queue_free()
			_shells.erase(sh)


var _hero_ring: Node3D


func _on_hero_down() -> void:
	if _hero_ring:
		_hero_ring.visible = false
	_hero_dead = 99.0  # lies still until the battle revives him on the new floor
	hero3d.replay("death", 0.15, 1.6)


func revive_hero() -> void:
	if _hero_ring:
		_hero_ring.visible = true
	_hero_dead = 0.0
	hero3d.play("idle", 0.0)


func _sync_hero(delta: float) -> void:
	var h := battle.hero
	var prev := hero3d.position
	hero3d.position = ground(h.position)
	var walk_speed := (hero3d.position - prev).length() / maxf(delta, 0.0001)
	var target := ground(h.position + Vector2.from_angle(h.aim_angle) * 120.0)
	hero3d.rotation.y = lerp_angle(hero3d.rotation.y, _heading(hero3d.position, target), minf(delta * 14.0, 1.0))
	_hero_light.light_energy = move_toward(_hero_light.light_energy, 0.0, delta * 14.0)
	_hero_light.position = _short_of_wall(hero3d.position, Vector3(0, 0, 0.6).rotated(Vector3.UP, hero3d.rotation.y)) + Vector3(0, 0.8, 0)
	_halo.position = hero3d.position + Vector3(0, HERO_HEIGHT * 1.8, 0.3)
	_halo.light_cull_mask = _room_mask(hero3d.position)
	_hero_light.light_cull_mask = _halo.light_cull_mask
	var yaw := hero3d.rotation.y
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	# The lamp sits a little ahead of the survivor, but never past a wall
	# he stands against (it would light the room behind it).
	_flash.position = _short_of_wall(hero3d.position, fwd * 0.5) + Vector3(0, HERO_HEIGHT * 0.9, 0)
	_flash.look_at(hero3d.position + fwd * 6.0, Vector3.UP)
	_update_beam(hero3d.position + fwd * 0.1, yaw)
	# Hiding: flashlight off.
	var dark := battle.hiding()
	var lamp := not _day or night()
	_flash.visible = not dark and lamp
	# By moonlight the lamp needs no shadow map of its own.
	_flash.shadow_enabled = not _day
	_halo.visible = lamp
	_halo.light_energy = 0.7 if night() else 2.2
	if _beam:
		_beam.visible = not dark and lamp
	_sync_shot_fx(delta)
	_point_gun(yaw)
	if h.hp_ratio < _last_hp - 0.001:
		_hurt_flash = 1.0
	_last_hp = h.hp_ratio
	_hurt_flash = move_toward(_hurt_flash, 0.0, delta * 5.0)
	hero3d.set_flash(_hurt_flash * 0.6)
	if _look:
		_look.set_flash(_hurt_flash)
	if _hero_dead > 0.0:
		_hero_dead -= delta
		return
	var any_target := battle._target != null and is_instance_valid(battle._target)
	if battle.hero_moving() or _debug_walk:
		# Crouched sneak; the clip covers about 0.32 m/s on this body.
		hero3d.play("cwalk", 0.25, clampf(walk_speed / 0.32, 0.5, 2.5))
	else:
		var crouch := (any_target or battle.hiding()) and not _debug_stand
		hero3d.play("crouch" if crouch else "idle", 0.3)
	# Standing up straight (idle), the shoulder is no longer ahead of the
	# body as in the kneeling lean, so a level gun ran back through the
	# chest and out of the back: carry it low-ready instead.
	# (only when not shooting: a raised gun is aimed from the shoulder)
	var standing := hero3d.anim != null and hero3d.anim.current_animation == "idle" \
		and battle.aim_subject == null and _time - _shot_at > 0.8
	_stand = move_toward(_stand, 1.0 if standing else 0.0, delta * 3.0)
	# Recoil: the rifle kicks back along its own axis on each shot.
	if _gun:
		if _gun_rest == Vector3.ZERO:
			_gun_rest = _gun.position
		var back := _gun.basis.z.normalized() * battle.hero.recoil * 0.06 / hero3d.model_scale
		_gun.position = _gun_rest + back


# --- Zombies -------------------------------------------------------------------

var _shade_mat: StandardMaterial3D
var _boss_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D


## Zombies are black silhouettes with glowing red eyes.
func _new_zombie(z: Zombie) -> Character3D:
	if _shade_mat == null:
		_shade_mat = StandardMaterial3D.new()
		_shade_mat.albedo_color = Color("141416")
		_shade_mat.roughness = 1.0
		_boss_mat = _shade_mat.duplicate()
		_boss_mat.albedo_color = Color("1e0c0d")
		_eye_mat = StandardMaterial3D.new()
		_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_eye_mat.albedo_color = Color("ff2a30")
	var height := ZOMBIE_HEIGHT
	if z.is_final:
		height *= 1.75
	elif z.is_boss and z.boss_kind == Balance.BOSS_TANK["name"]:
		height *= 1.45
	elif z.is_boss:
		height *= 1.3
	elif z.kind == "brute":
		height *= 1.35
	elif z.kind == "runner":
		height *= 0.9
	elif z.kind == "bloater":
		height *= 1.15
	elif KIND_LOOK.has(z.kind):
		height *= float(KIND_LOOK[z.kind]["h"])
	if z.elite != "":
		height *= 1.1
	var c := Character3D.new(ZOMBIE_SCENE, height)
	world.add_child(c)
	c.position = ground(z.position)
	c.rotation.y = 0.0
	if z.is_final:
		c.override_material(_final_mat())
		c.scale = Vector3(1.18, 1.0, 1.18)  # hulking
	elif z.elite != "" and not z.is_boss:
		c.override_material(_elite_mat())
	elif not _day:
		c.override_material(_boss_mat if z.is_boss else _kind_mat(z.kind))
	elif z.is_boss:
		c.tint(Color(0.8, 0.45, 0.42))
	elif z.kind in ["walker", "runner", "brute", ""]:
		c.tint(Color(0.62, 0.7, 0.58))
	elif z.kind in ["burner", "bloater", "shadow"]:
		c.override_material(_kind_mat(z.kind))
	if z.is_final:
		pass
	elif z.kind == "bloater":
		c.scale = Vector3(1.45, 1.0, 1.45)  # swollen
	elif KIND_LOOK.has(z.kind):
		var w := float(KIND_LOOK[z.kind]["w"])
		c.scale = Vector3(w, 1.0, w)
	var eye: Color = KIND_LOOK[z.kind]["eye"] if KIND_LOOK.has(z.kind) else _eye_mat.albedo_color
	if z.elite != "":
		eye = ELITE_GLOW
	_add_eyes(c, z.is_boss or z.kind == "brute" or z.kind == "bloater" or z.kind == "screamer" or z.elite != "", eye)
	_add_kind_parts(c, z)
	c.play("crawl" if z.kind == "crawler" else ("run" if _is_charger(z) else "walk"), 0.0)
	if c.anim:
		c.anim.seek(randf() * c.anim.current_animation_length, true)
	return c


var _kind_mats := {}


## Zone specials: burners glow like embers, bloaters are a sickly
## grey-green, shadows are pure black.
func _kind_mat(kind: String) -> Material:
	if not kind in ["burner", "bloater", "shadow", "screamer", "riot", "brood"]:
		return _shade_mat
	if not _kind_mats.has(kind):
		var m := _shade_mat.duplicate() as StandardMaterial3D
		match kind:
			"burner":
				m.albedo_color = Color("2a1208")
				m.emission_enabled = true
				m.emission = Color("ff5a10")
				m.emission_energy_multiplier = 0.28
			"bloater":
				m.albedo_color = Color("3c4636")
			"shadow":
				m.albedo_color = Color("050505")
			"screamer":
				m.albedo_color = Color("8a8c90")  # the one pale zombie
			"riot":
				m.albedo_color = Color("161a22")
			"brood":
				m.albedo_color = Color("1a1214")
		_kind_mats[kind] = m
	return _kind_mats[kind]


func _add_eyes(c: Character3D, big: bool, color := Color("ff2a30")) -> void:
	var head := c.bone_attachment("mixamorig_Head")
	if head == null:
		return
	var skel := head.get_parent() as Skeleton3D
	var rest := skel.get_bone_global_rest(skel.find_bone("mixamorig_Head"))
	var k := (c.height / 1.8) / c.model_scale
	var r := (0.03 if big else 0.024) * k
	var eyes: Array = []
	c.set_meta("eyes", eyes)
	for side in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 8
		sm.rings = 4
		e.mesh = sm
		e.material_override = _eye_mat if color == _eye_mat.albedo_color else _glow_mat(color)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.position = rest.basis.inverse() * (Vector3(side * 0.034, 0.085, 0.095) * k)
		head.add_child(e)
		eyes.append(e)


## Blood on the floor: an irregular splat thrown along dir (a death pool,
## or a small one behind a zombie that was hit). Lit by the room light and
## darkening as it dries, then fading out.
func _splatter(at: Vector3, big: bool, dir := Vector3.ZERO, size := 0.0) -> void:
	var tex := FxKit.splat(randi())
	var mat := FxKit.floor_mat(tex, not _day or night() or not FloorMap.WATER.is_empty())
	var sz := size if size > 0.0 else (randf_range(1.6, 2.0) if big else randf_range(1.0, 1.3))
	# Keep the splat on the open floor: over a wall line or door frame it
	# turned into a near-black block with straight edges.
	sz = minf(sz, _open_floor_size(at))
	if sz < 0.25:
		return
	var q := MeshInstance3D.new()
	q.mesh = FxKit.quad(sz)
	q.material_override = mat
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(q)
	_blood_y = fmod(_blood_y + 0.0004, 0.01)
	q.position = Vector3(at.x, 0.014 + _blood_y, at.z)
	var yaw := atan2(-dir.z, dir.x) if dir.length() > 0.01 else randf() * TAU
	# The splat's thrown drops point along +x in the texture.
	q.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	q.rotate_y(yaw)
	q.position += (dir.normalized() if dir.length() > 0.01 else Vector3.ZERO) * sz * 0.08
	_blood.append({"n": q, "m": mat, "t": 0.0})
	while _blood.size() > 40:
		(_blood.pop_front()["n"] as Node3D).queue_free()


var _blood_y := 0.0


## Largest splat (quad side, m) that stays off walls around at: the splat's
## blood reaches about 0.45 of the quad from its middle.
func _open_floor_size(at: Vector3) -> float:
	var a := to_floor(at)
	var mpp := absf(_px_m())
	if mpp <= 0.0:
		return 99.0
	var reach := 1.2 / mpp
	var near := reach
	for i in 12:
		var b := a + Vector2.from_angle(i * TAU / 12.0) * reach
		near = minf(near, a.distance_to(FloorMap.clip(a, b)))
	return near * mpp / 0.45


func _sync_blood(delta: float) -> void:
	for b in _blood.duplicate():
		b["t"] += delta
		var m := b["m"] as StandardMaterial3D
		# Fresh blood is wet and bright for a moment, then soaks in.
		var wet := clampf(1.0 - b["t"] / 1.5, 0.0, 1.0)
		m.roughness = lerpf(0.75, 0.25, wet)
		var a := 1.0
		if b["t"] > 14.0:
			a = clampf(1.0 - (b["t"] - 14.0) / 3.0, 0.0, 1.0)
		m.albedo_color = Color(lerpf(0.8, 1.0, wet), lerpf(0.8, 1.0, wet), lerpf(0.8, 1.0, wet), a)
		if b["t"] > 17.0:
			(b["n"] as Node3D).queue_free()
			_blood.erase(b)


var _sprays: Array[Dictionary] = []
var _mist_mat: StandardMaterial3D
var _drop_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D


## A bullet hit: red mist out of the body and a few drops thrown on through
## it, and now and then a small splat on the floor behind.
func _on_zombie_hit(z: Zombie, crit: bool, from: Vector2) -> void:
	var c: Character3D = _zombies.get(z.get_instance_id())
	if c == null or not is_instance_valid(c):
		return
	if _mist_mat == null:
		_mist_mat = FxKit.billboard_mat(FxKit.puff(), Color(0.6, 0.05, 0.05, 0.5), false)
		_drop_mat = FxKit.billboard_mat(FxKit.drop(), Color(0.45, 0.02, 0.03, 1.0), false)
	var dir := ground(z.position) - ground(from)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var at := c.global_position + Vector3(0, c.height * (0.55 if z.kind != "crawler" else 0.2), 0)
	# Mist comes out of the far side (exit wound), so it never sits on
	# the chest as a patch.
	_spawn_fx(at + dir * 0.3, _mist_mat, 0.26 if not crit else 0.4, 0.9, 0.18, Vector3(dir * 1.2), 0.0)
	for i in (7 if crit else 4):
		var v := dir * randf_range(1.6, 3.2) + Vector3(randf_range(-0.8, 0.8), randf_range(0.4, 1.8), randf_range(-0.8, 0.8))
		_spawn_fx(at + dir * 0.2, _drop_mat, randf_range(0.05, 0.09), 0.0, randf_range(0.4, 0.6), v, 9.8)
	if crit or randf() < 0.3:
		_splatter(c.position + dir * randf_range(0.3, 0.7), false, dir, randf_range(0.45, 0.75))


## One short-lived camera-facing quad: grows by grow over its life, fades,
## moves at v under gravity g.
func _spawn_fx(at: Vector3, mat: Material, size: float, grow: float, life: float, v: Vector3, g: float) -> void:
	var n := MeshInstance3D.new()
	n.mesh = FxKit.quad(1.0)
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.scale = Vector3.ONE * size
	world.add_child(n)
	n.global_position = at
	_sprays.append({"n": n, "t": 0.0, "life": life, "v": v, "g": g, "s": size, "grow": grow})
	while _sprays.size() > 60:
		(_sprays.pop_front()["n"] as Node3D).queue_free()


func _sync_sprays(delta: float) -> void:
	for f in _sprays.duplicate():
		f["t"] += delta
		var n: MeshInstance3D = f["n"]
		var k: float = f["t"] / f["life"]
		if k >= 1.0:
			n.queue_free()
			_sprays.erase(f)
			continue
		f["v"] += Vector3(0, -f["g"], 0) * delta
		n.position += f["v"] * delta
		n.scale = Vector3.ONE * f["s"] * (1.0 + f["grow"] * k)
		n.transparency = k * k


func _is_charger(z: Zombie) -> bool:
	return (z.is_boss and z.boss_kind != Balance.BOSS_TANK["name"]) or z.kind == "runner"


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
		# Hit flinch: the body snaps back a little and settles, without moving.
		c.rotation.x = -0.28 * z.flinch if z.alive else 0.0
		if z.alive:
			var hd := z.heading()
			if hd.length() > 1.0:
				c.rotation.y = lerp_angle(c.rotation.y, _heading(pos, ground(z.position + hd.normalized() * 40.0)), minf(delta * 6.0, 1.0))
			var mv := z.current_speed()
			var hidden := z.kind == "shadow" and z.position.distance_to(battle.hero.position) > Balance.SHADOW_REVEAL
			c.visible = not hidden
			for e in c.get_meta("eyes", []):
				(e as Node3D).visible = not z.lurking
			_sync_kind_parts(c, z, delta)
			if z.is_final and z.leap > 0.0:
				c.play("run", 0.06, 2.6)  # the charge
			elif z.is_final and z.cast > 0.0:
				if c.current != "scream":
					c.replay("scream", 0.1, 1.2)  # winding up
			elif z.leap > 0.0:
				var k := clampf(1.0 - z.leap / Balance.LEAP_TIME, 0.0, 1.0)
				c.position.y = sin(k * PI) * 0.7
				c.play("run", 0.08, 2.2)
			elif z.crouch > 0.0:
				c.play("crawl", 0.15, 0.08)  # crouched, about to spring
			elif z.kind == "crawler":
				c.play("crawl", 0.2, clampf(mv / 40.0, 0.3, 2.5) if mv > 0.01 else 0.3)
			elif z.kind == "spitter" and z.lean > 0.05:
				c.play("attack", 0.08, 2.0)
			elif z.scream > 0.0:
				c.play("scream", 0.15, 1.0)
			elif z.lurking:
				# Crouched low in its corner, eyes shut, barely moving.
				c.play("crawl", 0.3, 0.06)
			elif z.is_screaming():
				if c.current != "scream":
					c.replay("scream", 0.08, 1.9)
			elif z.is_at_cover():
				c.play("attack", 0.2, 1.5)
			elif mv <= 0.01:
				c.play("idle", 0.3, 1.0)
			else:
				var clip := "run" if _is_charger(z) or (z.is_alert() and mv > 45.0) else "walk"
				var ref: float = CLIP_SPEED[clip] * c.model_scale
				c.play(clip, 0.25, clampf(speed / ref, 0.4, 3.0) if speed > 0.01 else 1.0)
		elif z.hp <= 0.0:
			_zombies.erase(id)
			c.set_flash(0.0)
			_drop_parts(c)
			var prone := z.kind == "crawler"
			if prone:
				# Already on the floor: the standing death clips lifted it
				# up to fall again. It stops where it lies and rolls a
				# little onto its side.
				c.play("crawl", 0.1, 0.0)
			else:
				c.play("death" if randf() < 0.5 else "death2", 0.12, 1.3)
			_splatter(c.position, z.is_boss, c.position - hero3d.position)
			_dying.append({"c": c, "t": 0.0, "prone": prone, "roll": c.rotation.z})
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
		if d.get("prone", false):
			c.rotation.z = float(d["roll"]) + 0.35 * smoothstep(0.0, 0.35, d["t"])
		if d["t"] > CORPSE_TIME - 0.8:
			c.position.y -= delta * 1.2
		if d["t"] > CORPSE_TIME:
			c.queue_free()
			_dying.erase(d)


var _close_cam: Camera3D
var _posecheck := "posecheck" in OS.get_cmdline_user_args()
var _pc_t := 0.0


## Debug "-- posecheck": prints how the gun sits on the body, in metres on
## a 1.85 m person: butt to the right shoulder joint, the gun's clearance
## from the torso (an elliptic cylinder 0.32 x 0.22 m, hips to neck;
## negative = inside) and head (r 0.11), and each hand's distance from its
## grip. Read after the skeleton modifiers ran (ArmAim's pose is not kept).
func _pose_check() -> void:
	if _gun == null:
		return
	var skel := _gun.get_parent().get_parent() as Skeleton3D
	if not skel.skeleton_updated.is_connected(_pose_sample):
		skel.skeleton_updated.connect(_pose_sample.bind(skel))


var _pc_frames := {}
var _dbg_aim := Vector2.ZERO


func _pose_sample(skel: Skeleton3D) -> void:
	var fr := Engine.get_process_frames()
	_pc_frames[fr] = int(_pc_frames.get(fr, 0)) + 1
	if "posedebug" in OS.get_cmdline_user_args():
		var g := skel.global_transform
		var m0 := 1.85 / (hero3d.global_basis.get_scale().y * HERO_HEIGHT)
		var d := (g * skel.get_bone_global_pose(skel.find_bone("mixamorig_RightHand")).origin).distance_to(_right_grip.global_position) * m0
		if d > 0.1:
			var rs := g * skel.get_bone_global_pose(skel.find_bone("mixamorig_RightArm")).origin
			var re := g * skel.get_bone_global_pose(skel.find_bone("mixamorig_RightForeArm")).origin
			var rw := g * skel.get_bone_global_pose(skel.find_bone("mixamorig_RightHand")).origin
			print("  need %.2f arm %.2f butt-sh %.2f" % [rs.distance_to(_right_grip.global_position) * m0, (rs.distance_to(re) + re.distance_to(rw)) * m0, rs.distance_to(_gun.global_position) * m0])
			print("HANDOFF frame %d call %d t=%.2f d=%.2f anim %s yaw %.2f pitch %.2f stand %.2f" % [fr, _pc_frames[fr], _time, d, hero3d.anim.current_animation, _dbg_aim.x, _dbg_aim.y, _stand])
	if _time - _pc_t < 0.5 or _time < 1.0 or _gun_tip == null:
		return
	_pc_t = _time
	var gx := skel.global_transform
	var m := 1.85 / (hero3d.global_basis.get_scale().y * HERO_HEIGHT)
	var bone := func(n: String) -> Vector3: return gx * skel.get_bone_global_pose(skel.find_bone("mixamorig_" + n)).origin
	var hips: Vector3 = bone.call("Hips")
	var neck: Vector3 = bone.call("Neck")
	var head: Vector3 = bone.call("Head")
	var chest_b := (gx.basis * skel.get_bone_global_pose(skel.find_bone("mixamorig_Spine2")).basis).orthonormalized()
	var side := chest_b.x.normalized()
	# Gun as drawn for this pose (the bone attachment lags a frame).
	var sp := gx * skel.get_bone_global_pose(skel.find_bone("mixamorig_Spine2")) * _gun.transform
	var butt := sp * Vector3(0, 0, _gun_back)
	var tip := sp * _gun_tip.position
	var worst := 99.0
	var worst_head := 99.0
	var ax := neck - hips
	var up := ax.normalized()
	var fwd := up.cross(side).normalized()
	for i in 41:
		var p := butt.lerp(tip, i / 40.0)
		var t := (p - hips).dot(ax) / ax.length_squared()
		if t > 0.0 and t < 1.0:
			var off := p - (hips + ax * t)
			var x := off.dot(side) * m / 0.16
			var z := off.dot(fwd) * m / 0.11
			worst = minf(worst, (sqrt(x * x + z * z) - 1.0) * 0.11)
		worst_head = minf(worst_head, p.distance_to(head) * m - 0.11)
	var rh: Vector3 = bone.call("RightHand")
	var lh: Vector3 = bone.call("LeftHand")
	var rg := sp * _right_grip.position
	var lg := sp * _left_grip.position
	if "posedebug" in OS.get_cmdline_user_args():
		var ls: Vector3 = bone.call("LeftArm")
		var le: Vector3 = bone.call("LeftForeArm")
		print("LEFT reach need %.3f arm %.3f" % [ls.distance_to(_left_grip.global_position) * m, (ls.distance_to(le) + le.distance_to(lh)) * m])
	print("POSE %s %s g%d t=%.1f butt-shoulder %.3f torso_clear %.3f head_clear %.3f rhand %.3f lhand %.3f" % [
		hero3d.anim.current_animation, GameState.weapon, GameState.gun_grade(GameState.weapon), _time,
		butt.distance_to(bone.call("RightArm")) * m, worst, worst_head,
		rh.distance_to(rg) * m, lh.distance_to(Geometry3D.get_closest_point_to_segment(lh, rg, lg)) * m])


func _process(delta: float) -> void:
	_time += delta
	_sync_shields()
	camera.position = _cam_home + _gx * battle.scroll.x + _gy * battle.scroll.y
	if "overview" in OS.get_cmdline_user_args():
		_overview()
	if _close_cam and "profile" in OS.get_cmdline_user_args() and _gun:
		# Debug: from the survivor's right side at shoulder height.
		var o := _gun.global_position
		var fwd := Vector3(hero3d.global_basis.z.x, 0, hero3d.global_basis.z.z).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		_close_cam.look_at_from_position(o + right * 5.5 + fwd * 0.15 + Vector3(0, 0.5, 0), o + fwd * 0.15 + Vector3(0, -0.45, 0))
	elif _close_cam and "orbit" in OS.get_cmdline_user_args():
		# Debug: circle the survivor at chest height.
		var o := _gun.global_position if _gun else hero3d.global_position
		var a := hero3d.rotation.y + _time * 0.9
		_close_cam.look_at_from_position(o + Vector3(sin(a) * 6.5, 1.5, cos(a) * 6.5), o + Vector3(0, -0.3, 0))
	elif _close_cam and _gun:
		var c := _gun.global_position
		var yaw := hero3d.rotation.y
		_close_cam.look_at_from_position(c + Vector3(sin(yaw + 0.6), 0.9, cos(yaw + 0.6)) * 1.3, c)
	_sync_hero(delta)
	if _posecheck:
		_pose_check()
	_sync_zombies(delta)
	_sync_defenses(delta)
	_sync_rooms(delta)
	_sync_hazards()
	_sync_blood(delta)
	_sync_sprays(delta)
	_sync_acid()
	_sync_marks()
	_sync_drone_fx(delta)
	_sync_decoy()


# --- Zombie variety: looks --------------------------------------------------

## Per kind: height and width (x walker), eye colour. Light add-ons on
## bones (a few primitives each) + one shared material per kind, so a new
## kind costs no new skinned model on the phone.
const KIND_LOOK := {
	"crawler": {"h": 1.0, "w": 1.0, "eye": Color("ffb020")},
	"spitter": {"h": 1.0, "w": 0.95, "eye": Color("9cff3a")},
	"screamer": {"h": 1.12, "w": 0.8, "eye": Color("ffffff")},
	"riot": {"h": 1.08, "w": 1.1, "eye": Color("ff2a30")},
	"leaper": {"h": 0.95, "w": 0.9, "eye": Color("ffb020")},
	"brood": {"h": 1.2, "w": 1.3, "eye": Color("ff2a30")},
}
const ELITE_GLOW := Color("d070ff")
const ACID := Color("8cff20")

var _glow_mats := {}
var _part_mats := {}
var _elite_m: StandardMaterial3D


func _glow_mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _glow_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow_mats[key] = m
	return _glow_mats[key]


func _part_mat(key: String, albedo: Color, emit := Color.BLACK, energy := 0.0, rough := 1.0, metal := 0.0) -> StandardMaterial3D:
	if not _part_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = albedo
		m.roughness = rough
		m.metallic = metal
		if energy > 0.0:
			m.emission_enabled = true
			m.emission = emit
			m.emission_energy_multiplier = energy
		if albedo.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_part_mats[key] = m
	return _part_mats[key]


func _elite_mat() -> StandardMaterial3D:
	if _elite_m == null:
		_elite_m = _shade_mat.duplicate() as StandardMaterial3D
		_elite_m.albedo_color = Color("120d18")
		_elite_m.emission_enabled = true
		_elite_m.emission = Color("9a40ff")
		_elite_m.emission_energy_multiplier = 0.1
	return _elite_m


## A primitive on a bone, offset in metres of a 1.8 m body.
## A riot zombie's shield and stripe go when it dies: on the falling chest
## they read as a square stuck on the body, and lying flat on the floor
## they still read as a square.
func _drop_parts(c: Character3D) -> void:
	for p in c.get_meta("drop", []):
		if p and is_instance_valid(p):
			(p as Node3D).visible = false
	c.set_meta("drop", [])


func _bone_part(c: Character3D, bone: String, mesh: Mesh, mat: Material, off: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var b := c.bone_attachment(bone)
	if b == null:
		return null
	var skel := b.get_parent() as Skeleton3D
	var rest := skel.get_bone_global_rest(skel.find_bone(bone))
	var k := (c.height / 1.8) / c.model_scale
	var holder := Node3D.new()
	holder.basis = rest.basis.inverse()
	b.add_child(holder)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = off * k
	mi.rotation_degrees = rot
	mi.scale = scl * k
	holder.add_child(mi)
	return mi


## The riot shield is held up in front by the left hand. On the chest it
## followed the zombie's forward lean and lay almost flat at the waist.
## It hangs off the hand but keeps upright and faces where the body
## faces, so the arm swing moves it without tipping it over.
func _shield_part(c: Character3D, mesh: Mesh, mat: Material, up: float) -> MeshInstance3D:
	var mi := _bone_part(c, "mixamorig_LeftHand", mesh, mat, Vector3.ZERO)
	if mi == null:
		return null
	# Ids, not node references: the zombie and its parts are freed when
	# the corpse goes, and a stale reference must never be touched.
	_shields.append([mi.get_instance_id(), c.get_instance_id(), up])
	return mi


var _shields: Array = []


## Each frame: the shield's centre just ahead of the left hand, its face
## turned to the body's forward and standing upright. Hidden (dead) or
## freed shields drop out of the list.
func _sync_shields() -> void:
	var keep: Array = []
	for e in _shields:
		var mi := instance_from_id(e[0]) as MeshInstance3D
		var c := instance_from_id(e[1]) as Character3D
		if mi == null or c == null or not mi.visible or not mi.is_inside_tree():
			continue
		keep.append(e)
		var hand_node := mi.get_parent() as Node3D
		if hand_node == null:
			continue
		var f := c.global_basis.z
		var fwd := Vector3(f.x, 0, f.z)
		if fwd.length() < 0.01:
			continue
		fwd = fwd.normalized()
		var side := Vector3.UP.cross(fwd)
		var k := c.height / 1.8
		# Its size is read once: read back every frame through the zombie's
		# uneven body scale (1.1, 1, 1.1), the error grew each frame until
		# the shield was a line across the screen.
		if e.size() < 4:
			e.append(mi.global_basis.get_scale())
		var sc: Vector3 = e[3]
		if sc.x < 0.001:
			continue
		# Box thin along x: x = forward, y = up, z = across.
		mi.global_basis = Basis(fwd, Vector3.UP, -side).scaled(sc)
		mi.global_position = hand_node.global_position + (fwd * 0.06 - side * 0.12 + Vector3.UP * (float(e[2]) - 0.05)) * k
	_shields = keep


static var _meshes := {}


func _sphere_mesh(r: float) -> SphereMesh:
	var key := "s%.3f" % r
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = 10
		m.rings = 6
		_meshes[key] = m
	return _meshes[key]


func _box_mesh(sz: Vector3) -> BoxMesh:
	var key := "b%s" % sz
	if not _meshes.has(key):
		var m := BoxMesh.new()
		m.size = sz
		_meshes[key] = m
	return _meshes[key]


## A flat ring on the floor (scream wave, elite aura).
func _ring_mesh(r: float, w: float) -> TorusMesh:
	var key := "r%.2f%.2f" % [r, w]
	if not _meshes.has(key):
		var t := TorusMesh.new()
		t.inner_radius = r - w
		t.outer_radius = r
		t.rings = 24
		t.ring_segments = 4
		_meshes[key] = t
	return _meshes[key]


func _floor_ring(parent: Node3D, r: float, w: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh(r, w)
	mi.material_override = _glow_mat(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1, 0.05, 1)
	mi.position.y = 0.02
	parent.add_child(mi)
	return mi


## The final boss: dark crimson flesh with glowing veins, bone spikes
## down the back, tumours on the shoulders, one swollen club arm and a red
## ring on the floor (brighter when enraged). Primitives on bones only,
## so it costs about as much as one more zombie (phone first).
var _final_m: StandardMaterial3D
var _boss_cam: Camera3D


func _final_mat() -> StandardMaterial3D:
	if _final_m == null:
		_final_m = StandardMaterial3D.new()
		_final_m.albedo_color = Color("2a0b0e") if _day else Color("1e0709")
		_final_m.roughness = 0.75
		_final_m.emission_enabled = true
		_final_m.emission = Color("c0101a")
		_final_m.emission_energy_multiplier = 0.12
	return _final_m


func _add_final_parts(c: Character3D) -> void:
	var bone_m := _part_mat("fbone", Color("d8cfc0"), Color.BLACK, 0.0, 0.6)
	var tumor := _part_mat("ftumor", Color("6a1420"), Color("ff2a2a"), 0.18, 0.4)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.045
	cm.height = 0.26
	cm.radial_segments = 6
	for j in 5:
		var side := -1.0 if j % 2 == 0 else 1.0
		_bone_part(c, "mixamorig_Spine2" if j < 3 else "mixamorig_Spine", cm, bone_m,
			Vector3(side * 0.05, 0.18 - (j % 3) * 0.1, -0.14), Vector3(-125, side * 18.0, 0), Vector3(1.6, 1.6 + 0.3 * (j % 2), 1.6))
	_bone_part(c, "mixamorig_LeftShoulder", _sphere_mesh(0.11), tumor, Vector3(0.0, 0.08, -0.02), Vector3.ZERO, Vector3(1.1, 0.9, 1.0))
	_bone_part(c, "mixamorig_RightShoulder", _sphere_mesh(0.09), tumor, Vector3(0.0, 0.07, 0.0))
	_bone_part(c, "mixamorig_Spine2", _sphere_mesh(0.08), tumor, Vector3(0.1, 0.0, 0.1))
	# Swollen club arm with bone claws.
	_bone_part(c, "mixamorig_RightForeArm", _sphere_mesh(0.1), _final_mat(), Vector3(0, 0.14, 0), Vector3.ZERO, Vector3(1.0, 1.7, 1.0))
	_bone_part(c, "mixamorig_RightHand", _sphere_mesh(0.08), tumor, Vector3(0, 0.04, 0))
	for j in 3:
		_bone_part(c, "mixamorig_RightHand", cm, bone_m, Vector3((j - 1) * 0.04, 0.12, 0.02), Vector3(0, 0, (j - 1) * 14.0), Vector3(0.8, 0.9, 0.8))
	var ring := _floor_ring(c, 0.45 / c.scale.x, 0.035, Color(0.55, 0.05, 0.08, 0.5))
	c.set_meta("aura", ring)


func _add_kind_parts(c: Character3D, z: Zombie) -> void:
	if z.is_final:
		_add_final_parts(c)
		return
	match z.kind:
		"spitter":
			var sac := _part_mat("acid", Color("2e5a10"), ACID, 1.6)
			_bone_part(c, "mixamorig_Head", _sphere_mesh(0.07), sac, Vector3(0, -0.02, 0.07), Vector3.ZERO, Vector3(1.1, 0.9, 1.0))
			_bone_part(c, "mixamorig_Spine2", _sphere_mesh(0.06), sac, Vector3(0, 0.05, 0.1))
		"riot":
			_bone_part(c, "mixamorig_Head", _sphere_mesh(0.115), _part_mat("helm", Color("2b3646"), Color.BLACK, 0.0, 0.35, 0.4), Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(1, 0.85, 1.1))
			_bone_part(c, "mixamorig_Head", _box_mesh(Vector3(0.2, 0.1, 0.02)), _part_mat("visor", Color(0.43, 0.66, 1.0, 0.5), Color("6fa8ff"), 0.6), Vector3(0, 0.07, 0.11))
			# Shield and its stripe ride the chest; hidden on death (_drop_parts).
			c.set_meta("drop", [
				_shield_part(c, _box_mesh(Vector3(0.04, 0.7, 0.5)), _part_mat("shield", Color("1f2b3a"), Color.BLACK, 0.0, 0.4), 0.0),
				_shield_part(c, _box_mesh(Vector3(0.045, 0.06, 0.36)), _glow_mat(Color("ffe14a")), 0.2)])
		"leaper":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.035
			cm.height = 0.18
			cm.radial_segments = 6
			for j in 4:
				_bone_part(c, "mixamorig_Spine2", cm, _part_mat("spike", Color("c8c0b0")), Vector3(0, 0.16 - j * 0.08, -0.13), Vector3(-130, 0, 0), Vector3(2.2, 2.2, 2.2))
			# Red arrow on the floor while it crouches (where it will land).
			var ar := MeshInstance3D.new()
			var pr := PrismMesh.new()
			pr.size = Vector3(0.32, 0.8, 0.02)
			ar.mesh = pr
			ar.material_override = _glow_mat(Color(1, 0.45, 0.1, 0.6))
			ar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ar.visible = false
			world.add_child(ar)
			c.set_meta("arrow", ar)
			c.tree_exiting.connect(ar.queue_free)
		"brood":
			var sac := _part_mat("sac", Color("5a1a2a"), Color("ff4a7a"), 0.9)
			_bone_part(c, "mixamorig_Spine2", _sphere_mesh(0.13), sac, Vector3(0.06, 0.06, -0.14))
			_bone_part(c, "mixamorig_Spine2", _sphere_mesh(0.1), sac, Vector3(-0.1, -0.06, -0.13))
			_bone_part(c, "mixamorig_Spine2", _sphere_mesh(0.08), sac, Vector3(0.1, -0.12, -0.1))
		"screamer":
			var wave := _floor_ring(c, 0.5, 0.04, Color(1, 1, 1, 0.55))
			wave.visible = false
			c.set_meta("wave", wave)
	if z.elite != "":
		_floor_ring(c, 0.5 / c.scale.x, 0.07, Color(0.7, 0.3, 1.0, 0.7))
		_floor_ring(c, 0.38 / c.scale.x, 0.05, Color(0.7, 0.3, 1.0, 0.35))


func _sync_kind_parts(c: Character3D, z: Zombie, _delta: float) -> void:
	if c.has_meta("aura"):
		var ring: MeshInstance3D = c.get_meta("aura")
		if _boss_cam:
			_boss_cam.look_at_from_position(c.position + Vector3(2.6, 4.2, 3.8), c.position + Vector3(0, 0.7, 0))
		var rage := z.phase >= 3
		var pulse := 1.0 + (0.12 if rage else 0.05) * sin(Time.get_ticks_msec() * (0.012 if rage else 0.005))
		ring.scale = Vector3(pulse, 0.05, pulse)
		_final_mat().emission_energy_multiplier = (0.07 if rage else (0.04 if z.phase == 2 else 0.02)) * (0.8 + 0.4 * (pulse - 1.0) * 8.0)
	if c.has_meta("arrow"):
		var ar: MeshInstance3D = c.get_meta("arrow")
		ar.visible = z.crouch > 0.0
		if ar.visible:
			var to := ground(z.leap_to)
			var mid := c.position.lerp(to, 0.5)
			ar.position = Vector3(mid.x, 0.03, mid.z)
			var len := maxf(c.position.distance_to(to), 0.3)
			ar.scale = Vector3(1, len / 0.8, 1)
			ar.rotation = Vector3(-PI / 2.0, _heading(c.position, to) + PI, 0)
	if c.has_meta("wave"):
		var wave: MeshInstance3D = c.get_meta("wave")
		wave.visible = z.scream > 0.0
		if wave.visible:
			# Grows as the scream builds: kill it before it closes.
			var k := 1.0 - z.scream / Balance.SCREAM_WINDUP
			var r := (0.6 + 2.4 * fmod(k * 3.0, 1.0)) / c.scale.x
			wave.scale = Vector3(r / 0.5, 0.05, r / 0.5)


## Final-boss warning circles: an outer red ring and a red disc inside
## that grows to fill it as the hit gets close (one pair per circle).
var _decoy3d: Node3D
var _decoy_led: MeshInstance3D
var _decoy_light: OmniLight3D


## The noise decoy: a small hazard-striped beeper canister with a blinking
## red lamp and a stub antenna (the 2D body showed as a grey square).
func _sync_decoy() -> void:
	var d: Node2D = battle._decoy_node
	var on := d != null and is_instance_valid(d) and battle._decoy_left > 0.0
	if not on:
		if _decoy3d:
			_decoy3d.visible = false
		return
	if _decoy3d == null:
		_decoy3d = Node3D.new()
		var body := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.13
		cm.bottom_radius = 0.15
		cm.height = 0.26
		cm.radial_segments = 12
		cm.rings = 1
		body.mesh = cm
		body.material_override = _part_mat("decoy_body", Color("2b2d2a"), Color.BLACK, 0.0, 0.6, 0.3)
		body.position.y = 0.13
		_decoy3d.add_child(body)
		for y in [0.07, 0.17]:
			var band := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.142 if y > 0.1 else 0.152
			bm.bottom_radius = bm.top_radius
			bm.height = 0.04
			bm.radial_segments = 12
			bm.rings = 1
			band.mesh = bm
			band.material_override = _part_mat("decoy_band", Color("e8b417"), Color.BLACK, 0.0, 0.5)
			band.position.y = y
			_decoy3d.add_child(band)
		var cap := MeshInstance3D.new()
		var capm := CylinderMesh.new()
		capm.top_radius = 0.09
		capm.bottom_radius = 0.13
		capm.height = 0.05
		capm.radial_segments = 12
		capm.rings = 1
		cap.mesh = capm
		cap.material_override = _part_mat("decoy_cap", Color("4a4d48"), Color.BLACK, 0.0, 0.5, 0.4)
		cap.position.y = 0.285
		_decoy3d.add_child(cap)
		_decoy_led = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.065
		sm.height = 0.08
		sm.radial_segments = 10
		sm.rings = 4
		_decoy_led.mesh = sm
		_decoy_led.material_override = _glow_mat(Color(1.0, 0.16, 0.14))
		_decoy_led.position.y = 0.32
		_decoy3d.add_child(_decoy_led)
		var ant := MeshInstance3D.new()
		var am := CylinderMesh.new()
		am.top_radius = 0.008
		am.bottom_radius = 0.012
		am.height = 0.3
		am.radial_segments = 5
		am.rings = 1
		ant.mesh = am
		ant.material_override = _part_mat("decoy_cap", Color("4a4d48"))
		ant.position = Vector3(0.08, 0.42, 0.0)
		ant.rotation.z = -0.25
		_decoy3d.add_child(ant)
		for c in _decoy3d.get_children():
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if c == _decoy_led else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_decoy_light = OmniLight3D.new()
		_decoy_light.light_color = Color(1.0, 0.18, 0.12)
		_decoy_light.omni_range = 2.2
		_decoy_light.position.y = 0.5
		_decoy_light.shadow_enabled = false
		_decoy3d.add_child(_decoy_light)
		world.add_child(_decoy3d)
	_decoy3d.visible = true
	_decoy3d.position = ground(d.position)
	# Blink with the beep (the 2D rings go out every 0.4 s).
	var lit := fmod(_time, 0.4) < 0.2
	_decoy_led.visible = lit
	_decoy_light.light_energy = 2.2 if lit else 0.3
	_decoy3d.rotation.y = _time * 1.5


var _mark_nodes: Array[Node3D] = []


func _sync_marks() -> void:
	var circles: Array = []
	for m in battle.boss_marks:
		var k := clampf(1.0 - float(m["t"]) / float(m["total"]), 0.0, 1.0)
		for p in m["pts"]:
			circles.append([p, float(m["r"]), k, String(m["kind"])])
	while _mark_nodes.size() < circles.size():
		var n := Node3D.new()
		var ring := MeshInstance3D.new()
		ring.mesh = _ring_mesh(1.0, 0.08)
		ring.material_override = _glow_mat(Color(1.0, 0.15, 0.15, 0.9))
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.scale = Vector3(1, 0.05, 1)
		n.add_child(ring)
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.0
		cm.height = 0.004
		cm.radial_segments = 20
		cm.rings = 1
		disc.mesh = cm
		disc.material_override = _part_mat("markfill", Color(1.0, 0.1, 0.1, 0.32), Color(1.0, 0.1, 0.1), 0.5)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.name = "disc"
		n.add_child(disc)
		world.add_child(n)
		_mark_nodes.append(n)
	for i in _mark_nodes.size():
		var n := _mark_nodes[i]
		n.visible = i < circles.size()
		if not n.visible:
			continue
		var c: Array = circles[i]
		var r: float = c[1] * _px_m()
		n.position = ground(c[0]) + Vector3(0, 0.02, 0)
		n.scale = Vector3(r, 1, r)
		var disc := n.get_node("disc") as Node3D
		var f := maxf(c[2], 0.05)
		disc.scale = Vector3(f, 1, f)


var _acid_nodes: Array[MeshInstance3D] = []
var _spit_nodes: Array[MeshInstance3D] = []


## Acid puddles (green discs) and blobs in flight.
func _sync_acid() -> void:
	var pools: Array[Dictionary] = battle.acid_pools
	while _acid_nodes.size() < pools.size():
		var d := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var r := Balance.ACID_RADIUS * _px_m()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = 0.004
		cm.radial_segments = 16
		cm.rings = 1
		d.mesh = cm
		d.material_override = _part_mat("pool", Color(0.35, 0.75, 0.1, 0.38), ACID, 0.22)
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(d)
		_acid_nodes.append(d)
	for i in _acid_nodes.size():
		var d := _acid_nodes[i]
		d.visible = i < pools.size()
		if d.visible:
			var a: Dictionary = pools[i]
			d.position = ground(a["at"]) + Vector3(0, 0.015, 0)
			var k := clampf(float(a["t"]) / 0.4, 0.0, 1.0)  # shrinks away at the end
			d.scale = Vector3(k, 1, k)
	var spits: Array[Dictionary] = battle.spits
	while _spit_nodes.size() < spits.size():
		var b := MeshInstance3D.new()
		b.mesh = _sphere_mesh(0.07)
		b.material_override = _glow_mat(ACID)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(b)
		_spit_nodes.append(b)
	for i in _spit_nodes.size():
		var b := _spit_nodes[i]
		b.visible = i < spits.size()
		if b.visible:
			var sp: Dictionary = spits[i]
			var t := float(sp["t"])
			b.position = ground(sp["from"]).lerp(ground(sp["to"]), t) + Vector3(0, 0.6 + sin(t * PI) * 0.8 - t * 0.55, 0)


## Debug "-- overview": the whole floor in one shot, saved to
## /tmp/overview.png after a moment.
var _ov_frames := 0
## Debug "-- alllit": every room lit as if cleared, in the dark look.
var _all_lit := "alllit" in OS.get_cmdline_user_args()


func _overview() -> void:
	var sz := FloorMap.SIZE
	var c := sz / 2.0
	var zoom := maxf(sz.y / Battle.AREA_BOTTOM, sz.x / 720.0) * 1.04
	# "-- overview focus fx fy z": a part of the floor (fractions of its size) at scale z.
	var args := OS.get_cmdline_user_args()
	if "focus" in args:
		var i := args.find("focus")
		c = sz * Vector2(float(args[i + 1]), float(args[i + 2]))
		zoom = float(args[i + 3])
	camera.position = _cam_home + _gx * (c.x - 360.0) + _gy * (c.y - Battle.AREA_BOTTOM / 2.0)
	camera.size = 8.6 * Battle.AREA_BOTTOM / 720.0 * zoom
	_ov_frames += 1
	if _ov_frames == 40:
		var path := "/tmp/overview.png"
		for a in args:
			if a.begins_with("ovout="):
				path = a.substr(6)
		viewport.get_texture().get_image().save_png(path)


# --- Daylight look (default; "-- night" for the old dark look) --------------------------------------------------

## Floors in natural colours (the textures are grey, these tint them).
const DAY_FLOORS := {
	"wood": Color(0.72, 0.58, 0.44), "tile": Color(0.8, 0.78, 0.72),
	"check": Color(0.74, 0.72, 0.66), "concrete": Color(0.82, 0.79, 0.73),
	"paving": Color(0.84, 0.78, 0.7), "asphalt": Color(0.7, 0.7, 0.7), "dirt": Color(0.8, 0.66, 0.5),
}
const DAY_LOOKS := {
	"": Color(0.62, 0.52, 0.4), "rug": Color(0.55, 0.36, 0.3),
	"rubble": Color(0.66, 0.62, 0.55), "container": Color(0.36, 0.48, 0.56), "pallet": Color(0.72, 0.58, 0.4),
	"sofa": Color(0.42, 0.46, 0.38), "counter": Color(0.7, 0.68, 0.64), "gurney": Color(0.9, 0.9, 0.88),
	"curtain": Color(0.6, 0.76, 0.74), "locker": Color(0.44, 0.52, 0.5), "desk": Color(0.66, 0.52, 0.36),
	"chair": Color(0.3, 0.3, 0.32), "table": Color(0.68, 0.52, 0.36), "partition": Color(0.5, 0.52, 0.54),
	"fixture": Color(0.95, 0.95, 0.93), "screen": Color(0.16, 0.16, 0.18), "plant": Color(0.42, 0.56, 0.34),
	"fridge": Color(0.9, 0.9, 0.88), "round": Color(0.66, 0.52, 0.36), "machine": Color(0.46, 0.5, 0.52),
	"bed": Color(0.92, 0.9, 0.86), "shelf": Color(0.5, 0.42, 0.34), "tank": Color(0.5, 0.56, 0.58),
	"box": Color(0.74, 0.6, 0.42), "bench": Color(0.6, 0.48, 0.36),
	"stairs+": Color(0.7, 0.68, 0.64), "stairs-": Color(0.7, 0.68, 0.64), "lift": Color(0.66, 0.68, 0.7),
	"car": Color(0.62, 0.22, 0.2), "car_top": Color(0.2, 0.22, 0.26),
	"car0": Color(0.84, 0.83, 0.8), "car1": Color(0.56, 0.59, 0.62), "car2": Color(0.24, 0.3, 0.4), "car3": Color(0.48, 0.2, 0.2),
	"steps": Color(0.8, 0.77, 0.71), "cheek": Color(0.66, 0.62, 0.56), "tree": Color(0.62, 0.58, 0.52),
	"fountain": Color(0.72, 0.68, 0.62), "water_f": Color(0.34, 0.46, 0.5), "goal": Color(0.95, 0.95, 0.93),
	"hoop": Color(0.5, 0.52, 0.55), "ambulance": Color(0.93, 0.93, 0.9), "amb_bar": Color(0.86, 0.5, 0.2),
	"seat": Color(0.24, 0.42, 0.6), "bunk": Color(0.44, 0.5, 0.42), "gate": Color(0.3, 0.34, 0.38),
	"belt": Color(0.2, 0.21, 0.22), "goods": Color(0.74, 0.5, 0.3), "picture": Color(0.5, 0.3, 0.16),
	"plinth": Color(0.86, 0.84, 0.8), "statue": Color(0.5, 0.42, 0.28), "case": Color(0.56, 0.68, 0.72),
	"pool": Color(0.88, 0.88, 0.84), "pool_w": Color(0.3, 0.56, 0.62), "cine": Color(0.9, 0.9, 0.92),
	"cineseat": Color(0.52, 0.12, 0.14), "game": Color(0.3, 0.24, 0.5), "rack": Color(0.76, 0.42, 0.16),
	"crate": Color(0.56, 0.44, 0.28),
}
## Unsearched rooms sit in shade; a cleared room opens up to the light.
const DAY_SHADE := Color(0.5, 0.52, 0.6)


func _warm(c: Color) -> Color:
	return Color(c.r * 1.08, c.g * 0.98, c.b * 0.86, c.a)


func _sync_rooms_day(delta: float) -> void:
	for i in _rooms.size():
		var r := _rooms[i]
		var on: bool = _all_lit or i == FloorMap.START or battle.room_cleared(i) or i in FloorMap.OUTDOOR
		var lv: float = move_toward(r["level"], 1.0 if on else 0.0, delta * 0.8)
		if lv == r["level"] and r.has("day_set"):
			continue
		r["level"] = lv
		r["day_set"] = true
		var k := DAY_SHADE.lerp(Color.WHITE, lv)
		for m in r["mats"]:
			var sm := m as StandardMaterial3D
			var base: Color = sm.get_meta("base", Color.WHITE)
			sm.albedo_color = Color(base.r * k.r, base.g * k.g, base.b * k.b, sm.albedo_color.a)
			sm.emission_energy_multiplier = 0.0


var _dust: CPUParticles3D


## The light over this floor: noon, morning, sunset or cloud above ground,
## lamps below it. The wall shadows and the fill change with it.
func _apply_light() -> void:
	if _sun == null:
		return
	var l: Array = MapLook.LIGHT.get(FloorMap.LIGHT, MapLook.LIGHT["noon"])
	_sun.light_color = l[0]
	_sun.light_energy = l[1]
	_sun.rotation = Vector3(deg_to_rad(l[2]), deg_to_rad(l[3]), 0.0)
	_env.ambient_light_color = l[4]
	_env.ambient_light_energy = l[5]
	_env.background_color = MapLook.site_color().darkened(0.4)


## Ground around the building (dirt and weeds) and dust drifting in the sun.
func _build_day_extras() -> void:
	var dirt := StandardMaterial3D.new()
	dirt.albedo_texture = _floor_texture("concrete")
	dirt.albedo_color = MapLook.site_color()
	dirt.roughness = 1.0
	_floor_quad(Rect2(-1400, -1400, FloorMap.SIZE.x + 2800, FloorMap.SIZE.y + 2800), dirt, 2.4, _floor_root).position.y = -0.02
	# Grime over every floor: dark blotches so nothing reads clean.
	var gn := FastNoiseLite.new()
	gn.frequency = 0.012
	gn.fractal_octaves = 4
	var gt := NoiseTexture2D.new()
	gt.width = 256
	gt.height = 256
	gt.seamless = true
	gt.noise = gn
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.75))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	ramp.set_offset(1, 0.6)
	gt.color_ramp = ramp
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = gt
	gm.albedo_color = Color(0.22, 0.17, 0.11, 0.8)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 1.0
	var gq := _floor_quad(Rect2(Vector2.ZERO, FloorMap.SIZE), gm, 7.0, _floor_root)
	gq.position.y = 0.012
	gq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# One dust cloud follows the camera for good (it used to be added again
	# on every floor, piling up over a long run).
	if _dust:
		_dust.visible = FloorMap.FRONT != "under"
		return
	var dust := CPUParticles3D.new()
	_dust = dust
	dust.visible = FloorMap.FRONT != "under"
	dust.amount = 70
	dust.lifetime = 7.0
	dust.preprocess = 7.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(5.0, 9.0, 1.2)
	dust.direction = Vector3(0.4, 0.1, 0.2)
	dust.spread = 60.0
	dust.initial_velocity_min = 0.05
	dust.initial_velocity_max = 0.18
	dust.gravity = Vector3.ZERO
	dust.scale_amount_min = 0.6
	dust.scale_amount_max = 1.4
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_texture = _radial_texture()
	dm.albedo_color = Color(1.0, 0.92, 0.75, 0.55)
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.billboard_keep_scale = true
	q.material = dm
	dust.mesh = q
	dust.position = Vector3(0, 0, -13.0)
	camera.add_child(dust)

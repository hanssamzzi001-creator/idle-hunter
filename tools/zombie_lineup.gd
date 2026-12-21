extends SceneTree
## Mockup: zombie kinds side by side, same Mixamo model with cheap
## add-ons (primitive meshes on bones, one material per kind).
## Run: godot --path . -s res://tools/zombie_lineup.gd -- [close|top] out.png

const ZOMBIE := preload("res://assets/models/zombie.glb")
const FONT := preload("res://assets/fonts/NotoSansKR-Medium.ttf")
const H := 1.06

var mode := "close"
var out := "/tmp/lineup.png"
var frame := 0
var tile := -1
var vp: SubViewport
var cam_ref: Camera3D
var labels: Array = []
var root3: Node3D
var chars: Array = []

# name, label, height mult, width mult, clip, clip time, eye color, body color, emission
var KINDS := [
	["walker", "워커", 1.0, 1.0, "walk", 0.3],
	["runner", "러너", 0.9, 0.85, "run", 0.2],
	["brute", "브루트", 1.35, 1.25, "walk", 0.6],
	["crawler", "크롤러 NEW", 1.0, 1.0, "crawl", 0.4],
	["spitter", "스피터 NEW", 1.0, 0.95, "scream", 0.9],
	["screamer", "비명꾼 NEW", 1.12, 0.8, "scream", 1.2],
	["riot", "방패 기동대 NEW", 1.08, 1.1, "walk", 0.1],
	["leaper", "점퍼 NEW", 0.95, 0.9, "run", 0.25],
	["brood", "번식체 NEW", 1.2, 1.3, "walk", 0.8],
	["elite", "변이 엘리트 NEW", 1.12, 1.05, "walk", 0.5],
	["final", "감염 군주 NEW", 1.0, 1.15, "walk", 0.5],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		mode = args[0]
	if args.size() > 1:
		out = args[1]
	if args.size() > 2:
		tile = int(args[2])
	vp = SubViewport.new()
	vp.transparent_bg = mode == "codex"
	vp.size = Vector2i(480, 512) if mode == "codex" else Vector2i(420, 520) if tile >= 0 else Vector2i(1600, 1000) if mode == "close" else Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	root3 = Node3D.new()
	vp.add_child(root3)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("050506")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b8c0d0")
	env.ambient_light_energy = 0.06 if mode == "close" else 0.025
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root3.add_child(we)

	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mesh.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("6c6a66")
	fm.roughness = 0.95
	floor_mesh.material_override = fm
	if mode != "codex":
		root3.add_child(floor_mesh)
	else:
		env.background_mode = Environment.BG_CLEAR_COLOR

	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.current = true
	if mode == "codex":
		cam.fov = 30.0
		cam.look_at_from_position(Vector3(0, 1.0, 3.4), Vector3(0, 0.5, 0))
	elif mode == "close":
		cam.fov = 21.0
		cam.look_at_from_position(Vector3(0, 7.2, 10.5), Vector3(0, 0.2, 0.2))
		if tile >= 0:
			cam.fov = 30.0
			cam.look_at_from_position(Vector3(0, 2.3, 3.9), Vector3(0, 0.5, 0.15))
		cam_ref = cam
	else:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 8.6 * 1280.0 / 720.0
		cam.near = 1.0
		cam.far = 60.0
		cam.look_at_from_position(Vector3(0, 14.2, 4.3), Vector3.ZERO)
		cam_ref = cam

	# Flashlight-ish key light + cool rim from behind.
	var key := SpotLight3D.new()
	root3.add_child(key)
	key.light_color = Color("fff1d8")
	key.light_energy = 6.0 if mode == "close" else 9.0
	key.spot_range = 30.0
	key.spot_angle = 45.0 if mode == "close" else 55.0
	key.shadow_enabled = true
	if mode != "top":
		key.look_at_from_position(Vector3(0, 7, 7), Vector3(0, 0, 0.5))
	else:
		key.look_at_from_position(Vector3(0, 11, 2.0), Vector3(0, 0, -0.6))
	var rim := DirectionalLight3D.new()
	root3.add_child(rim)
	rim.light_color = Color("8fa6d8")
	rim.light_energy = 0.5
	rim.rotation_degrees = Vector3(-35, 160, 0)
	if mode == "codex":
		rim.light_color = Color("ff2030")
		rim.light_energy = 2.2
		rim.rotation_degrees = Vector3(-20, 210, 0)
		key.light_energy = 2.5

	for i in KINDS.size():
		if tile >= 0 and i != tile:
			continue
		var k: Array = KINDS[i]
		var pos: Vector3
		if tile >= 0:
			pos = Vector3.ZERO
		elif mode == "close":
			var row := i / 5
			var col := i % 5
			pos = Vector3((col - 2) * 1.6, 0, -1.3 + row * 2.5)
		else:
			var row := i / 3
			var col := i % 3
			pos = Vector3((col - 1) * 2.5, 0, -4.2 + row * 2.6)
			if i == 9:
				pos = Vector3(0, 0, -4.2 + 3 * 2.6)
		_make(k, pos)


func _mat(c: Color, emis := Color.BLACK, e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	if e > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = e
	return m


func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


func _att(c: Character3D, bone: String, mesh: Mesh, mat: Material, off: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var b := c.bone_attachment(bone)
	if b == null:
		push_error("no bone " + bone)
		return null
	var skel := b.get_parent() as Skeleton3D
	var rest := skel.get_bone_global_rest(skel.find_bone(bone))
	var k := (c.height / 1.8) / c.model_scale
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	var holder := Node3D.new()
	holder.basis = rest.basis.inverse()
	b.add_child(holder)
	holder.add_child(mi)
	mi.position = off * k
	mi.rotation_degrees = rot
	mi.scale = scl * k
	return mi


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = 10
	s.rings = 6
	return s


func _box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


func _eyes(c: Character3D, col: Color, big := false) -> void:
	for side in [-1.0, 1.0]:
		_att(c, "mixamorig_Head", _sphere(0.03 if big else 0.024), _glow(col), Vector3(side * 0.034, 0.085, 0.095))


func _ring(pos: Vector3, r: float, col: Color, w := 0.06) -> void:
	if mode == "codex" and not (col.r > 0.6 and col.g < 0.4):
		return
	var t := TorusMesh.new()
	t.inner_radius = r - w
	t.outer_radius = r
	t.rings = 24
	t.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = t
	var m := _glow(col)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.scale = Vector3(1, 0.05, 1)
	mi.position = pos + Vector3(0, 0.02, 0)
	root3.add_child(mi)


func _make(k: Array, pos: Vector3) -> void:
	var id: String = k[0]
	var c := Character3D.new(ZOMBIE, H * float(k[2]))
	root3.add_child(c)
	c.position = pos
	c.rotation.y = deg_to_rad(18.0 if mode != "top" else 180.0 + 20.0)
	c.scale = Vector3(float(k[3]), 1, float(k[3]))
	if tile >= 0 and id in ["leaper", "brood", "final"]:
		c.rotation.y = deg_to_rad(125.0)
	var body := _mat(Color("141416"))
	var red := Color("ff2a30")
	match id:
		"runner":
			_eyes(c, red)
		"walker":
			_eyes(c, red)
		"brute":
			body = _mat(Color("1d1512"))
			_eyes(c, red, true)
			# shoulder slabs
			_att(c, "mixamorig_Spine2", _box(Vector3(0.42, 0.1, 0.2)), _mat(Color("2a2420")), Vector3(0, 0.12, -0.02))
		"crawler":
			_eyes(c, Color("ffb020"))
			body = _mat(Color("101012"))
		"spitter":
			_eyes(c, Color("9cff3a"))
			# glowing acid throat sac + drool
			_att(c, "mixamorig_Head", _sphere(0.07), _mat(Color("2e5a10"), Color("8cff20"), 1.6), Vector3(0, -0.02, 0.07), Vector3.ZERO, Vector3(1.1, 0.9, 1.0))
			_att(c, "mixamorig_Spine2", _sphere(0.06), _mat(Color("2e5a10"), Color("8cff20"), 1.0), Vector3(0.0, 0.05, 0.1))
			_ring(pos + Vector3(0.0, 0, 0.55), 0.32, Color(0.55, 1.0, 0.2, 0.55), 0.12)
		"screamer":
			body = _mat(Color("8a8c90"))
			_eyes(c, Color("ffffff"), true)
			_ring(pos, 0.5, Color(1, 1, 1, 0.55), 0.04)
			_ring(pos, 0.72, Color(1, 1, 1, 0.3), 0.04)
		"riot":
			body = _mat(Color("161a22"))
			_eyes(c, red)
			var helm := _mat(Color("2b3646"))
			helm.roughness = 0.35
			helm.metallic = 0.4
			_att(c, "mixamorig_Head", _sphere(0.115), helm, Vector3(0, 0.1, 0.0), Vector3.ZERO, Vector3(1, 0.85, 1.1))
			var visor := _mat(Color("6fa8ff"), Color("6fa8ff"), 0.6)
			visor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			visor.albedo_color.a = 0.5
			_att(c, "mixamorig_Head", _box(Vector3(0.2, 0.1, 0.02)), visor, Vector3(0, 0.07, 0.11))
			var sh := _mat(Color("1f2b3a"))
			sh.roughness = 0.4
			_att(c, "mixamorig_Spine2", _box(Vector3(0.5, 0.7, 0.04)), sh, Vector3(0.0, -0.15, 0.3))
			_att(c, "mixamorig_Spine2", _box(Vector3(0.36, 0.06, 0.045)), _glow(Color("ffe14a")), Vector3(0.0, 0.08, 0.32))
		"leaper":
			_eyes(c, Color("ffb020"))
			body = _mat(Color("121214"))
			var bone_m := _mat(Color("c8c0b0"))
			for j in 4:
				var cm := CylinderMesh.new()
				cm.top_radius = 0.0
				cm.bottom_radius = 0.035
				cm.height = 0.18
				cm.radial_segments = 6
				_att(c, "mixamorig_Spine2", cm, bone_m, Vector3(0, 0.16 - j * 0.08, -0.13), Vector3(-130, 0, 0), Vector3(2.2, 2.2, 2.2))
			# leap arrow telegraph on the floor
			var ar := MeshInstance3D.new()
			var pr := PrismMesh.new()
			pr.size = Vector3(0.35, 0.8, 0.02)
			ar.mesh = pr
			var am := _glow(Color(1, 0.2, 0.15, 0.45))
			am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ar.material_override = am
			var fa := rad_to_deg(c.rotation.y)
			ar.rotation_degrees = Vector3(-90, fa, 0)
			ar.position = pos + Vector3(0.0, 0.03, 0.0) + Vector3(sin(c.rotation.y), 0, cos(c.rotation.y)) * 0.55
			if mode != "codex":
				root3.add_child(ar)
		"brood":
			_eyes(c, red)
			body = _mat(Color("1a1214"))
			var sac := _mat(Color("5a1a2a"), Color("ff4a7a"), 0.9)
			_att(c, "mixamorig_Spine2", _sphere(0.13), sac, Vector3(0.06, 0.06, -0.14))
			_att(c, "mixamorig_Spine2", _sphere(0.1), sac, Vector3(-0.1, -0.06, -0.13))
			_att(c, "mixamorig_Spine2", _sphere(0.08), sac, Vector3(0.1, -0.12, -0.1))
		"final":
			# Same add-ons as BattleView3D._add_final_parts (codex card).
			_eyes(c, red, true)
			body = _mat(Color("2a0b0e"), Color("c0101a"), 0.04)
			body.roughness = 0.75
			var bone_m := _mat(Color("d8cfc0"))
			bone_m.roughness = 0.6
			var tumor := _mat(Color("6a1420"), Color("ff2a2a"), 0.18)
			tumor.roughness = 0.4
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.045
			cm.height = 0.26
			cm.radial_segments = 6
			for j in 5:
				var side := -1.0 if j % 2 == 0 else 1.0
				_att(c, "mixamorig_Spine2" if j < 3 else "mixamorig_Spine", cm, bone_m,
					Vector3(side * 0.05, 0.18 - (j % 3) * 0.1, -0.14), Vector3(-125, side * 18.0, 0), Vector3(1.6, 1.6 + 0.3 * (j % 2), 1.6))
			_att(c, "mixamorig_LeftShoulder", _sphere(0.11), tumor, Vector3(0.0, 0.08, -0.02), Vector3.ZERO, Vector3(1.1, 0.9, 1.0))
			_att(c, "mixamorig_RightShoulder", _sphere(0.09), tumor, Vector3(0.0, 0.07, 0.0))
			_att(c, "mixamorig_Spine2", _sphere(0.08), tumor, Vector3(0.1, 0.0, 0.1))
			_att(c, "mixamorig_RightForeArm", _sphere(0.1), body, Vector3(0, 0.14, 0), Vector3.ZERO, Vector3(1.0, 1.7, 1.0))
			_att(c, "mixamorig_RightHand", _sphere(0.08), tumor, Vector3(0, 0.04, 0))
			for j in 3:
				_att(c, "mixamorig_RightHand", cm, bone_m, Vector3((j - 1) * 0.04, 0.12, 0.02), Vector3(0, 0, (j - 1) * 14.0), Vector3(0.8, 0.9, 0.8))
		"elite":
			_eyes(c, Color("d070ff"), true)
			body = _mat(Color("120d18"), Color("9a40ff"), 0.1)
			_ring(pos, 0.55, Color(0.7, 0.3, 1.0, 0.7), 0.07)
			_ring(pos, 0.42, Color(0.7, 0.3, 1.0, 0.35), 0.05)
	c.override_material(body)
	c.play(k[4], 0.0, 0.0)
	if c.anim:
		c.anim.seek(float(k[5]), true)
	labels.append([k[1], pos])


func _process(_d: float) -> bool:
	frame += 1
	if frame == 2 and tile < 0:
		var cl := CanvasLayer.new()
		vp.add_child(cl)
		for e in labels:
			var t: String = e[0]
			var isnew := t.ends_with("NEW")
			var lb := Label.new()
			lb.text = t.replace(" NEW", "") + ("  ★신규" if isnew else "")
			lb.add_theme_font_override("font", FONT)
			lb.add_theme_font_size_override("font_size", 26 if mode == "close" else 20)
			lb.add_theme_constant_override("outline_size", 8)
			lb.add_theme_color_override("font_outline_color", Color.BLACK)
			lb.add_theme_color_override("font_color", Color("ffd84a") if isnew else Color("eeeeee"))
			lb.size = Vector2(260, 40)
			lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lb.position = cam_ref.unproject_position(e[1] + Vector3(0, 0, 0.85)) - Vector2(130, 0)
			cl.add_child(lb)
	if frame == 12:
		var img := vp.get_texture().get_image()
		img.save_png(out)
		return true
	return false

class_name GunKit
extends RefCounted
## Rifle designs by grade: each grade has its own build, not just a new
## paint. Real CC0 models (assets/models/guns, tools/pack_guns.gd) carry
## the base; low-poly parts (optics, grips, suppressors, bipods, drum,
## hulls) change the silhouette so a higher grade reads at a glance:
##   F scrap AK (rust, taped)       E standard AK (wood)
##   D upgraded AK (polymer, dot)   C service M4 (iron sights)
##   B tactical M4 (holo, grip)     A elite M4 (scope, suppressor)
##   S marksman (long barrel, drum, bipod, big scope)
##   SS bullpup combat shell (angular hull, integrated optic)
##   SSS rail prototype (twin rails, coils, skeleton stock)
## Meters on a full-size gun, barrel along -Z. build() returns the root;
## its "muzzle" meta is the muzzle z.

const PAINT := preload("res://assets/shaders/gun_paint.gdshader")

## Finish per grade: [mode, colours, scale, rough, metal]
const FINISH := [
	[1, [], 0.0, 0.9, 0.3],
	[0, [], 0.0, 0.7, 0.3],
	[3, ["2a2b2e"], 0.0, 0.7, 0.2],
	[3, ["4b5232"], 0.0, 0.75, 0.1],
	[4, ["b49a72", "8a6f4b", "5d6b45", "4a3a28"], 8.0, 0.8, 0.0],
	[5, ["a48a64", "1d1e21"], 0.0, 0.6, 0.2],
	[8, ["b0141f", "141518", "26282d"], 8.0, 0.2, 0.0],
	[9, ["3a3d44", "6b6f78", "3e1f10", "7a4524"], 6.0, 0.3, 0.5],
	[10, ["0c0c0f", "c49a45"], 10.0, 0.2, 0.5],
]


static func _mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _add(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(parent, b, m, pos, rot)


## Cylinder along Z (the barrel axis).
static func tube(parent: Node3D, r_back: float, r_front: float, length: float, m: Material, z_back: float, y: float, x := 0.0, seg := 10) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r_back
	c.top_radius = r_front
	c.height = length
	c.radial_segments = seg
	c.rings = 1
	# Cylinder runs along Y; turn it so +Y points to -Z (forward).
	return _add(parent, c, m, Vector3(x, y, z_back - length / 2.0), Vector3(-PI / 2, 0, 0))


## A side profile (z, y points, any order around) extruded across X.
static func slab(parent: Node3D, profile: PackedVector2Array, width: float, m: Material, x := 0.0) -> MeshInstance3D:
	var idx := Geometry2D.triangulate_polygon(profile)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)  # flat faces: crisp machined edges
	var hw := width / 2.0
	var n := profile.size()
	for side in [-1.0, 1.0]:
		for i in range(0, idx.size(), 3):
			var tri := [idx[i], idx[i + 1], idx[i + 2]]
			if side < 0:
				tri.reverse()
			for k in tri:
				var p := profile[k]
				st.add_vertex(Vector3(x + hw * side, p.y, p.x))
	for i in n:
		var a := profile[i]
		var b := profile[(i + 1) % n]
		var q := [Vector3(x - hw, a.y, a.x), Vector3(x + hw, a.y, a.x), Vector3(x + hw, b.y, b.x), Vector3(x - hw, b.y, b.x)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	st.generate_normals()
	var mesh := st.commit()
	var mi := _add(parent, mesh, m)
	if m is BaseMaterial3D:
		(m as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	return mi


## The grade's finish as a material. Parts built here have no texture, so
## they get a flat mid grey that keeps the shader's shading neutral.
static func paint(grade: int, tex: Texture2D = null, zcut := 0.12, ycut := -0.06) -> ShaderMaterial:
	if tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
		img.fill(Color(0.32, 0.32, 0.32))
		tex = ImageTexture.create_from_image(img)
	var f: Array = FINISH[grade]
	var m := ShaderMaterial.new()
	m.shader = PAINT
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("mode", f[0])
	var cs: Array = f[1]
	for k in cs.size():
		m.set_shader_parameter("c%d" % (k + 1), Color(cs[k]))
	if f[2] > 0.0:
		m.set_shader_parameter("scale", f[2])
	m.set_shader_parameter("rough", f[3])
	m.set_shader_parameter("metal", f[4])
	m.set_shader_parameter("zcut", zcut)
	m.set_shader_parameter("ycut", ycut)
	return m


static func _base(root: Node3D, model: String, grade: int) -> MeshInstance3D:
	var mesh := load("res://assets/models/guns/%s.res" % model) as Mesh
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# Some source models sit off the centre line (the Luger by 2.7 cm):
	# centre them on x so parts on the bore line meet the barrel.
	var bb := mesh.get_aabb()
	mi.position.x = -(bb.position.x + bb.size.x / 2.0)
	var src := mesh.surface_get_material(0) as BaseMaterial3D
	var ak := model.begins_with("ak47")
	mi.material_override = paint(grade, src.albedo_texture, 0.12, -0.04 if ak else -0.06)
	root.add_child(mi)
	return mi


## A slab with stepped (chamfer-like) edges: a full-width core inset by
## `bevel` and a thinner skin with the full outline, so hulls read machined
## instead of as flat blocks.
static func hull(parent: Node3D, profile: PackedVector2Array, width: float, m: Material, bevel := 0.008) -> void:
	slab(parent, profile, width - bevel * 2.0, m)
	var inner := Geometry2D.offset_polygon(profile, -bevel, Geometry2D.JOIN_MITER)
	if inner.size() > 0:
		slab(parent, inner[0], width, m)


static func build(kind: String, grade: int) -> Node3D:
	match kind:
		"pistol":
			return _pistol(grade)
		"smg":
			return _smg(grade)
		"shotgun":
			return _shotgun(grade)
	return _rifle(grade)


static func _rifle(grade: int) -> Node3D:
	var root := Node3D.new()
	var poly := _mat(Color("1d1e21"), 0.75)
	var steel := _mat(Color("2c2e33"), 0.35, 0.5)
	var glass := _mat(Color("1a2a33"), 0.05, 0.3)
	var muzzle := -0.536
	match grade:
		0:
			# Scrap AK: rusty, tape wrapped round the handguard and a
			# second magazine taped to the first.
			_base(root, "ak47", 0)
			muzzle = -0.316
			var tape := _mat(Color("8c8a7a"), 0.95)
			for z in [-0.0, -0.06]:
				box(root, Vector3(0.05, 0.065, 0.03), tape, Vector3(0, -0.005, z))
			slab(root, PackedVector2Array([Vector2(0.15, -0.05), Vector2(0.1, -0.05), Vector2(0.06, -0.2), Vector2(0.11, -0.21)]), 0.026, _mat(Color("4a3a30"), 0.9, 0.2), 0.03)
			box(root, Vector3(0.05, 0.04, 0.03), tape, Vector3(0.015, -0.09, 0.115))
		1:
			_base(root, "ak47", 1)
			muzzle = -0.316
		2:
			# Upgraded AK: black polymer, curved polymer magazine, side-rail
			# red dot, slant muzzle brake.
			_base(root, "ak47_nomag", 2)
			# Banana curve from the receiver (a straight plank read as a loose
			# black plate in close-up).
			slab(root, PackedVector2Array([Vector2(0.17, -0.03), Vector2(0.1, -0.03), Vector2(0.088, -0.09), Vector2(0.066, -0.145), Vector2(0.035, -0.2), Vector2(0.105, -0.23), Vector2(0.135, -0.17), Vector2(0.155, -0.11)]), 0.03, _mat(Color("3a3430"), 0.55))
			box(root, Vector3(0.03, 0.025, 0.05), steel, Vector3(0, 0.04, 0.17))
			tube(root, 0.016, 0.018, 0.045, poly, 0.19, 0.066)
			_add(root, _disc(0.013), _mat(Color("ff3030"), 0.1), Vector3(0, 0.066, 0.145), Vector3(PI / 2, 0, 0))
			tube(root, 0.014, 0.016, 0.06, steel, -0.31, -0.012)
			muzzle = -0.37
		3:
			# Service M4: flip-up iron sights, sling.
			_base(root, "m4a1", 3)
			slab(root, PackedVector2Array([Vector2(0.09, 0.05), Vector2(0.05, 0.05), Vector2(0.06, 0.09), Vector2(0.085, 0.09)]), 0.02, poly)
		4:
			# Tactical M4: holographic sight, vertical grip, weapon light.
			_base(root, "m4a1", 4)
			_holo(root, poly, glass, -0.02)
			var vg := CylinderMesh.new()
			vg.top_radius = 0.016
			vg.bottom_radius = 0.014
			vg.height = 0.1
			vg.radial_segments = 10
			_add(root, vg, poly, Vector3(0, -0.07, -0.22))
			tube(root, 0.016, 0.018, 0.09, steel, -0.2, 0.01, 0.04)
			_add(root, _disc(0.016), _mat(Color("fff6d0"), 0.1), Vector3(0.04, 0.01, -0.291))
		5:
			# Elite M4: low-power scope, suppressor, angled grip, laser box.
			_base(root, "m4a1", 5)
			_scope(root, steel, glass, 0.06, 0.24, 0.017, 0.024)
			tube(root, 0.021, 0.021, 0.18, steel, -0.52, 0.022, 0.0, 12)
			muzzle = -0.7
			slab(root, PackedVector2Array([Vector2(-0.16, -0.035), Vector2(-0.24, -0.035), Vector2(-0.21, -0.07)]), 0.028, poly)
			box(root, Vector3(0.024, 0.02, 0.06), poly, Vector3(0.026, 0.03, -0.26))  # side laser
		6:
			# Marksman: long fluted barrel with a big brake, drum magazine,
			# bipod, long-range scope with sunshade.
			_base(root, "m4a1_nomag", 6)
			tube(root, 0.012, 0.012, 0.22, steel, -0.53, 0.022)
			box(root, Vector3(0.05, 0.03, 0.07), steel, Vector3(0, 0.022, -0.78))
			muzzle = -0.82
			_scope(root, steel, glass, 0.075, 0.34, 0.02, 0.033)
			var drum := CylinderMesh.new()
			drum.top_radius = 0.07
			drum.bottom_radius = 0.07
			drum.height = 0.06
			drum.radial_segments = 16
			_add(root, drum, poly, Vector3(0, -0.12, -0.05), Vector3(0, 0, PI / 2))
			for side in [-1.0, 1.0]:
				box(root, Vector3(0.01, 0.2, 0.01), steel, Vector3(0.025 * side, -0.08, -0.4), Vector3(0.35, 0, 0.18 * side))
		7:
			# Bullpup combat shell: an angular hull over the whole rifle,
			# magazine behind the grip, integrated optic block on top.
			_base(root, "m4a1_nomag", 7)
			var shell := paint(7, null, 0.27, -1.0)
			var panel := _mat(Color("8c919b"), 0.25, 0.6)
			var trim := _mat(Color("7a4524"), 0.4)
			# Hull from the butt to past the handguard, flat sides, a
			# chamfered nose; the grip and trigger move forward, the
			# magazine sits behind them (bullpup).
			hull(root, PackedVector2Array([
				Vector2(0.33, 0.06), Vector2(0.33, -0.09), Vector2(0.25, -0.09), Vector2(0.21, -0.035),
				Vector2(-0.08, -0.035), Vector2(-0.14, -0.05), Vector2(-0.36, -0.04), Vector2(-0.4, 0.0),
				Vector2(-0.37, 0.05), Vector2(-0.12, 0.065), Vector2(0.06, 0.075), Vector2(0.24, 0.07)]), 0.068, shell, 0.01)
			slab(root, PackedVector2Array([Vector2(0.21, -0.035), Vector2(0.25, -0.09), Vector2(0.26, -0.19), Vector2(0.2, -0.19), Vector2(0.16, -0.035)]), 0.036, poly)
			slab(root, PackedVector2Array([Vector2(-0.02, -0.035), Vector2(0.04, -0.035), Vector2(0.01, -0.15), Vector2(-0.04, -0.15)]), 0.032, trim)
			slab(root, PackedVector2Array([Vector2(0.3, 0.045), Vector2(0.3, -0.07), Vector2(0.27, -0.07), Vector2(0.27, 0.045)]), 0.07, trim)
			box(root, Vector3(0.07, 0.01, 0.42), panel, Vector3(0, 0.02, -0.1))
			# Stepped top deck and vent slots so the flat hull reads machined.
			slab(root, PackedVector2Array([Vector2(0.22, 0.07), Vector2(0.22, 0.082), Vector2(-0.1, 0.078), Vector2(-0.3, 0.056), Vector2(-0.3, 0.048)]), 0.044, shell)
			for z in [-0.2, -0.24, -0.28, -0.32]:
				box(root, Vector3(0.072, 0.03, 0.014), poly, Vector3(0, -0.005, z))
			box(root, Vector3(0.045, 0.045, 0.13), shell, Vector3(0, 0.1, -0.02))
			_add(root, _disc(0.018), glass, Vector3(0, 0.1, -0.087), Vector3(PI / 2, 0, 0))
			muzzle = -0.56
		8:
			# Rail prototype: skeleton stock, a long hull with twin rails
			# reaching past the muzzle, field coils, gold trim.
			_base(root, "m4a1_nomag", 8)
			var black := _mat(Color("0c0c0f"), 0.15, 0.5)
			var engr := paint(8)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			_frame(root, PackedVector2Array([Vector2(0.17, 0.05), Vector2(0.37, 0.05), Vector2(0.37, -0.1), Vector2(0.3, -0.1), Vector2(0.17, -0.02)]), 0.03, 0.016, black)
			box(root, Vector3(0.034, 0.16, 0.02), gold, Vector3(0, -0.025, 0.375))
			hull(root, PackedVector2Array([
				Vector2(0.12, 0.07), Vector2(0.1, -0.035), Vector2(-0.22, -0.035), Vector2(-0.27, 0.01),
				Vector2(-0.24, 0.075), Vector2(0.0, 0.085)]), 0.06, engr)
			box(root, Vector3(0.062, 0.008, 0.3), gold, Vector3(0, 0.08, -0.07))
			for y in [0.06, -0.03]:
				box(root, Vector3(0.03, 0.014, 0.45), black, Vector3(0, y, -0.5))
				box(root, Vector3(0.032, 0.005, 0.45), gold, Vector3(0, y + 0.009, -0.5))
			for z in [-0.34, -0.44, -0.54, -0.64]:
				var t := TorusMesh.new()
				t.inner_radius = 0.035
				t.outer_radius = 0.05
				t.rings = 16
				t.ring_segments = 6
				_add(root, t, gold, Vector3(0, 0.015, z), Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.06, 0.06, 0.12), black, Vector3(0, -0.1, -0.08))
			box(root, Vector3(0.062, 0.01, 0.12), gold, Vector3(0, -0.065, -0.08))
			_scope(root, black, glass, 0.085, 0.2, 0.02, 0.026)
			muzzle = -0.73
	root.set_meta("muzzle", muzzle)
	return root


static func _disc(r: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = 0.004
	c.radial_segments = 12
	return c


static func _holo(root: Node3D, frame: Material, glass: Material, z: float, y := 0.052) -> void:
	box(root, Vector3(0.04, 0.012, 0.07), frame, Vector3(0, y + 0.006, z))
	box(root, Vector3(0.006, 0.05, 0.05), frame, Vector3(0.019, y + 0.033, z))
	box(root, Vector3(0.006, 0.05, 0.05), frame, Vector3(-0.019, y + 0.033, z))
	box(root, Vector3(0.04, 0.008, 0.05), frame, Vector3(0, y + 0.058, z))
	box(root, Vector3(0.032, 0.04, 0.003), glass, Vector3(0, y + 0.033, z - 0.02))


## Small reflex dot: a mount and a short tube with a red lens.
static func _dot(root: Node3D, body: Material, z: float, y: float) -> void:
	box(root, Vector3(0.026, 0.014, 0.04), body, Vector3(0, y + 0.007, z))
	tube(root, 0.014, 0.016, 0.04, body, z + 0.02, y + 0.026)
	_add(root, _disc(0.012), _mat(Color("ff3030"), 0.1), Vector3(0, y + 0.026, z - 0.021), Vector3(PI / 2, 0, 0))


## Tube scope on two rings: eyepiece at z_back, objective bell in front.
static func _scope(root: Node3D, body: Material, glass: Material, y: float, length: float, r: float, r_bell: float, back := 0.1, rail_y := 0.05) -> void:
	tube(root, r * 1.25, r, 0.05, body, back, y, 0.0, 12)
	tube(root, r, r, length - 0.1, body, back - 0.05, y, 0.0, 12)
	tube(root, r, r_bell, 0.05, body, back - length + 0.05, y, 0.0, 12)
	_add(root, _disc(r_bell * 0.9), glass, Vector3(0, y, back - length - 0.001), Vector3(PI / 2, 0, 0))
	for z in [back - 0.04, back - length + 0.08]:
		box(root, Vector3(0.012, y - rail_y, 0.014), body, Vector3(0, (y + rail_y) / 2.0, z))


static func _vgrip(root: Node3D, m: Material, z: float, y: float, h := 0.1) -> void:
	var vg := CylinderMesh.new()
	vg.top_radius = 0.016
	vg.bottom_radius = 0.014
	vg.height = h
	vg.radial_segments = 10
	_add(root, vg, m, Vector3(0, y - h / 2.0, z))


static func _light(root: Node3D, body: Material, z: float, y: float, x := 0.0) -> void:
	tube(root, 0.014, 0.017, 0.08, body, z, y, x)
	_add(root, _disc(0.015), _mat(Color("fff6d0"), 0.1), Vector3(x, y, z - 0.081), Vector3(PI / 2, 0, 0))


static func _drum(root: Node3D, m: Material, z: float, y: float, r := 0.07, w := 0.06) -> void:
	var drum := CylinderMesh.new()
	drum.top_radius = r
	drum.bottom_radius = r
	drum.height = w
	drum.radial_segments = 18
	_add(root, drum, m, Vector3(0, y, z), Vector3(0, 0, PI / 2))
	var cap := CylinderMesh.new()
	cap.top_radius = r * 0.45
	cap.bottom_radius = r * 0.45
	cap.height = w + 0.01
	cap.radial_segments = 12
	_add(root, cap, _mat(Color("3a3c42"), 0.4, 0.5), Vector3(0, y, z), Vector3(0, 0, PI / 2))


## Field coils round the barrel.
static func _coils(root: Node3D, m: Material, y: float, zs: Array, r := 0.04) -> void:
	for z in zs:
		var t := TorusMesh.new()
		t.inner_radius = r * 0.7
		t.outer_radius = r
		t.rings = 16
		t.ring_segments = 6
		_add(root, t, m, Vector3(0, y, z), Vector3(PI / 2, 0, 0))


## Open frame (skeleton stock) from bars between the profile points.
static func _frame(root: Node3D, pts: PackedVector2Array, w: float, t: float, m: Material) -> void:
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var mid := (a + b) / 2.0
		var d := b - a
		var bar := box(root, Vector3(w, t, d.length() + t), m, Vector3(0, mid.y, mid.x))
		bar.rotation = Vector3(atan2(-d.y, d.x), 0, 0)


# --- pistols: Makarov / Luger bases, slide top ~5 cm, bore ~3.5 cm -------

static func _pistol(grade: int) -> Node3D:
	var root := Node3D.new()
	var poly := _mat(Color("1d1e21"), 0.75)
	var steel := _mat(Color("2c2e33"), 0.35, 0.5)
	var glass := _mat(Color("1a2a33"), 0.05, 0.3)
	var muzzle := -0.13
	match grade:
		0:
			# Rusty Makarov, tape round the grip.
			_base(root, "makarov", 0)
			box(root, Vector3(0.03, 0.02, 0.05), _mat(Color("8c8a7a"), 0.95), Vector3(0, -0.03, 0.005))
		1:
			_base(root, "makarov", 1)
		2:
			# Polymer Makarov with an extended magazine.
			_base(root, "makarov", 2)
			box(root, Vector3(0.024, 0.05, 0.04), poly, Vector3(0, -0.085, 0.0), Vector3(0.18, 0, 0))
		3:
			# Luger, olive, with a long barrel.
			_base(root, "luger", 3)
			muzzle = -0.063
		4:
			# Tactical: slide dot, light under the frame.
			_base(root, "makarov", 4)
			_dot(root, poly, -0.03, 0.05)
			_light(root, poly, -0.07, 0.0)
		5:
			# Elite: suppressor, dot, extended magazine.
			_base(root, "makarov", 5)
			_dot(root, poly, -0.03, 0.05)
			tube(root, 0.016, 0.016, 0.13, steel, -0.125, 0.035, 0.0, 12)
			box(root, Vector3(0.024, 0.05, 0.04), poly, Vector3(0, -0.085, 0.0), Vector3(0.18, 0, 0))
			muzzle = -0.255
		6:
			# Hand cannon: long ported slide, compensator, top scope.
			_base(root, "makarov", 6)
			box(root, Vector3(0.027, 0.03, 0.12), _mat(Color("b0141f"), 0.15), Vector3(0, 0.035, -0.18))
			box(root, Vector3(0.032, 0.036, 0.04), steel, Vector3(0, 0.035, -0.26))
			_scope(root, steel, glass, 0.085, 0.16, 0.013, 0.018, 0.02, 0.05)
			muzzle = -0.28
		7:
			# Machine pistol kit: brace stock, front grip, drum.
			_base(root, "makarov", 7)
			_frame(root, PackedVector2Array([Vector2(0.035, 0.03), Vector2(0.15, 0.03), Vector2(0.15, -0.06), Vector2(0.11, -0.06), Vector2(0.035, -0.01)]), 0.022, 0.016, steel)
			box(root, Vector3(0.03, 0.1, 0.016), _mat(Color("7a4524"), 0.4), Vector3(0, -0.015, 0.155))
			box(root, Vector3(0.03, 0.03, 0.1), steel, Vector3(0, 0.0, -0.17))
			_vgrip(root, _mat(Color("7a4524"), 0.4), -0.17, -0.015, 0.07)
			_drum(root, poly, 0.0, -0.1, 0.045, 0.04)
			_dot(root, poly, -0.03, 0.05)
			muzzle = -0.22
		8:
			# Coil pistol: angular hull, coils, gold trim.
			_base(root, "makarov", 8)
			var black := _mat(Color("0c0c0f"), 0.15, 0.5)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			hull(root, PackedVector2Array([Vector2(0.04, 0.06), Vector2(0.04, 0.01), Vector2(-0.2, 0.01), Vector2(-0.23, 0.035), Vector2(-0.2, 0.065), Vector2(0.0, 0.075)]), 0.034, paint(8), 0.006)
			box(root, Vector3(0.036, 0.005, 0.2), gold, Vector3(0, 0.07, -0.08))
			_coils(root, gold, 0.037, [-0.12, -0.16, -0.2], 0.026)
			muzzle = -0.23
	root.set_meta("muzzle", muzzle)
	return root


# --- SMGs: Grease gun (bore ~0) / Suomi (bore ~3 cm) ---------------------

static func _smg(grade: int) -> Node3D:
	var root := Node3D.new()
	var poly := _mat(Color("1d1e21"), 0.75)
	var steel := _mat(Color("2c2e33"), 0.35, 0.5)
	var glass := _mat(Color("1a2a33"), 0.05, 0.3)
	var muzzle := -0.338
	match grade:
		0:
			_base(root, "grease", 0)
			box(root, Vector3(0.07, 0.05, 0.03), _mat(Color("8c8a7a"), 0.95), Vector3(0, 0.0, -0.12))
		1:
			_base(root, "grease", 1)
		2:
			# Suomi with its wooden stock.
			_base(root, "suomi", 2)
			muzzle = -0.449
		3:
			_base(root, "suomi", 3)
			muzzle = -0.449
		4:
			# Tactical grease gun: holo, light, the magazine as fore grip.
			_base(root, "grease", 4)
			_holo(root, poly, glass, -0.02, 0.06)
			_light(root, poly, -0.2, -0.01, 0.045)
		5:
			# Elite: long suppressor, dot.
			_base(root, "grease", 5)
			_dot(root, poly, -0.0, 0.06)
			tube(root, 0.022, 0.022, 0.2, steel, -0.33, 0.0, 0.0, 12)
			muzzle = -0.53
		6:
			# Suomi drum gunner: the famous 70-round drum, scope, brake.
			_base(root, "suomi", 6)
			_drum(root, poly, -0.12, -0.08, 0.075, 0.06)
			_scope(root, steel, glass, 0.1, 0.22, 0.016, 0.022, 0.08, 0.05)
			box(root, Vector3(0.05, 0.04, 0.06), steel, Vector3(0, 0.03, -0.48))
			muzzle = -0.51
		7:
			# Vector-style shell: tall angular hull, magazine ahead of the
			# grip, folding stock.
			_base(root, "grease", 7)
			var shell := paint(7, null, 1.0, -1.0)
			hull(root, PackedVector2Array([Vector2(0.12, 0.06), Vector2(0.12, -0.035), Vector2(0.02, -0.05), Vector2(-0.04, -0.1),
				Vector2(-0.2, -0.1), Vector2(-0.25, -0.03), Vector2(-0.29, 0.01), Vector2(-0.27, 0.055), Vector2(-0.05, 0.07)]), 0.06, shell, 0.009)
			slab(root, PackedVector2Array([Vector2(-0.1, -0.1), Vector2(-0.05, -0.1), Vector2(-0.07, -0.27), Vector2(-0.11, -0.27)]), 0.032, _mat(Color("7a4524"), 0.4))
			_frame(root, PackedVector2Array([Vector2(0.12, 0.05), Vector2(0.3, 0.05), Vector2(0.3, -0.05), Vector2(0.12, -0.02)]), 0.03, 0.014, steel)
			box(root, Vector3(0.04, 0.035, 0.1), shell, Vector3(0, 0.09, -0.08))
			_add(root, _disc(0.014), glass, Vector3(0, 0.09, -0.131), Vector3(PI / 2, 0, 0))
			muzzle = -0.36
		8:
			# Twin coil SMG: two barrels in field coils, skeleton stock, gold.
			_base(root, "grease", 8)
			var black := _mat(Color("0c0c0f"), 0.15, 0.5)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			for x in [-0.022, 0.022]:
				tube(root, 0.01, 0.01, 0.3, black, -0.15, 0.0, x)
			_coils(root, gold, 0.0, [-0.24, -0.31, -0.38], 0.045)
			_frame(root, PackedVector2Array([Vector2(0.12, 0.05), Vector2(0.32, 0.05), Vector2(0.32, -0.08), Vector2(0.12, -0.02)]), 0.03, 0.016, black)
			box(root, Vector3(0.072, 0.008, 0.3), gold, Vector3(0, 0.068, -0.05))
			_dot(root, black, 0.0, 0.07)
			muzzle = -0.46
	root.set_meta("muzzle", muzzle)
	return root


# --- shotguns: pump model (bore ~3 cm, receiver at z 0.05..0.3) -----------

static func _shotgun(grade: int) -> Node3D:
	var root := Node3D.new()
	var poly := _mat(Color("1d1e21"), 0.75)
	var steel := _mat(Color("2c2e33"), 0.35, 0.5)
	var glass := _mat(Color("1a2a33"), 0.05, 0.3)
	var shells := _mat(Color("b02a1e"), 0.5)
	var brass := _mat(Color("b8923e"), 0.3, 0.5)
	var muzzle := -0.405
	match grade:
		0:
			_base(root, "pump", 0)
			for z in [-0.2, -0.3]:
				box(root, Vector3(0.05, 0.06, 0.025), _mat(Color("8c8a7a"), 0.95), Vector3(0, 0.03, z))
		1:
			_base(root, "pump", 1)
		2:
			# Side saddle of spare shells.
			_base(root, "pump", 2)
			for i in 4:
				tube(root, 0.01, 0.01, 0.05, shells, 0.28 - i * 0.022, 0.03, 0.032).rotation = Vector3(0, 0, 0)
		3:
			# Ghost-ring sights, sling.
			_base(root, "pump", 3)
			box(root, Vector3(0.024, 0.03, 0.02), steel, Vector3(0, 0.08, 0.22))
			box(root, Vector3(0.01, 0.025, 0.012), steel, Vector3(0, 0.072, -0.39))
		4:
			# Tactical: light, dot, shell carrier.
			_base(root, "pump", 4)
			_dot(root, poly, 0.2, 0.065)
			_light(root, poly, -0.25, 0.0, 0.035)
			for i in 5:
				tube(root, 0.01, 0.01, 0.05, shells, 0.3 - i * 0.022, 0.03, 0.032)
		5:
			# Elite breacher: standoff muzzle, extended tube, holo.
			_base(root, "pump", 5)
			_holo(root, poly, glass, 0.2, 0.06)
			box(root, Vector3(0.04, 0.05, 0.06), steel, Vector3(0, 0.03, -0.43))
			tube(root, 0.016, 0.016, 0.12, steel, -0.35, -0.01)
			muzzle = -0.46
		6:
			# Drum auto-shotgun: boxy receiver, drum, heavy brake.
			_base(root, "pump", 6)
			box(root, Vector3(0.06, 0.1, 0.26), _mat(Color("b0141f"), 0.15), Vector3(0, 0.02, 0.17))
			_drum(root, poly, 0.12, -0.09, 0.085, 0.07)
			box(root, Vector3(0.06, 0.06, 0.08), steel, Vector3(0, 0.03, -0.44))
			_dot(root, poly, 0.15, 0.07)
			muzzle = -0.48
		7:
			# Bullpup twin-tube: long flat hull with two magazine tubes.
			_base(root, "pump", 7)
			var shell := paint(7, null, 0.4, -1.0)
			hull(root, PackedVector2Array([Vector2(0.5, 0.07), Vector2(0.5, -0.09), Vector2(0.4, -0.09), Vector2(0.3, -0.04),
				Vector2(-0.3, -0.04), Vector2(-0.34, 0.0), Vector2(-0.3, 0.075), Vector2(0.2, 0.085)]), 0.08, shell, 0.012)
			for x in [-0.02, 0.02]:
				tube(root, 0.016, 0.016, 0.5, steel, 0.2, -0.02, x)
			slab(root, PackedVector2Array([Vector2(0.3, -0.04), Vector2(0.36, -0.04), Vector2(0.33, -0.17), Vector2(0.28, -0.17)]), 0.035, _mat(Color("7a4524"), 0.4))
			box(root, Vector3(0.05, 0.045, 0.14), shell, Vector3(0, 0.115, 0.1))
			muzzle = -0.42
		8:
			# Fan-barrel rail shotgun: three splayed barrels, coils, gold.
			_base(root, "pump", 8)
			var black := _mat(Color("0c0c0f"), 0.15, 0.5)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			for x in [-0.03, 0.0, 0.03]:
				var t := tube(root, 0.011, 0.013, 0.32, black, -0.2, 0.06, x)
				t.rotation.y = x * 2.0
			_coils(root, gold, 0.045, [-0.25, -0.33], 0.055)
			hull(root, PackedVector2Array([Vector2(0.3, 0.08), Vector2(0.3, -0.04), Vector2(-0.2, -0.04), Vector2(-0.22, 0.03), Vector2(-0.2, 0.09)]), 0.07, paint(8), 0.01)
			box(root, Vector3(0.072, 0.008, 0.5), gold, Vector3(0, 0.088, 0.05))
			muzzle = -0.52
	root.set_meta("muzzle", muzzle)
	return root

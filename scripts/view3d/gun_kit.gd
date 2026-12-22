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
		"lmg":
			return _lmg(grade)
		"sniper":
			return _sniper(grade)
		"flame":
			return _flame(grade)
		"gl":
			return _gl(grade)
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
			_add(root, vg, poly, Vector3(0, -0.065, -0.22))
			tube(root, 0.016, 0.018, 0.09, steel, -0.2, 0.01, 0.04)
			_add(root, _disc(0.016), _mat(Color("fff6d0"), 0.1), Vector3(0.04, 0.01, -0.291))
		5:
			# Elite M4: low-power scope, suppressor, short grip, laser box.
			_base(root, "m4a1", 5)
			_scope(root, steel, glass, 0.06, 0.24, 0.017, 0.024)
			tube(root, 0.021, 0.021, 0.18, steel, -0.52, 0.022, 0.0, 12)
			muzzle = -0.7
			_vgrip(root, poly, -0.2, -0.01, 0.07)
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
	root.set_meta("bore", -0.01 if grade <= 2 else 0.022)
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
			box(root, Vector3(0.024, 0.03, 0.02), steel, Vector3(0, 0.06, 0.22))
			box(root, Vector3(0.01, 0.02, 0.012), steel, Vector3(0, 0.03, -0.39))
		4:
			# Tactical: light, dot, shell carrier.
			_base(root, "pump", 4)
			_dot(root, poly, 0.2, 0.046)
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


# --- shared parts for the built guns (LMG, sniper, flamer, launcher) -----
# Long guns: butt at z 0.30, pistol grip at z ~0.04, bore at y ~0.02, so
# the stock sits in the shoulder and the hands meet the grips.

const WOOD := "6b4423"


static func _pgrip(root: Node3D, m: Material, z: float, y := -0.02, h := 0.1, w := 0.028) -> void:
	slab(root, PackedVector2Array([Vector2(z + 0.022, y), Vector2(z - 0.02, y), Vector2(z - 0.004, y - h), Vector2(z + 0.04, y - h)]), w, m)


static func _bipod(root: Node3D, m: Material, z: float, y: float, open := true, h := 0.2) -> void:
	if not open:
		return  # folded flat under the barrel they read as loose bars
	for side in [-1.0, 1.0]:
		var leg := box(root, Vector3(0.012, h, 0.012), m, Vector3(0.02 * side, y - h * 0.45, z))
		leg.rotation = Vector3(0.25, 0, 0.22 * side) if open else Vector3(-1.45, 0, 0)
		if not open:
			leg.position = Vector3(0.02 * side, y - 0.015, z + h * 0.45)


## Solid butt stock: a slab from the receiver to the butt at z 0.30.
static func _butt(root: Node3D, m: Material, top := 0.05, low := -0.1, w := 0.04, front := 0.12) -> void:
	slab(root, PackedVector2Array([Vector2(front, top), Vector2(0.3, top + 0.005), Vector2(0.3, low), Vector2(0.24, low), Vector2(front, -0.02)]), w, m)


static func _brake(root: Node3D, m: Material, z: float, y: float, r := 0.022, l := 0.06) -> void:
	box(root, Vector3(r * 2.6, r * 1.8, l), m, Vector3(0, y, z - l / 2.0))
	for k in 2:
		box(root, Vector3(r * 2.9, r * 0.5, 0.008), m, Vector3(0, y, z - 0.015 - k * 0.025))


static func _strap(root: Node3D, m: Material, z: float, y: float, r: float) -> void:
	tube(root, r + 0.004, r + 0.004, 0.025, m, z + 0.012, y)


# --- LMG: RPK -> PKM -> M249 -> MG4 -> saddle-drum -> bullpup -> rotary ---

static func _lmg(grade: int) -> Node3D:
	var root := Node3D.new()
	var body := paint(grade)
	var poly := _mat(Color("1d1e21"), 0.75)
	var steel := _mat(Color("2c2e33"), 0.35, 0.5)
	var glass := _mat(Color("1a2a33"), 0.05, 0.3)
	var wood := _mat(Color(WOOD), 0.7)
	var olive := _mat(Color("4b5232"), 0.75)
	var muzzle := -0.8
	match grade:
		0, 1:
			# RPK: an AK with a long heavy barrel and a bipod; scrap one
			# has a taped bundle of mags, the issued one a 75 drum.
			var ak := _base(root, "ak47" if grade == 0 else "ak47_nomag", grade)
			ak.position.z -= 0.26
			tube(root, 0.014, 0.012, 0.3, steel, -0.5, 0.006)
			muzzle = -0.8
			_bipod(root, steel, -0.66, -0.005, false, 0.18)
			if grade == 0:
				var tape := _mat(Color("8c8a7a"), 0.95)
				for z in [-0.56, -0.66]:
					_strap(root, tape, z, 0.006, 0.014)
				box(root, Vector3(0.05, 0.04, 0.03), tape, Vector3(0.015, -0.1, -0.14))
			else:
				_drum(root, wood, -0.2, -0.1, 0.07, 0.07)
		2:
			# PKM: skeleton stock, long receiver, fluted barrel with a carry
			# handle, belt box hanging under.
			_frame(root, PackedVector2Array([Vector2(0.1, 0.05), Vector2(0.3, 0.04), Vector2(0.3, -0.09), Vector2(0.24, -0.09), Vector2(0.1, -0.02)]), 0.03, 0.018, body)
			box(root, Vector3(0.05, 0.08, 0.34), body, Vector3(0, 0.025, -0.07))
			_pgrip(root, poly, 0.04, -0.015)
			tube(root, 0.016, 0.014, 0.5, steel, -0.24, 0.025)
			box(root, Vector3(0.012, 0.06, 0.08), steel, Vector3(0, 0.07, -0.3))
			box(root, Vector3(0.07, 0.08, 0.1), olive, Vector3(-0.01, -0.05, -0.17))
			_bipod(root, steel, -0.6, 0.02, false, 0.18)
			_brake(root, steel, -0.74, 0.025, 0.016, 0.05)
			muzzle = -0.79
		3:
			# M249 SAW: solid stock, box receiver with a top rail and carry
			# handle, heat shield over the barrel, plastic ammo box.
			_butt(root, body, 0.04, -0.09, 0.045)
			box(root, Vector3(0.07, 0.1, 0.3), body, Vector3(0, 0.025, -0.03))
			_pgrip(root, poly, 0.04, -0.025)
			box(root, Vector3(0.03, 0.012, 0.26), steel, Vector3(0, 0.081, -0.03))
			tube(root, 0.017, 0.017, 0.42, steel, -0.18, 0.02)
			box(root, Vector3(0.05, 0.02, 0.22), body, Vector3(0, 0.045, -0.3))
			box(root, Vector3(0.015, 0.06, 0.1), steel, Vector3(0.03, 0.06, -0.24))
			box(root, Vector3(0.07, 0.085, 0.11), olive, Vector3(-0.005, -0.055, -0.14))
			_bipod(root, steel, -0.4, 0.0, false, 0.2)
			_brake(root, steel, -0.6, 0.02, 0.016, 0.04)
			muzzle = -0.64
		4:
			# Para tactical: collapsing tube stock, soft 100 pouch, holo,
			# fore grip, short barrel.
			tube(root, 0.016, 0.016, 0.2, steel, 0.3, 0.02)
			slab(root, PackedVector2Array([Vector2(0.3, 0.04), Vector2(0.27, 0.04), Vector2(0.27, -0.09), Vector2(0.3, -0.09)]), 0.045, poly)
			box(root, Vector3(0.07, 0.1, 0.3), body, Vector3(0, 0.025, -0.03))
			_pgrip(root, poly, 0.04, -0.025)
			box(root, Vector3(0.03, 0.012, 0.3), steel, Vector3(0, 0.081, -0.06))
			_holo(root, poly, glass, 0.0, 0.087)
			box(root, Vector3(0.07, 0.07, 0.2), poly, Vector3(0, 0.02, -0.28))
			tube(root, 0.015, 0.015, 0.16, steel, -0.38, 0.02)
			_vgrip(root, poly, -0.3, -0.015)
			var pouch := box(root, Vector3(0.075, 0.09, 0.11), _mat(Color("8a7552"), 0.95), Vector3(-0.005, -0.06, -0.13))
			pouch.rotation.x = 0.08
			muzzle = -0.56
		5:
			# MG4 elite: skeleton stock, long top cover rail with a scope,
			# deployed bipod, flash hider.
			_frame(root, PackedVector2Array([Vector2(0.12, 0.05), Vector2(0.3, 0.05), Vector2(0.3, -0.1), Vector2(0.25, -0.1), Vector2(0.12, -0.03)]), 0.035, 0.02, body)
			box(root, Vector3(0.072, 0.1, 0.36), body, Vector3(0, 0.03, -0.06))
			_pgrip(root, poly, 0.04, -0.02)
			box(root, Vector3(0.035, 0.014, 0.4), steel, Vector3(0, 0.087, -0.09))
			_scope(root, steel, glass, 0.12, 0.22, 0.02, 0.026, 0.06, 0.094)
			tube(root, 0.018, 0.016, 0.42, steel, -0.24, 0.02)
			box(root, Vector3(0.075, 0.085, 0.11), _mat(Color("4a4f3a"), 0.9), Vector3(-0.005, -0.055, -0.15))
			_bipod(root, steel, -0.55, 0.0, false, 0.2)
			tube(root, 0.02, 0.024, 0.07, poly, -0.66, 0.02)
			muzzle = -0.73
		6:
			# Saddle-drum heavy: crimson receiver, perforated cooling jacket,
			# twin drums either side, big scope, square brake.
			_butt(root, body, 0.05, -0.1, 0.05)
			box(root, Vector3(0.08, 0.11, 0.32), body, Vector3(0, 0.03, -0.04))
			_pgrip(root, poly, 0.04, -0.025)
			tube(root, 0.032, 0.032, 0.36, _mat(Color("141518"), 0.4, 0.5), -0.2, 0.02, 0.0, 12)
			for z in [-0.26, -0.32, -0.38, -0.44, -0.5]:
				_strap(root, _mat(Color("b0141f"), 0.2), z, 0.02, 0.032)
			for side in [-1.0, 1.0]:
				var d := CylinderMesh.new()
				d.top_radius = 0.06
				d.bottom_radius = 0.06
				d.height = 0.05
				d.radial_segments = 16
				_add(root, d, poly, Vector3(0.065 * side, -0.02, -0.12), Vector3(0, 0, PI / 2))
			_scope(root, steel, glass, 0.13, 0.28, 0.022, 0.032, 0.1, 0.085)
			_bipod(root, steel, -0.5, 0.0, false, 0.2)
			_brake(root, steel, -0.56, 0.02, 0.026, 0.08)
			muzzle = -0.64
		7:
			# Bullpup LMG: one long hull, box magazine behind the grip,
			# integrated optic, vented shroud.
			var shell := paint(7, null, 0.27, -1.0)
			hull(root, PackedVector2Array([
				Vector2(0.3, 0.07), Vector2(0.3, -0.1), Vector2(0.24, -0.1), Vector2(0.2, -0.04),
				Vector2(-0.1, -0.04), Vector2(-0.16, -0.06), Vector2(-0.46, -0.05), Vector2(-0.5, 0.0),
				Vector2(-0.47, 0.06), Vector2(-0.12, 0.075), Vector2(0.06, 0.085), Vector2(0.24, 0.08)]), 0.08, shell, 0.012)
			box(root, Vector3(0.08, 0.09, 0.12), _mat(Color("3e1f10"), 0.5), Vector3(0, -0.08, 0.18))
			slab(root, PackedVector2Array([Vector2(-0.04, -0.04), Vector2(0.02, -0.04), Vector2(0.0, -0.15), Vector2(-0.05, -0.15)]), 0.032, _mat(Color("7a4524"), 0.4))
			for z in [-0.24, -0.29, -0.34, -0.39]:
				box(root, Vector3(0.084, 0.035, 0.016), poly, Vector3(0, 0.0, z))
			box(root, Vector3(0.05, 0.05, 0.16), shell, Vector3(0, 0.115, 0.0))
			_add(root, _disc(0.02), glass, Vector3(0, 0.115, -0.081), Vector3(PI / 2, 0, 0))
			tube(root, 0.016, 0.016, 0.12, steel, -0.5, 0.02)
			_bipod(root, steel, -0.42, -0.03, false, 0.18)
			muzzle = -0.62
		8:
			# Rotary prototype: three barrels in a gold-ringed cluster, a
			# power cell under the body, skeleton stock.
			var black := _mat(Color("0c0c0f"), 0.15, 0.5)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			_frame(root, PackedVector2Array([Vector2(0.12, 0.05), Vector2(0.3, 0.05), Vector2(0.3, -0.1), Vector2(0.24, -0.1), Vector2(0.12, -0.03)]), 0.032, 0.018, black)
			box(root, Vector3(0.034, 0.16, 0.02), gold, Vector3(0, -0.025, 0.305))
			hull(root, PackedVector2Array([Vector2(0.12, 0.08), Vector2(0.1, -0.04), Vector2(-0.2, -0.04), Vector2(-0.24, 0.02), Vector2(-0.2, 0.09)]), 0.085, paint(8), 0.01)
			_pgrip(root, black, 0.04, -0.03)
			for a in 3:
				var ang: float = a * TAU / 3.0
				tube(root, 0.012, 0.012, 0.44, black, -0.2, 0.025 + 0.026 * cos(ang), 0.026 * sin(ang))
			for z in [-0.26, -0.44, -0.62]:
				_strap(root, gold, z, 0.025, 0.04)
			box(root, Vector3(0.07, 0.08, 0.16), black, Vector3(0, -0.09, -0.1))
			box(root, Vector3(0.072, 0.012, 0.16), gold, Vector3(0, -0.05, -0.1))
			_scope(root, black, glass, 0.13, 0.18, 0.02, 0.026, 0.02, 0.09)
			muzzle = -0.65
	root.set_meta("bore", 0.006 if grade <= 1 else 0.022)
	root.set_meta("muzzle", muzzle)
	return root


# --- sniper: hunting rifle -> Mosin -> bolt rifle -> chassis -> AWM ->
#     anti-materiel -> bullpup -> gauss --------------------------------------

static func _sniper(grade: int) -> Node3D:
	var root := Node3D.new()
	var body := paint(grade)
	var poly := _mat(Color("1d1e21"), 0.75)
	var steel := _mat(Color("2c2e33"), 0.35, 0.5)
	var glass := _mat(Color("1a2a33"), 0.05, 0.3)
	var wood := _mat(Color(WOOD), 0.7)
	var muzzle := -0.9
	match grade:
		0, 1:
			# One-piece wooden stock, thin long barrel, bolt; the scrap one
			# has a cheap scope taped on, the Mosin a long fore-end and
			# iron sights.
			var st: Material = body if grade == 0 else wood
			slab(root, PackedVector2Array([Vector2(0.3, 0.04), Vector2(0.12, 0.02), Vector2(0.06, -0.01),
				Vector2(-0.3 if grade == 0 else -0.6, 0.005), Vector2(-0.3 if grade == 0 else -0.6, -0.03),
				Vector2(-0.06, -0.035), Vector2(0.06, -0.06), Vector2(0.2, -0.1), Vector2(0.3, -0.11)]), 0.04, st)
			tube(root, 0.012, 0.01, 0.62, steel, -0.18, 0.02)
			box(root, Vector3(0.03, 0.035, 0.18), steel, Vector3(0, 0.02, -0.09))
			box(root, Vector3(0.05, 0.008, 0.008), steel, Vector3(0.03, 0.025, -0.02), Vector3(0, 0, -0.5))
			if grade == 0:
				_scope(root, body, glass, 0.075, 0.24, 0.016, 0.021, 0.04, 0.035)
				var tape := _mat(Color("8c8a7a"), 0.95)
				for z in [0.0, -0.14]:
					box(root, Vector3(0.045, 0.07, 0.025), tape, Vector3(0, 0.055, z))
			else:
				box(root, Vector3(0.01, 0.03, 0.012), steel, Vector3(0, 0.04, -0.78))
				box(root, Vector3(0.02, 0.02, 0.05), steel, Vector3(0, 0.04, -0.2))
				for z in [-0.3, -0.5]:
					_strap(root, steel, z, 0.01, 0.022)
			muzzle = -0.8
		2, 3:
			# Bolt rifle with a synthetic stock (M24 / M40 style): black
			# with a plain scope, then olive with a cheek riser, heavy
			# barrel, brake and a bigger scope. (The CC0 model sat its
			# stock low under the bore, so it read as held at the waist.)
			slab(root, PackedVector2Array([Vector2(0.3, 0.04), Vector2(0.12, 0.025), Vector2(0.06, 0.008),
				Vector2(-0.34, 0.005), Vector2(-0.34, -0.03), Vector2(-0.04, -0.04), Vector2(0.03, -0.11),
				Vector2(0.08, -0.11), Vector2(0.1, -0.045), Vector2(0.2, -0.075), Vector2(0.3, -0.11)]), 0.045, body)
			box(root, Vector3(0.032, 0.035, 0.2), steel, Vector3(0, 0.025, -0.06))
			box(root, Vector3(0.05, 0.008, 0.008), steel, Vector3(0.03, 0.03, 0.01), Vector3(0, 0, -0.5))
			box(root, Vector3(0.03, 0.03, 0.06), poly, Vector3(0, -0.05, -0.08))
			if grade == 2:
				tube(root, 0.012, 0.01, 0.66, steel, -0.12, 0.022)
				_scope(root, steel, glass, 0.075, 0.28, 0.017, 0.024, 0.04, 0.04)
				muzzle = -0.78
			else:
				box(root, Vector3(0.04, 0.03, 0.14), poly, Vector3(0, 0.05, 0.2))
				tube(root, 0.016, 0.014, 0.62, steel, -0.12, 0.022)
				_brake(root, steel, -0.74, 0.022, 0.018, 0.06)
				_scope(root, steel, glass, 0.08, 0.34, 0.019, 0.029, 0.08, 0.04)
				muzzle = -0.8
		4:
			# Chassis rifle: skeleton stock with cheek riser, flat aluminium
			# chassis, free-float tube, big scope, bipod.
			_frame(root, PackedVector2Array([Vector2(0.1, 0.03), Vector2(0.3, 0.03), Vector2(0.3, -0.11), Vector2(0.24, -0.11), Vector2(0.1, -0.03)]), 0.035, 0.02, body)
			box(root, Vector3(0.03, 0.03, 0.14), poly, Vector3(0, 0.06, 0.2))
			box(root, Vector3(0.05, 0.06, 0.34), body, Vector3(0, 0.0, -0.1))
			_pgrip(root, poly, 0.04, -0.03)
			box(root, Vector3(0.04, 0.09, 0.07), poly, Vector3(0, -0.07, -0.03))
			tube(root, 0.026, 0.026, 0.3, body, -0.26, 0.02, 0.0, 8)
			tube(root, 0.012, 0.012, 0.3, steel, -0.5, 0.02)
			_scope(root, steel, glass, 0.09, 0.36, 0.02, 0.03, 0.12, 0.035)
			_bipod(root, steel, -0.46, 0.0, false, 0.2)
			muzzle = -0.82
		5:
			# AWM: thumbhole stock, long suppressor, big scope.
			_frame(root, PackedVector2Array([Vector2(0.06, 0.03), Vector2(0.3, 0.04), Vector2(0.3, -0.11), Vector2(0.18, -0.1), Vector2(0.1, -0.05)]), 0.045, 0.03, body)
			slab(root, PackedVector2Array([Vector2(0.06, 0.03), Vector2(-0.3, 0.01), Vector2(-0.3, -0.03), Vector2(0.06, -0.05)]), 0.05, body)
			box(root, Vector3(0.035, 0.04, 0.2), steel, Vector3(0, 0.025, -0.05))
			box(root, Vector3(0.035, 0.08, 0.06), poly, Vector3(0, -0.07, -0.05))
			tube(root, 0.012, 0.012, 0.25, steel, -0.25, 0.02)
			tube(root, 0.024, 0.024, 0.24, poly, -0.48, 0.02, 0.0, 12)
			_scope(root, steel, glass, 0.09, 0.38, 0.021, 0.032, 0.12, 0.045)
			_bipod(root, steel, -0.28, -0.03, false, 0.2)
			muzzle = -0.72
		6:
			# Anti-materiel: big box upper, carry handle, huge double brake,
			# box magazine, monopod under the stock.
			_butt(root, body, 0.04, -0.08, 0.05, 0.1)
			box(root, Vector3(0.06, 0.075, 0.46), body, Vector3(0, 0.025, -0.11))
			_pgrip(root, poly, 0.04, -0.012)
			box(root, Vector3(0.045, 0.08, 0.07), poly, Vector3(0, -0.05, -0.08))
			box(root, Vector3(0.012, 0.03, 0.05), steel, Vector3(0, -0.09, 0.24))
			tube(root, 0.02, 0.018, 0.4, steel, -0.32, 0.03)
			_brake(root, steel, -0.72, 0.03, 0.032, 0.1)
			_scope(root, steel, glass, 0.12, 0.34, 0.024, 0.034, 0.06, 0.0625)
			muzzle = -0.82
		7:
			# Bullpup marksman: long walnut-and-damascus hull, the action
			# behind the grip, a high scope on a full top rail.
			var shell := paint(7, null, 0.27, -1.0)
			hull(root, PackedVector2Array([
				Vector2(0.3, 0.05), Vector2(0.3, -0.1), Vector2(0.22, -0.1), Vector2(0.18, -0.04),
				Vector2(-0.12, -0.04), Vector2(-0.16, -0.06), Vector2(-0.34, -0.04), Vector2(-0.36, 0.01),
				Vector2(-0.12, 0.05), Vector2(0.1, 0.06)]), 0.07, shell, 0.01)
			slab(root, PackedVector2Array([Vector2(-0.03, -0.04), Vector2(0.03, -0.04), Vector2(0.01, -0.15), Vector2(-0.04, -0.15)]), 0.03, _mat(Color("7a4524"), 0.4))
			box(root, Vector3(0.04, 0.1, 0.07), _mat(Color("3e1f10"), 0.5), Vector3(0, -0.08, 0.14))
			box(root, Vector3(0.03, 0.012, 0.6), steel, Vector3(0, 0.07, -0.07))
			tube(root, 0.013, 0.013, 0.44, steel, -0.34, 0.02)
			_scope(root, steel, glass, 0.12, 0.34, 0.021, 0.032, 0.14, 0.076)
			muzzle = -0.8
		8:
			# Gauss rifle: long black hull, twin rails past the muzzle with
			# coils, skeleton stock, gold trim.
			var black := _mat(Color("0c0c0f"), 0.15, 0.5)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			_frame(root, PackedVector2Array([Vector2(0.1, 0.05), Vector2(0.3, 0.05), Vector2(0.3, -0.1), Vector2(0.24, -0.1), Vector2(0.1, -0.02)]), 0.03, 0.016, black)
			box(root, Vector3(0.034, 0.16, 0.02), gold, Vector3(0, -0.025, 0.305))
			hull(root, PackedVector2Array([Vector2(0.1, 0.07), Vector2(0.08, -0.04), Vector2(-0.34, -0.04), Vector2(-0.38, 0.01), Vector2(-0.34, 0.075), Vector2(-0.02, 0.085)]), 0.06, paint(8))
			_pgrip(root, black, 0.04, -0.035)
			box(root, Vector3(0.062, 0.008, 0.4), gold, Vector3(0, 0.08, -0.13))
			for y in [0.055, -0.02]:
				box(root, Vector3(0.026, 0.012, 0.5), black, Vector3(0, y, -0.6))
				box(root, Vector3(0.028, 0.004, 0.5), gold, Vector3(0, y + 0.008, -0.6))
			_coils(root, gold, 0.018, [-0.44, -0.54, -0.64, -0.74], 0.048)
			_scope(root, black, glass, 0.12, 0.3, 0.02, 0.03, 0.08, 0.085)
			muzzle = -0.86
	root.set_meta("bore", 0.02)
	root.set_meta("muzzle", muzzle)
	return root


# --- flamer: pipe sprayer -> M2 wand -> M9 -> ROKS -> incinerator ->
#     bullpup -> plasma torch -------------------------------------------------

static func _flame(grade: int) -> Node3D:
	var root := Node3D.new()
	var body := paint(grade)
	var poly := _mat(Color("1d1e21"), 0.75)
	var steel := _mat(Color("2c2e33"), 0.35, 0.5)
	var wood := _mat(Color(WOOD), 0.7)
	var fuel := _mat(Color("8a2a1e"), 0.6)
	var hose := _mat(Color("151515"), 0.9)
	var muzzle := -0.7
	match grade:
		0:
			# Improvised: a pipe with a tap, a jerry can lashed under it,
			# a hose loop, tape.
			tube(root, 0.015, 0.015, 0.9, body, 0.2, 0.02)
			_pgrip(root, wood, 0.04, 0.005)
			box(root, Vector3(0.05, 0.1, 0.15), _mat(Color("6e2a1e"), 0.85, 0.2), Vector3(0, -0.045, -0.2))
			box(root, Vector3(0.02, 0.03, 0.05), body, Vector3(0, 0.02, -0.06))
			var t := TorusMesh.new()
			t.inner_radius = 0.05
			t.outer_radius = 0.062
			_add(root, t, hose, Vector3(0.05, -0.04, -0.02), Vector3(0, 0, PI / 2))
			for z in [-0.12, -0.3]:
				box(root, Vector3(0.08, 0.04, 0.03), _mat(Color("8c8a7a"), 0.95), Vector3(0, 0.0, z))
			muzzle = -0.7
		1:
			# M2 wand: wooden rear and front grips, long tube, ignition
			# cylinder at the nozzle.
			tube(root, 0.016, 0.016, 0.8, steel, 0.16, 0.02)
			_pgrip(root, wood, 0.04, 0.0)
			_pgrip(root, wood, -0.3, 0.0)
			tube(root, 0.03, 0.03, 0.1, steel, -0.52, 0.04)
			box(root, Vector3(0.03, 0.03, 0.06), steel, Vector3(0, 0.0, 0.18))
			tube(root, 0.016, 0.02, 0.06, steel, -0.64, 0.02)
			muzzle = -0.7
		2:
			# M9 polymer wand: front fuel canister, pilot light box.
			tube(root, 0.02, 0.02, 0.76, body, 0.14, 0.02)
			slab(root, PackedVector2Array([Vector2(0.18, 0.04), Vector2(0.06, 0.04), Vector2(0.06, -0.02), Vector2(0.18, -0.05)]), 0.04, body)
			_pgrip(root, poly, 0.04, 0.0)
			tube(root, 0.045, 0.045, 0.22, fuel, -0.12, -0.045, 0.0, 12)
			box(root, Vector3(0.04, 0.04, 0.08), poly, Vector3(0, 0.06, -0.5))
			tube(root, 0.024, 0.03, 0.06, steel, -0.6, 0.02)
			muzzle = -0.67
		3:
			# Service flamer: stock, olive body, a long fuel cylinder under
			# the wand, sling loops.
			_butt(root, body, 0.04, -0.08, 0.04)
			box(root, Vector3(0.06, 0.08, 0.2), body, Vector3(0, 0.02, -0.02))
			_pgrip(root, poly, 0.04, -0.02)
			tube(root, 0.018, 0.018, 0.5, steel, -0.12, 0.03)
			tube(root, 0.05, 0.05, 0.36, _mat(Color("4b5232"), 0.75), -0.1, -0.06, 0.0, 14)
			for z in [-0.14, -0.4]:
				_strap(root, steel, z, -0.06, 0.05)
			tube(root, 0.026, 0.034, 0.08, steel, -0.62, 0.03)
			muzzle = -0.7
		4:
			# Tactical: vented handguard, vertical grip, top rail with a
			# light, camo canister.
			tube(root, 0.016, 0.016, 0.2, steel, 0.3, 0.02)
			slab(root, PackedVector2Array([Vector2(0.3, 0.04), Vector2(0.27, 0.04), Vector2(0.27, -0.09), Vector2(0.3, -0.09)]), 0.045, poly)
			box(root, Vector3(0.06, 0.08, 0.22), poly, Vector3(0, 0.02, -0.02))
			_pgrip(root, poly, 0.04, -0.02)
			box(root, Vector3(0.07, 0.07, 0.3), body, Vector3(0, 0.025, -0.28))
			for z in [-0.18, -0.24, -0.3, -0.36]:
				box(root, Vector3(0.074, 0.02, 0.014), poly, Vector3(0, 0.03, z))
			_vgrip(root, poly, -0.3, -0.01)
			tube(root, 0.048, 0.048, 0.24, body, -0.04, -0.075, 0.0, 14)
			_light(root, poly, -0.3, 0.075)
			tube(root, 0.03, 0.04, 0.1, steel, -0.43, 0.025)
			muzzle = -0.55
		5:
			# ROKS style: full stock, round tank under the barrel, shrouded
			# nozzle, igniter box.
			_butt(root, body, 0.05, -0.1, 0.045)
			box(root, Vector3(0.065, 0.09, 0.26), body, Vector3(0, 0.025, -0.03))
			_pgrip(root, poly, 0.04, -0.02)
			_drum(root, _mat(Color("1d1e21"), 0.5, 0.3), -0.25, -0.06, 0.075, 0.08)
			tube(root, 0.022, 0.022, 0.36, steel, -0.16, 0.03)
			tube(root, 0.036, 0.036, 0.14, poly, -0.5, 0.03, 0.0, 12)
			box(root, Vector3(0.03, 0.04, 0.06), _mat(Color("ff9a2e"), 0.4), Vector3(0.03, 0.06, -0.52))
			muzzle = -0.66
		6:
			# Incinerator: crimson body, twin fuel tanks, wide flared
			# nozzle, heat-sink fins.
			_butt(root, body, 0.05, -0.1, 0.05)
			box(root, Vector3(0.075, 0.1, 0.3), body, Vector3(0, 0.025, -0.05))
			_pgrip(root, poly, 0.04, -0.025)
			for side in [-1.0, 1.0]:
				tube(root, 0.035, 0.035, 0.3, _mat(Color("141518"), 0.4, 0.5), -0.06, -0.06, 0.036 * side, 12)
			tube(root, 0.025, 0.025, 0.24, steel, -0.2, 0.03)
			for z in [-0.26, -0.31, -0.36, -0.41]:
				box(root, Vector3(0.09, 0.09, 0.012), _mat(Color("b0141f"), 0.3), Vector3(0, 0.03, z))
			tube(root, 0.03, 0.07, 0.14, steel, -0.44, 0.03, 0.0, 14)
			muzzle = -0.6
		7:
			# Bullpup flamer: one angular hull with vent slots, the tank
			# built in behind the grip.
			var shell := paint(7, null, 0.27, -1.0)
			hull(root, PackedVector2Array([
				Vector2(0.3, 0.08), Vector2(0.3, -0.11), Vector2(0.14, -0.11), Vector2(0.1, -0.04),
				Vector2(-0.1, -0.04), Vector2(-0.14, -0.07), Vector2(-0.38, -0.06), Vector2(-0.42, 0.0),
				Vector2(-0.38, 0.07), Vector2(0.06, 0.09)]), 0.09, shell, 0.012)
			slab(root, PackedVector2Array([Vector2(-0.03, -0.04), Vector2(0.03, -0.04), Vector2(0.01, -0.15), Vector2(-0.04, -0.15)]), 0.032, _mat(Color("7a4524"), 0.4))
			for z in [-0.18, -0.23, -0.28, -0.33]:
				box(root, Vector3(0.094, 0.04, 0.014), poly, Vector3(0, 0.0, z))
			tube(root, 0.03, 0.05, 0.1, steel, -0.42, 0.02, 0.0, 14)
			muzzle = -0.54
		8:
			# Plasma torch: black hull, gold coils down a long emitter,
			# glowing cell, skeleton stock.
			var black := _mat(Color("0c0c0f"), 0.15, 0.5)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			var cell := _mat(Color("ff7a2e"), 0.3)
			cell.emission_enabled = true
			cell.emission = Color("ff5a10")
			cell.emission_energy_multiplier = 0.6
			_frame(root, PackedVector2Array([Vector2(0.1, 0.05), Vector2(0.3, 0.05), Vector2(0.3, -0.1), Vector2(0.24, -0.1), Vector2(0.1, -0.02)]), 0.03, 0.016, black)
			hull(root, PackedVector2Array([Vector2(0.1, 0.08), Vector2(0.08, -0.04), Vector2(-0.2, -0.04), Vector2(-0.24, 0.02), Vector2(-0.2, 0.09)]), 0.08, paint(8), 0.01)
			_pgrip(root, black, 0.04, -0.03)
			tube(root, 0.03, 0.03, 0.12, cell, -0.04, -0.07, 0.0, 12)
			tube(root, 0.02, 0.02, 0.36, black, -0.2, 0.03)
			_coils(root, gold, 0.03, [-0.26, -0.34, -0.42, -0.5], 0.045)
			tube(root, 0.03, 0.055, 0.08, gold, -0.54, 0.03, 0.0, 14)
			muzzle = -0.64
	root.set_meta("bore", 0.025)
	root.set_meta("muzzle", muzzle)
	return root


# --- grenade launcher, held like a pistol (grip at z 0, bore y ~0.03):
#     flare gun -> sawed-off M79 -> compact -> M79 -> tactical -> revolver
#     -> drum -> bullpup pump -> coil mortar -----------------------------------

static func _gl(grade: int) -> Node3D:
	var root := Node3D.new()
	var body := paint(grade)
	var poly := _mat(Color("1d1e21"), 0.75)
	var steel := _mat(Color("2c2e33"), 0.35, 0.5)
	var glass := _mat(Color("1a2a33"), 0.05, 0.3)
	var wood := _mat(Color(WOOD), 0.7)
	var muzzle := -0.3
	match grade:
		0:
			# Rusty flare pistol: short fat barrel, plain grip.
			tube(root, 0.026, 0.026, 0.2, body, -0.01, 0.03, 0.0, 12)
			box(root, Vector3(0.03, 0.04, 0.06), body, Vector3(0, 0.025, 0.02))
			_pgrip(root, _mat(Color("6e2a1e"), 0.85), 0.01, 0.0, 0.1, 0.03)
			box(root, Vector3(0.03, 0.02, 0.04), _mat(Color("8c8a7a"), 0.95), Vector3(0, -0.04, 0.02))
			muzzle = -0.21
		1:
			# Sawed-off M79: wooden pistol stock stub, fat barrel, ladder
			# sight.
			tube(root, 0.03, 0.03, 0.28, steel, -0.02, 0.03, 0.0, 12)
			slab(root, PackedVector2Array([Vector2(0.06, 0.04), Vector2(-0.02, 0.04), Vector2(-0.01, 0.0), Vector2(0.06, -0.12), Vector2(0.1, -0.1), Vector2(0.06, 0.0)]), 0.032, wood)
			slab(root, PackedVector2Array([Vector2(-0.06, 0.0), Vector2(-0.22, 0.0), Vector2(-0.22, -0.02), Vector2(-0.06, -0.03)]), 0.05, wood)
			box(root, Vector3(0.02, 0.05, 0.01), steel, Vector3(0, 0.08, -0.04))
			muzzle = -0.3
		2:
			# Compact polymer launcher: fat barrel, front vertical grip,
			# folding sight.
			tube(root, 0.03, 0.03, 0.26, body, -0.03, 0.03, 0.0, 12)
			box(root, Vector3(0.05, 0.06, 0.08), body, Vector3(0, 0.02, 0.0))
			_pgrip(root, poly, 0.01, -0.01)
			_vgrip(root, poly, -0.16, 0.0, 0.08)
			box(root, Vector3(0.012, 0.03, 0.02), poly, Vector3(0, 0.07, -0.02))
			muzzle = -0.29
		3:
			# M79 olive: longer barrel, wooden fore-end, leaf sight.
			tube(root, 0.031, 0.031, 0.32, body, -0.03, 0.03, 0.0, 12)
			box(root, Vector3(0.05, 0.06, 0.08), body, Vector3(0, 0.02, 0.0))
			_pgrip(root, wood, 0.01, -0.01)
			slab(root, PackedVector2Array([Vector2(-0.08, 0.0), Vector2(-0.28, 0.0), Vector2(-0.28, -0.025), Vector2(-0.08, -0.035)]), 0.055, wood)
			box(root, Vector3(0.03, 0.05, 0.012), steel, Vector3(0, 0.08, -0.06))
			muzzle = -0.35
		4:
			# Tactical: top rail with holo, light, vertical grip, camo.
			tube(root, 0.031, 0.031, 0.28, body, -0.03, 0.03, 0.0, 12)
			box(root, Vector3(0.05, 0.06, 0.09), poly, Vector3(0, 0.02, 0.0))
			_pgrip(root, poly, 0.01, -0.01)
			box(root, Vector3(0.025, 0.01, 0.2), steel, Vector3(0, 0.066, -0.06))
			_holo(root, poly, glass, -0.02, 0.07)
			_vgrip(root, poly, -0.17, 0.0, 0.08)
			_light(root, poly, -0.2, 0.03, 0.045)
			muzzle = -0.31
		5:
			# Six-shot revolver launcher: big cylinder, barrel ahead, dot.
			tube(root, 0.065, 0.065, 0.12, body, -0.02, 0.01, 0.0, 6)
			tube(root, 0.028, 0.028, 0.2, steel, -0.14, 0.03, 0.0, 12)
			_pgrip(root, poly, 0.01, -0.03)
			box(root, Vector3(0.02, 0.02, 0.2), steel, Vector3(0, 0.08, -0.1))
			_dot(root, poly, -0.06, 0.09)
			_vgrip(root, poly, -0.24, 0.0, 0.07)
			muzzle = -0.34
		6:
			# Crimson drum launcher: twelve-shot drum, long barrel, scope.
			tube(root, 0.075, 0.075, 0.14, _mat(Color("b0141f"), 0.2), -0.02, 0.0, 0.0, 10)
			tube(root, 0.03, 0.03, 0.26, steel, -0.16, 0.03, 0.0, 12)
			box(root, Vector3(0.05, 0.05, 0.08), poly, Vector3(0, 0.02, 0.03))
			_pgrip(root, poly, 0.01, -0.01)
			_scope(root, steel, glass, 0.12, 0.16, 0.016, 0.022, 0.0, 0.075)
			_brake(root, steel, -0.42, 0.03, 0.032, 0.05)
			_vgrip(root, poly, -0.26, 0.0, 0.07)
			muzzle = -0.47
		7:
			# Bullpup pump launcher: angular hull over a tube magazine.
			var shell := paint(7, null, 0.4, -1.0)
			hull(root, PackedVector2Array([Vector2(0.06, 0.08), Vector2(0.06, -0.04), Vector2(-0.34, -0.04), Vector2(-0.37, 0.02), Vector2(-0.34, 0.085), Vector2(-0.04, 0.095)]), 0.085, shell, 0.012)
			slab(root, PackedVector2Array([Vector2(-0.02, -0.04), Vector2(0.03, -0.04), Vector2(0.02, -0.14), Vector2(-0.03, -0.14)]), 0.032, _mat(Color("7a4524"), 0.4))
			tube(root, 0.024, 0.024, 0.2, _mat(Color("7a4524"), 0.4), -0.12, -0.06)
			box(root, Vector3(0.05, 0.045, 0.1), shell, Vector3(0, 0.12, -0.08))
			muzzle = -0.38
		8:
			# Coil mortar: black body, gold coils on a fat barrel.
			var black := _mat(Color("0c0c0f"), 0.15, 0.5)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			hull(root, PackedVector2Array([Vector2(0.06, 0.08), Vector2(0.06, -0.03), Vector2(-0.12, -0.03), Vector2(-0.14, 0.02), Vector2(-0.12, 0.09)]), 0.07, paint(8), 0.01)
			_pgrip(root, black, 0.01, -0.03)
			tube(root, 0.034, 0.034, 0.26, black, -0.1, 0.03, 0.0, 12)
			_coils(root, gold, 0.03, [-0.16, -0.23, -0.3], 0.05)
			box(root, Vector3(0.072, 0.008, 0.18), gold, Vector3(0, 0.092, -0.03))
			muzzle = -0.37
	root.set_meta("muzzle", muzzle)
	root.set_meta("grip_z", 0.01)
	root.set_meta("bore", 0.03)
	return root

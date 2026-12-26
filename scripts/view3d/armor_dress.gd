class_name ArmorDress
extends RefCounted
## Parts built in code on top of the worn armour pieces (HeroLook), so each
## grade has its own silhouette and the back is not a plain slab:
## C hazard suit: air tank on a back frame, hose, regulator, gaiters.
## A steel plate: lamed back plate, gorget, riveted bracers and knee cops,
##   soled sabatons.
## S exo-suit: spine actuator and battery pack, hip and shin pistons.
## SS gilded knight: gold-framed back panel, high collar, flared cuffs,
##   winged knee cops, sun disc.
## SSS prototype: reactor pack with twin thrusters, chest core, thigh
##   plates, amber visor.
## All low-poly primitives (a few hundred triangles per grade), coloured
## like the grade's bag icon. Offsets in metres on a 1.85 m person, model
## rest frame: +Y up, +Z the body's front.

var h: HeroLook


func _init(look: HeroLook) -> void:
	h = look


func add(slot: String, g: int) -> void:
	match slot:
		"armor":
			_torso(g)
			_belt(g)
		"helmet":
			_helmet(g)
		"hands":
			_hands(g)
		"shoulder":
			_shoulder(g)
		"knee":
			_legs(g)
			_poleyn(g)
		"boots":
			_boots(g)
			_shoes(g)


# ---------------------------------------------------------------- materials

func _m(c: String, rough := 0.55, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c)
	m.roughness = rough
	m.metallic = metal
	return m


func _lamp(c: String, energy := 1.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c)
	m.emission_enabled = true
	m.emission = Color(c)
	m.emission_energy_multiplier = energy
	return m


## Each grade's paint, taken from its piece textures.
func _pal(g: int) -> Dictionary:
	match g:
		0:
			return {"a": _m("f06a12", 0.75), "b": _m("b84a0c", 0.8), "d": _m("2a2622", 0.85), "s": _m("c8ccd0", 0.3, 0.3)}
		4:
			return {"a": _m("8a7450", 0.85), "b": _m("4e5634", 0.85), "d": _m("1b1c1f", 0.6), "s": _m("5c6440", 0.85)}
		3:
			return {"a": _m("c9a227", 0.5), "b": _m("4a4f38", 0.75), "d": _m("1d1e1c", 0.7), "s": _m("8a8e92", 0.35, 0.4)}
		5:
			return {"a": _m("c3c7cc", 0.38, 0.35), "b": _m("8e939a", 0.4, 0.35), "d": _m("33363b", 0.5, 0.3), "s": _m("c49a45", 0.3, 0.4)}
		6:
			return {"a": _m("e8e9ea", 0.4), "b": _m("6a6d74", 0.45, 0.2), "d": _m("23252a", 0.5), "s": _lamp("6fd0ff", 1.4)}
		7:
			return {"a": _m("ebe7de", 0.4, 0.1), "b": _m("c49a45", 0.3, 0.45), "d": _m("2c2f35", 0.45, 0.3), "s": _m("1f3fa8", 0.5)}
		8:
			return {"a": _m("b8802e", 0.32, 0.45), "b": _m("34353d", 0.35, 0.4), "d": _m("17171b", 0.45, 0.3), "s": _lamp("ffb347", 1.6)}
	return {}


# ---------------------------------------------------------------- helpers

func _box(p: Node3D, size: Vector3, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	return h._box(size, m, pos, p, rot)


func _cyl(p: Node3D, r: float, ht: float, m: Material, pos: Vector3, rot := Vector3.ZERO, r2 := -1.0, seg := 12) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r if r2 < 0.0 else r2
	c.bottom_radius = r
	c.height = ht
	c.radial_segments = seg
	c.rings = 1
	return h._mesh(c, m, pos, p, rot)


## Part of an open tube round a limb or the torso: arc from -span to +span
## radians round +Z (front) or, with back = true, round -Z.
func _shell(p: Node3D, rx: float, rz: float, ht: float, span: float, m: Material, pos: Vector3, back := false, top := 1.0, rot := Vector3.ZERO) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var c0 := 0.0 if not back else PI
	for i in n:
		var a0 := c0 - span + 2.0 * span * i / n
		var a1 := c0 - span + 2.0 * span * (i + 1) / n
		var b0 := Vector3(sin(a0) * rx, -ht * 0.5, cos(a0) * rz)
		var b1 := Vector3(sin(a1) * rx, -ht * 0.5, cos(a1) * rz)
		var t0 := Vector3(sin(a0) * rx * top, ht * 0.5, cos(a0) * rz * top)
		var t1 := Vector3(sin(a1) * rx * top, ht * 0.5, cos(a1) * rz * top)
		for v in [b0, t0, t1, b0, t1, b1]:
			st.set_normal(Vector3(v.x / rx, 0, v.z / rz).normalized())
			st.add_vertex(v)
	var mesh := st.commit()
	var mi := h._mesh(mesh, m, pos, p, rot)
	var mat := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	return mi


func _rivets(p: Node3D, m: Material, pts: Array) -> void:
	var s := SphereMesh.new()
	s.radius = 0.009
	s.height = 0.012
	s.radial_segments = 6
	s.rings = 2
	for q in pts:
		var mi := h._mesh(s, m, q, p)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


const SIDES := [["Left", 1.0], ["Right", -1.0]]


# ---------------------------------------------------------------- torso

func _torso(g: int) -> void:
	var k := _pal(g)
	if k.is_empty():
		return
	var up := h._part("mixamorig_Spine2", Vector3(0, 0, 0))
	var lo := h._part("mixamorig_Spine1", Vector3(0, 0, 0))
	if up == null or lo == null:
		return
	match g:
		0:
			# F: the scanned worker vest was torn (shirt patches, ragged
			# edges): a clean hi-vis vest instead, bound with dark piping,
			# two silver bands round the waist and two over the shoulders.
			_shell(up, 0.235, 0.2, 0.3, PI, k["a"], Vector3(0, -0.02, 0.035), false, 0.86)
			_shell(lo, 0.228, 0.19, 0.27, PI, k["a"], Vector3(0, -0.07, 0.035), false, 1.03)
			_shell(up, 0.205, 0.175, 0.02, PI, k["d"], Vector3(0, 0.13, 0.035), false, 1.0)
			_shell(lo, 0.236, 0.197, 0.022, PI, k["d"], Vector3(0, -0.205, 0.035), false, 1.0)
			for y in [-0.04, -0.12]:
				_shell(lo, 0.231, 0.193, 0.035, PI, k["s"], Vector3(0, y, 0.035), false, 1.0)
			for sx in [-1.0, 1.0]:
				_box(up, Vector3(0.04, 0.27, 0.012), k["s"], Vector3(0.09 * sx, -0.03, 0.233), Vector3(-0.12, 0, 0))
				_box(up, Vector3(0.04, 0.27, 0.012), k["s"], Vector3(0.09 * sx, -0.03, -0.163), Vector3(0.1, 0, 0))
			_box(up, Vector3(0.016, 0.3, 0.014), k["d"], Vector3(0, -0.03, 0.235), Vector3(-0.12, 0, 0))
			_box(lo, Vector3(0.016, 0.26, 0.014), k["d"], Vector3(0, -0.07, 0.226))
		3:
			# Breathing set: yellow air tank on an olive back frame, black
			# valve and hose to a regulator on the chest, canister belt.
			_box(up, Vector3(0.22, 0.42, 0.03), k["b"], Vector3(0, -0.06, -0.16))
			for y in [0.06, -0.2]:
				_box(up, Vector3(0.26, 0.035, 0.05), k["d"], Vector3(0, y, -0.17))
			_cyl(up, 0.072, 0.4, k["a"], Vector3(0, -0.06, -0.235))
			_cyl(up, 0.074, 0.03, k["d"], Vector3(0, 0.0, -0.235))
			_cyl(up, 0.03, 0.05, k["s"], Vector3(0, -0.285, -0.235))
			_cyl(up, 0.02, 0.04, k["d"], Vector3(0, -0.32, -0.235))
			# Hose from the valve round the right side to the regulator.
			var hose := [Vector3(-0.03, -0.33, -0.225), Vector3(-0.14, -0.32, -0.15), Vector3(-0.2, -0.27, -0.04), Vector3(-0.2, -0.2, 0.1), Vector3(-0.13, -0.1, 0.2), Vector3(-0.07, -0.06, 0.24)]
			for i in hose.size() - 1:
				_link(up, hose[i], hose[i + 1], 0.016, k["d"])
			_box(up, Vector3(0.09, 0.07, 0.05), k["d"], Vector3(-0.06, -0.06, 0.255))
			_cyl(up, 0.022, 0.02, k["a"], Vector3(-0.06, -0.06, 0.285), Vector3(PI / 2, 0, 0))
			# Waist belt with two filter canisters.
			_shell(lo, 0.205, 0.135, 0.05, PI, k["d"], Vector3(0, -0.08, 0.045))
			for sx in [-1.0, 1.0]:
				_cyl(lo, 0.035, 0.07, k["a"], Vector3(0.16 * sx, -0.09, 0.14), Vector3(PI / 2, 0, 0))
		5:
			# Steel back plate in four overlapping lames with gold rivets,
			# a spine ridge; a gorget round the neck. The plate's back is
			# nearly flat, so the lames are flat shingles laid on it.
			var backs := [[0.05, -0.15], [-0.02, -0.16], [-0.09, -0.158], [-0.16, -0.135]]
			for i in backs.size():
				var y: float = backs[i][0]
				var z: float = backs[i][1] - 0.012
				_box(up, Vector3(0.3 - i * 0.015, 0.08, 0.02), k["a"] if i % 2 == 0 else k["b"], Vector3(0, y, z), Vector3(0.18, 0, 0))
				_box(up, Vector3(0.302 - i * 0.015, 0.012, 0.024), k["d"], Vector3(0, y - 0.04, z - 0.006), Vector3(0.18, 0, 0))
				_rivets(up, k["s"], [Vector3(-0.12, y, z - 0.012), Vector3(0.12, y, z - 0.012)])
			_box(up, Vector3(0.03, 0.2, 0.025), k["s"], Vector3(0, -0.04, -0.176))
			_shell(up, 0.12, 0.1, 0.06, PI, k["a"], Vector3(0, 0.2, 0.0), false, 0.85)
			_shell(up, 0.122, 0.102, 0.012, PI, k["s"], Vector3(0, 0.17, 0.0))
		6:
			# Exo spine: five grey actuator blocks down the back and a white
			# battery pack with vent slats and two status lamps.
			for i in 3:
				_box(lo, Vector3(0.065 - i * 0.005, 0.045, 0.06), k["b"], Vector3(0, 0.06 - i * 0.075, -0.13 + i * 0.02))
			_box(up, Vector3(0.28, 0.22, 0.07), k["a"], Vector3(0, -0.0, -0.165))
			_box(up, Vector3(0.2, 0.1, 0.08), k["d"], Vector3(0, -0.13, -0.12))
			for i in 4:
				_box(up, Vector3(0.2, 0.012, 0.01), k["d"], Vector3(0, 0.06 - i * 0.035, -0.202))
			for sx in [-1.0, 1.0]:
				_box(up, Vector3(0.025, 0.03, 0.01), k["s"], Vector3(0.115 * sx, 0.07, -0.202))
				_box(up, Vector3(0.03, 0.2, 0.075), k["b"], Vector3(0.155 * sx, 0.0, -0.16))
			# Hip pistons along the outer thighs.
			for sd_x in SIDES:
				var sd: String = sd_x[0]
				var sx: float = sd_x[1]
				var t := h._part("mixamorig_%sUpLeg" % sd, Vector3.ZERO)
				if t:
					_cyl(t, 0.016, 0.24, k["b"], Vector3(0.1 * sx, -0.16, -0.01))
					_cyl(t, 0.024, 0.12, k["d"], Vector3(0.1 * sx, -0.06, -0.01))
					_box(t, Vector3(0.05, 0.06, 0.07), k["a"], Vector3(0.1 * sx, 0.0, 0.0))
		7:
			# Gilded back: a gold-framed centre panel, a high gold-edged collar,
			# a sun disc on the chest.
			# Over the plain plate: a raised centre panel framed in gold with
			# a gold ridge down the spine and a gold lower rim.
			_box(up, Vector3(0.17, 0.22, 0.022), k["a"], Vector3(0, -0.05, -0.168))
			for sx in [-1.0, 1.0]:
				_box(up, Vector3(0.014, 0.22, 0.026), k["b"], Vector3(0.085 * sx, -0.05, -0.168))
			_box(up, Vector3(0.184, 0.014, 0.026), k["b"], Vector3(0, 0.06, -0.162))
			_box(up, Vector3(0.03, 0.22, 0.03), k["b"], Vector3(0, -0.05, -0.18))
			_box(up, Vector3(0.3, 0.025, 0.03), k["b"], Vector3(0, -0.17, -0.15))
			_shell(up, 0.13, 0.095, 0.1, 1.7, k["a"], Vector3(0, 0.2, 0.0), true, 0.85)
			_shell(up, 0.112, 0.082, 0.015, 1.7, k["b"], Vector3(0, 0.25, 0.0), true, 1.0)
			var sun := Vector3(0, -0.04, 0.255)
			_cyl(up, 0.045, 0.012, k["b"], sun, Vector3(PI / 2, 0, 0))
			for i in 8:
				var a := TAU * i / 8.0
				_box(up, Vector3(0.012, 0.04, 0.008), k["b"], Vector3(cos(a), sin(a), 0) * 0.064 + sun, Vector3(0, 0, a - PI / 2))
		8:
			# Reactor pack: gunmetal housing with gold edges, twin thrusters
			# angled out at the bottom, a small amber core; chest core disc.
			_box(up, Vector3(0.26, 0.28, 0.09), k["b"], Vector3(0, 0.0, -0.175))
			_box(up, Vector3(0.18, 0.1, 0.09), k["d"], Vector3(0, -0.15, -0.125))
			_box(up, Vector3(0.27, 0.02, 0.095), k["a"], Vector3(0, 0.14, -0.175))
			_box(up, Vector3(0.18, 0.12, 0.03), k["d"], Vector3(0, 0.02, -0.225))
			_cyl(up, 0.035, 0.012, k["s"], Vector3(0, 0.02, -0.242), Vector3(PI / 2, 0, 0), -1.0, 10)
			for sx in [-1.0, 1.0]:
				var at := Vector3(0.1 * sx, -0.17, -0.19)
				var rot := Vector3(0.25, 0, -0.3 * sx)
				_cyl(up, 0.05, 0.16, k["a"], at, rot, 0.04)
				var nz := _cyl(up, 0.045, 0.04, k["d"], at + Vector3(-0.025 * sx, -0.09, -0.02), rot, 0.055)
				_cyl(up, 0.032, 0.01, k["s"], at + Vector3(-0.03 * sx, -0.11, -0.025), rot, -1.0, 10)
				nz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var core := Vector3(0, -0.02, 0.25)
			_cyl(up, 0.05, 0.02, k["a"], core, Vector3(PI / 2, 0, 0), -1.0, 14)
			_cyl(up, 0.03, 0.024, k["s"], core, Vector3(PI / 2, 0, 0), -1.0, 10)
			# Thigh plates, gunmetal with a gold edge.
			for sd_x in SIDES:
				var sd: String = sd_x[0]
				var sx: float = sd_x[1]
				var t := h._part("mixamorig_%sUpLeg" % sd, Vector3.ZERO)
				if t:
					_shell(t, 0.105, 0.1, 0.2, 1.3, k["b"], Vector3(0.01 * sx, -0.17, 0.0), false, 1.05, Vector3(0, 0.5 * sx, 0))
					_shell(t, 0.107, 0.102, 0.02, 1.3, k["a"], Vector3(0.01 * sx, -0.07, 0.0), false, 1.0, Vector3(0, 0.5 * sx, 0))


## Thin rod between two points (hoses, struts).
func _link(p: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var d := b - a
	var mi := _cyl(p, r, d.length() + r, m, (a + b) * 0.5, Vector3.ZERO, -1.0, 6)
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	mi.basis = Basis(x, y, x.cross(y))


# ---------------------------------------------------------------- legs

## Shin bone: origin at the knee, the shin runs down -Y.
func _legs(g: int) -> void:
	var k := _pal(g)
	if not g in [3, 6, 8]:
		return
	# The knee pad covers only the front: a back-of-knee guard closes the
	# gap down to the boot shaft (the hero's leg and strap clip showed).
	for sd_x in SIDES:
		var sd: String = sd_x[0]
		var sx: float = sd_x[1]
		var l := h._part("mixamorig_%sLeg" % sd, Vector3.ZERO)
		if l == null:
			continue
		var col: Material = k["d"] if g == 3 else k["a"] if g == 6 else k["b"]
		_shell(l, 0.105, 0.135, 0.17, 1.75, col, Vector3(0.01 * sx, 0.03, 0.0), true, 1.08)
		_shell(l, 0.107, 0.137, 0.02, 1.75, k["a"] if g != 6 else k["b"], Vector3(0.01 * sx, -0.045, 0.0), true, 1.0)
		if g == 6:
			# Knee actuator on the outer side.
			_cyl(l, 0.028, 0.03, k["b"], Vector3(0.115 * sx, 0.02, 0.0), Vector3(0, 0, PI / 2), -1.0, 10)
		elif g == 8:
			_box(l, Vector3(0.03, 0.08, 0.06), k["a"], Vector3(0.115 * sx, 0.03, -0.02))


func _boots(g: int) -> void:
	var k := _pal(g)
	if not g in [3, 5, 6, 7, 8]:
		return
	if g in [3, 6, 8]:
		# The soldier's boot shaft is open at the back: close it with a
		# calf plate (the hero's leg and its strap clip showed there).
		for sd_x in SIDES:
			var sd: String = sd_x[0]
			var sx: float = sd_x[1]
			var l := h._part("mixamorig_%sLeg" % sd, Vector3.ZERO)
			if l == null:
				continue
			# Shaped like a calf: full just under the knee, narrowing to the
			# ankle (a straight tube read as a drainpipe from behind).
			_shell(l, 0.1, 0.128, 0.13, 1.75, k["a"], Vector3(0.01 * sx, -0.095, 0.0), true, 0.93)
			_shell(l, 0.086, 0.108, 0.2, 1.75, k["a"], Vector3(0.01 * sx, -0.26, 0.01), true, 1.19)
			_shell(l, 0.089, 0.111, 0.022, 1.75, k["d"] if g != 6 else k["b"], Vector3(0.01 * sx, -0.345, 0.01), true, 1.0)
		return
	if not (g == 5 or g == 7):
		return
	# Plate sabatons read as bare feet: a dark sole with a heel block, and a
	# raised instep plate with a trim edge.
	for sd_x in SIDES:
		var sd: String = sd_x[0]
		var sx: float = sd_x[1]
		var f := h._part("mixamorig_%sFoot" % sd, Vector3.ZERO)
		if f == null:
			continue
		var cx := 0.015 * sx
		_box(f, Vector3(0.135, 0.028, 0.35), k["d"], Vector3(cx, -0.135, 0.075))
		_box(f, Vector3(0.11, 0.035, 0.08), k["d"], Vector3(cx, -0.115, -0.06))
		# Instep: a narrow steel strap with a trim edge, not a wide plank.
		_box(f, Vector3(0.07, 0.012, 0.13), k["b"], Vector3(cx, -0.06, 0.11), Vector3(0.41, 0, 0))
		_box(f, Vector3(0.105, 0.02, 0.016), k["s"] if g == 5 else k["b"], Vector3(cx, -0.025, 0.04), Vector3(0.41, 0, 0))


## S and SSS: a waist belt over the torso piece's saw-tooth lower edge.
func _belt(g: int) -> void:
	if not (g == 6 or g == 8):
		return
	var k := _pal(g)
	# On the hips (it sits at the hip joint): on the spine it swung out
	# behind the body when crouching.
	var lo := h._part("mixamorig_Hips", Vector3.ZERO)
	if lo == null:
		return
	_shell(lo, 0.2, 0.16, 0.07, PI, k["d"], Vector3(0, 0.01, 0.02), false, 1.04)
	_shell(lo, 0.202, 0.162, 0.015, PI, k["b"] if g == 6 else k["a"], Vector3(0, 0.04, 0.02), false, 1.0)
	_box(lo, Vector3(0.07, 0.05, 0.02), k["b"] if g == 6 else k["a"], Vector3(0, 0.01, 0.185))
	_box(lo, Vector3(0.035, 0.018, 0.01), k["s"], Vector3(0, 0.01, 0.196))
	# A waist guard on the lowest spine bone hides the torso plate's ragged
	# lower edge, which opened above the belt when crouching.
	var sp := h._part("mixamorig_Spine", Vector3.ZERO)
	if sp != null:
		_shell(sp, 0.185, 0.15, 0.3, PI, k["d"], Vector3(0, -0.01, 0.02), false, 1.14)
		_shell(sp, 0.21, 0.172, 0.014, PI, k["b"] if g == 6 else k["a"], Vector3(0, 0.135, 0.02), false, 1.0)


## S and SSS share the helmet model: S gets a blue visor slit and an
## antenna, SSS a wide amber visor band.
func _helmet(g: int) -> void:
	var k := _pal(g)
	if not g in [3, 5, 6, 7, 8]:
		return
	var hd := h._part("mixamorig_Head", Vector3.ZERO)
	if hd == null:
		return
	# Neck seal: a collar ring joins the helmet to the torso piece, so the
	# bare neck no longer shows under the shell.
	var nk := h._part("mixamorig_Neck", Vector3.ZERO)
	if nk:
		_shell(nk, 0.085, 0.08, 0.1, PI, k["d"], Vector3(0, 0.02, 0.005), false, 0.92)
		_shell(nk, 0.088, 0.083, 0.018, PI, k["b"] if g != 7 else k["b"], Vector3(0, -0.025, 0.005), false, 1.0)
	if not (g == 6 or g == 8):
		return
	if g == 6:
		_shell(hd, 0.112, 0.162, 0.024, 0.8, k["s"], Vector3(0, 0.098, 0.0))
		_cyl(hd, 0.006, 0.12, k["b"], Vector3(-0.11, 0.24, -0.06), Vector3(0, 0, 0.15), -1.0, 6)
	else:
		_shell(hd, 0.118, 0.163, 0.045, 0.95, k["d"], Vector3(0, 0.098, 0.0))
		_shell(hd, 0.12, 0.166, 0.018, 0.9, k["s"], Vector3(0, 0.098, 0.0))


## Forearm guards, a different shape at each grade (the gloves share two
## models): C rubber cuffs, A riveted bracer, S white plate with a lamp,
## SS flared gold-rimmed cuff, SSS gold-edged gauntlet with an amber lamp.
func _hands(g: int) -> void:
	var k := _pal(g)
	if not g in [3, 4, 5, 6, 7, 8]:
		return
	for sd_x in SIDES:
		var sd: String = sd_x[0]
		var sx: float = sd_x[1]
		var f := h._part("mixamorig_%sForeArm" % sd, Vector3.ZERO)
		if f == null:
			continue
		var along := Vector3(0, 0, -PI / 2 * sx)
		match g:
			3:
				_cyl(f, 0.075, 0.06, k["a"], Vector3(0.2 * sx, 0, 0.005), along, 0.07, 12)
				_cyl(f, 0.077, 0.015, k["d"], Vector3(0.23 * sx, 0, 0.005), along, -1.0, 12)
			4:
				# B shares D's gloves: a tan padded bracer with two straps.
				_cyl(f, 0.068, 0.1, k["a"], Vector3(0.2 * sx, 0, 0.0), along, 0.064, 12)
				for x in [0.165, 0.235]:
					_cyl(f, 0.071, 0.016, k["b"], Vector3(x * sx, 0, 0.0), along, -1.0, 12)
			5:
				_cyl(f, 0.07, 0.12, k["a"], Vector3(0.19 * sx, 0, 0.0), along, 0.062, 12)
				for i in 4:
					var a := TAU * i / 4.0 + 0.6
					_rivets(f, k["s"], [Vector3(0.15 * sx, sin(a) * 0.068, cos(a) * 0.068)])
				_cyl(f, 0.072, 0.012, k["s"], Vector3(0.245 * sx, 0, 0.0), along, -1.0, 12)
			6:
				_guard(f, sx, 0.075, 0.095, 0.13, 1.2, k["a"])
				_box(f, Vector3(0.03, 0.012, 0.03), k["s"], Vector3(0.2 * sx, 0.078, 0.0))
			7:
				_cyl(f, 0.065, 0.1, k["a"], Vector3(0.21 * sx, 0, 0.0), along, 0.09, 14)
				_cyl(f, 0.092, 0.014, k["b"], Vector3(0.262 * sx, 0, 0.0), along, -1.0, 14)
			8:
				_guard(f, sx, 0.075, 0.098, 0.14, 1.35, k["b"])
				_guard(f, sx, 0.077, 0.1, 0.02, 1.35, k["a"], 0.25)
				_guard(f, sx, 0.077, 0.1, 0.02, 1.35, k["a"], 0.13)
				_cyl(f, 0.016, 0.012, k["s"], Vector3(0.19 * sx, 0.08, 0.0), Vector3.ZERO, -1.0, 10)


## Curved guard on top of a forearm (T-pose +X along the arm, +Y on top):
## an arc of radius r round the arm, ln long, centred at x0 along it.
func _guard(f: Node3D, sx: float, ry: float, rz: float, ln: float, span: float, m: Material, x0 := 0.19) -> void:
	var mi := _shell(f, rz, ry, ln, span, m, Vector3(x0 * sx, 0, 0))
	mi.basis = Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))


## A and SS knee cops: A a riveted steel dome, SS a gold-rimmed cop with a
## fan wing on the outer side.
func _poleyn(g: int) -> void:
	if not (g == 5 or g == 7):
		return
	var k := _pal(g)
	for sd_x in SIDES:
		var sd: String = sd_x[0]
		var sx: float = sd_x[1]
		var l := h._part("mixamorig_%sLeg" % sd, Vector3.ZERO)
		if l == null:
			continue
		# A pointed cop (a keel down its middle, a lame under it), not a
		# round ball; SS adds a gold rim and a fan wing on the outer side.
		var at := Vector3(-0.028 * sx, -0.02, 0.118)
		_shell(l, 0.07, 0.045, 0.1, 1.2, k["a"], at + Vector3(0, 0, -0.05), false, 0.7)
		_shell(l, 0.075, 0.05, 0.035, 1.2, k["b"] if g == 5 else k["a"], at + Vector3(0, -0.07, -0.05), false, 0.95)
		if g == 5:
			_rivets(l, k["s"], [at + Vector3(0.045, -0.07, -0.022), at + Vector3(-0.045, -0.07, -0.022)])
		else:
			_shell(l, 0.077, 0.052, 0.012, 1.2, k["b"], at + Vector3(0, -0.09, -0.05), false, 1.0)
			_box(l, Vector3(0.01, 0.1, 0.07), k["b"], at + Vector3(-0.07 * sx, 0.0, -0.06), Vector3(0, 0.5 * sx, 0))


## Shoulders that share a model get their own outline: S a raised white
## top plate in two lames, A three riveted steel lames over the knight
## flange (it showed as thin blades), SS one wide gold cap with a ridge.
func _shoulder(g: int) -> void:
	var k := _pal(g)
	if not g in [5, 6, 7]:
		return
	for sd_x in SIDES:
		var sd: String = sd_x[0]
		var sx: float = sd_x[1]
		var a := h._part("mixamorig_%sArm" % sd, Vector3.ZERO)
		if a == null:
			continue
		match g:
			6:
				# S: a stepped hard cap with a blue lamp strip.
				_box(a, Vector3(0.1, 0.03, 0.16), k["a"], Vector3(0.02 * sx, 0.1, 0.0))
				_box(a, Vector3(0.06, 0.02, 0.13), k["b"], Vector3(0.02 * sx, 0.122, 0.0))
				_box(a, Vector3(0.012, 0.008, 0.1), k["s"], Vector3(-0.02 * sx, 0.133, 0.0))
			5:
				# A: a riveted steel dome over the flange, two lames below.
				h._sphere(0.15, 0.15, k["a"], Vector3(0.05 * sx, 0.07, 0.0), a, Vector3(0.85, 0.6, 1.08))
				for l in [[0.15, 0.13, 0.055], [0.21, 0.115, 0.045]]:
					h._sphere(l[1], l[1], k["b"], Vector3(l[0] * sx, l[2] - 0.01, 0.0), a, Vector3(0.3, 0.4, 0.95))
				_rivets(a, k["s"], [Vector3(0.05 * sx, 0.118, 0.05), Vector3(0.05 * sx, 0.118, -0.05), Vector3(0.05 * sx, 0.12, 0.0)])
			7:
				# SS: one wide dome with a gold rim and gold boss.
				h._sphere(0.15, 0.15, k["a"], Vector3(0.07 * sx, 0.045, 0.0), a, Vector3(1.0, 0.8, 1.05))
				h._sphere(0.156, 0.156, k["b"], Vector3(0.07 * sx, 0.035, 0.0), a, Vector3(1.0, 0.6, 1.05))
				_box(a, Vector3(0.2, 0.02, 0.025), k["b"], Vector3(0.07 * sx, 0.106, 0.0))


## Shoes that share a model: C a thick black tread and yellow toe cap, S a
## grey ankle ring with a lamp, SSS a gunmetal shin guard and heel jet,
## A toe-cap ridges, SS a gold cuff and ankle wings.
func _shoes(g: int) -> void:
	var k := _pal(g)
	if not g in [3, 5, 6, 7, 8]:
		return
	for sd_x in SIDES:
		var sd: String = sd_x[0]
		var sx: float = sd_x[1]
		var f := h._part("mixamorig_%sFoot" % sd, Vector3.ZERO)
		var l := h._part("mixamorig_%sLeg" % sd, Vector3.ZERO)
		if f == null or l == null:
			continue
		var cx := 0.015 * sx
		match g:
			3:
				_box(f, Vector3(0.14, 0.035, 0.36), k["d"], Vector3(cx, -0.13, 0.08))
				_box(f, Vector3(0.115, 0.05, 0.07), k["a"], Vector3(cx, -0.09, 0.215))
			6:
				_shell(l, 0.098, 0.12, 0.05, PI, k["b"], Vector3(0.01 * sx, -0.35, 0.005), false, 1.0)
				_box(l, Vector3(0.03, 0.02, 0.01), k["s"], Vector3(0.01 * sx, -0.35, 0.128))
			8:
				_shell(l, 0.095, 0.125, 0.24, 0.75, k["b"], Vector3(0.01 * sx, -0.2, 0.005), false, 1.06)
				_shell(l, 0.1, 0.13, 0.02, 0.75, k["a"], Vector3(0.01 * sx, -0.08, 0.005), false, 1.0)
				_cyl(f, 0.025, 0.05, k["b"], Vector3(cx, -0.06, -0.11), Vector3(-PI / 2, 0, 0), 0.032, 10)
				_cyl(f, 0.018, 0.006, k["s"], Vector3(cx, -0.06, -0.137), Vector3(-PI / 2, 0, 0), -1.0, 10)
			5:
				for i in 3:
					_box(f, Vector3(0.1 - i * 0.01, 0.012, 0.014), k["b"], Vector3(cx, -0.07 - i * 0.012, 0.16 + i * 0.03), Vector3(0.41, 0, 0))
			7:
				_shell(l, 0.1, 0.122, 0.03, PI, k["b"], Vector3(0.01 * sx, -0.07, 0.005), false, 1.0)
				_box(f, Vector3(0.008, 0.07, 0.06), k["b"], Vector3(cx + 0.07 * sx, 0.0, -0.02), Vector3(0, 0.3 * sx, 0))

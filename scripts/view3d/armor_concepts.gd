class_name ArmorConcepts
extends RefCounted
## Concept suits for the armour redesign (2026-12-26): undersuit colour +
## plates grown from the skin (ArmorShell). Coordinates: the survivor's
## bind (T) pose in metres, +Y up, +Z front, +X the figure's left.


static func _body(hero: Node3D) -> MeshInstance3D:
	for n in hero.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh and mi.mesh.get_surface_count() >= 2:
			return mi
	return null


# ---------------------------------------------------------------- shapes

static func box(c: Vector3, h: Vector3, r := 0.0) -> Callable:
	return func(p: Vector3) -> float:
		var q := (p - c).abs() - h
		return Vector3(maxf(q.x, 0), maxf(q.y, 0), maxf(q.z, 0)).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0) - r


## Mirrored to both sides (c.x > 0 given for the figure's left).
static func pair(f: Callable) -> Callable:
	return func(p: Vector3) -> float:
		return f.call(Vector3(absf(p.x), p.y, p.z))


static func cut(f: Callable, g: Callable) -> Callable:
	return func(p: Vector3) -> float:
		return maxf(f.call(p), -g.call(p))


static func both(f: Callable, g: Callable) -> Callable:
	return func(p: Vector3) -> float:
		return maxf(f.call(p), g.call(p))


static func any(f: Callable, g: Callable) -> Callable:
	return func(p: Vector3) -> float:
		return minf(f.call(p), g.call(p))


## Half space: n.p > d is outside... keeps the side where (p - o).n < 0.
static func half(o: Vector3, n: Vector3) -> Callable:
	return func(p: Vector3) -> float:
		return (p - o).dot(n)


# ---------------------------------------------------------------- suits

static func dress(hero: Node3D, concept: String, grade: int) -> void:
	var body := _body(hero)
	if body == null:
		return
	var s: Dictionary
	match concept:
		"b":
			s = _suit_b(grade)
		"c":
			s = _suit_c(grade)
		_:
			s = _suit_a(grade)
	# Undersuit: the clothes texture tinted to the suit's base colour.
	var src := body.mesh.surface_get_material(0) as BaseMaterial3D
	var m0 := src.duplicate() as BaseMaterial3D
	m0.albedo_color = s["under"] if not "dbg" in OS.get_cmdline_user_args() else Color(0, 1, 0)
	body.set_surface_override_material(0, m0)
	# The model's own gear (vest, pouches, helmet) goes; only the boots stay.
	var prep := ArmorBase.prepare(body.mesh as ArrayMesh)
	body.mesh = prep["closed" if s.get("closed", false) else "body"]
	# Torso undersuit: the same cloth as the sleeves, mapped by position
	# (the new torso has no UVs).
	var um := m0.duplicate() as BaseMaterial3D
	um.uv1_triplanar = true
	um.uv1_world_triplanar = false
	um.uv1_scale = Vector3(2.2, 2.2, 2.2)
	body.set_surface_override_material(2, um)
	var hood := StandardMaterial3D.new()
	hood.albedo_color = s.get("shirt", Color(0.2, 0.2, 0.2)).darkened(0.2)
	hood.roughness = 0.9
	body.set_surface_override_material(3, hood)
	if body.mesh.get_surface_count() > 4:
		body.set_surface_override_material(4, m0)
	# Boots and gloves (gear surface) in the suit's colour.
	var gear_src := body.mesh.surface_get_material(1) as BaseMaterial3D
	if gear_src:
		var gm1 := gear_src.duplicate() as BaseMaterial3D
		gm1.albedo_color = s.get("boot", Color(0.8, 0.8, 0.8))
		body.set_surface_override_material(1, gm1)
	# A fitted combat shirt over the torso first: the model's own vest
	# folds and straps sat on the skin and showed between the plates.
	var base := [{"f": both(box(Vector3(0, 1.27, 0), Vector3(0.23, 0.2, 0.3), 0.0), pair(half(Vector3(0.2, 1.4, 0), Vector3(1, 0.5, 0).normalized()))), "gap": 0.0, "t": 0.012, "lift": 0.004, "smooth": 12, "bevel": 1.0, "fab": true,
		"col": s.get("shirt", Color(0.2, 0.2, 0.2)) if not "dbg" in OS.get_cmdline_user_args() else Color(1, 0, 0), "rim": s.get("shirt", Color(0.2, 0.2, 0.2))}]
	if "bare" in OS.get_cmdline_user_args():
		return
	if "dbg2" in OS.get_cmdline_user_args():
		var hue := 0.0
		for p in s["plates"]:
			p["col"] = Color.from_hsv(hue, 0.9, 0.9)
			hue = fmod(hue + 0.13, 1.0)
	# One mesh per (skin source, finish): head plates grow from the smooth
	# helmet shell, the rest from the body.
	var groups := {}
	for p in s["plates"]:
		if p.get("fab", false) and not p.has("edge"):
			p["edge"] = p["col"]
		var kind := "lit" if p.get("glow", false) else "cloth" if p.get("fab", false) else "solid"
		var on: String = "head" if p.get("head", false) else p.get("on", "torso" if _on_torso(p["f"]) else "limb")
		var key := on + "_" + kind
		if not groups.has(key):
			groups[key] = []
		groups[key].append(p)
	for key in groups:
		var mi := MeshInstance3D.new()
		var src_mesh: ArrayMesh = prep[key.get_slice("_", 0)]
		mi.mesh = ArmorShell.build(src_mesh, 0, groups[key])
		var m := ArmorShell.fabric() if key.ends_with("cloth") else ArmorShell.material(s.get("rough", 0.5), s.get("metal", 0.2))
		if key.ends_with("lit"):
			m.emission_enabled = true
			m.emission = s.get("glowcol", Color("4fd8ff"))
			m.emission_energy_multiplier = 1.6
		mi.material_override = m
		mi.skin = body.skin
		body.get_parent().add_child(mi)
		mi.skeleton = mi.get_path_to(body.get_node(body.skeleton))
	if s.get("nvg", 0) > 0:
		_nvg(body.get_node(body.skeleton) as Skeleton3D, int(s["nvg"]), s)


## Night vision on a helmet mount: 2 (dual) or 4 (quad) tubes with lit
## lenses, flipped down over the eyes.
static func _nvg(sk: Skeleton3D, tubes: int, s: Dictionary) -> void:
	var ba := BoneAttachment3D.new()
	ba.bone_name = "mixamorig_Head"
	sk.add_child(ba)
	var rest := sk.get_bone_global_rest(sk.find_bone("mixamorig_Head"))
	var root := Node3D.new()
	root.transform = rest.affine_inverse()
	ba.add_child(root)
	var body := StandardMaterial3D.new()
	body.albedo_color = Color("1a1b1d")
	body.roughness = 0.5
	body.metallic = 0.4
	var lens := StandardMaterial3D.new()
	lens.albedo_color = s.get("lens", Color("3dff6a"))
	lens.emission_enabled = true
	lens.emission = lens.albedo_color
	lens.emission_energy_multiplier = 2.0
	var mount := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.035, 0.03)
	mount.mesh = bm
	mount.material_override = body
	mount.position = Vector3(0, 1.72, 0.14)
	mount.rotation.x = -0.5
	root.add_child(mount)
	var xs := [-0.032, 0.032] if tubes == 2 else [-0.05, -0.018, 0.018, 0.05]
	for x in xs:
		var tb := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.016
		cm.bottom_radius = 0.018
		cm.height = 0.06
		cm.radial_segments = 10
		cm.rings = 1
		tb.mesh = cm
		tb.material_override = body
		var outer: bool = tubes == 4 and absf(x) > 0.03
		tb.position = Vector3(x, 1.665, 0.165)
		tb.rotation = Vector3(PI / 2 - 0.15, 0, (0.25 if x > 0 else -0.25) if outer else 0.0)
		root.add_child(tb)
		var ln := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.013
		lm.bottom_radius = 0.013
		lm.height = 0.004
		lm.radial_segments = 10
		lm.rings = 1
		ln.mesh = lm
		ln.material_override = lens
		ln.position = tb.position + Vector3(0, -0.004, 0.031)
		ln.rotation = tb.rotation
		root.add_child(ln)


static func _keep_boots(src: ArrayMesh, tint: Color) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var mat := src.surface_get_material(si)
		if si == 1:
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				if (v[idx[t]].y + v[idx[t + 1]].y + v[idx[t + 2]].y) / 3.0 < 0.2:
					keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
			arr[Mesh.ARRAY_INDEX] = keep
			var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			bm.albedo_color = tint
			mat = bm
		var flags := src.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		out.surface_set_material(si, mat)
	return out


# Body landmarks (bind pose): chest front z ~0.12 at y 1.3, back z -0.14;
# shoulder joint x 0.19 y 1.43, elbow x 0.44, wrist x 0.68 (arm along +X);
# hips y 0.95, knee y 0.48, ankle y 0.12, leg x ~0.12; head centre y 1.66.

static func front(z := 0.0) -> Callable:
	return half(Vector3(0, 0, z), Vector3(0, 0, -1))


static func back(z := 0.0) -> Callable:
	return half(Vector3(0, 0, z), Vector3(0, 0, 1))


## Chest/back plate with clipped top corners (a carrier plate's cut).
static func plate(y: float, hw: float, hh: float, z_side: float, is_front: bool) -> Callable:
	var b := box(Vector3(0, y, 0), Vector3(hw, hh, 0.3), 0.03)
	var corners := pair(half(Vector3(hw - 0.05, y + hh, 0), Vector3(0.7, 0.7, 0).normalized()))
	return both(both(b, corners), front(z_side) if is_front else back(-z_side))


## Torso plates grow from the closed torso only, limb plates from the
## clothes only: a plate taken from both had two layers that crossed at the
## shoulder and read as torn edges. Decided by where the outline's inside
## lies on a coarse grid of the body.
static func _on_torso(f: Callable) -> bool:
	var torso := 0
	var limb := 0
	for x in range(-70, 71, 4):
		for y in range(0, 190, 3):
			for z in range(-16, 22, 4):
				var p := Vector3(x, y, z) * 0.01
				if f.call(p) < 0.0:
					var on_torso := absf(p.x) < 0.17 and p.y > 1.0 and p.y < 1.56
					if on_torso:
						torso += 1
					else:
						limb += 1
	return torso > limb


## Smooth union / intersection (k = blend radius in metres).
static func smin(f: Callable, g: Callable, k: float) -> Callable:
	return func(p: Vector3) -> float:
		var a: float = f.call(p)
		var b: float = g.call(p)
		var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
		return lerpf(b, a, h) - k * h * (1.0 - h)


static func smax(f: Callable, g: Callable, k: float) -> Callable:
	return func(p: Vector3) -> float:
		var a: float = f.call(p)
		var b: float = g.call(p)
		var h := clampf(0.5 - 0.5 * (b - a) / k, 0.0, 1.0)
		return lerpf(b, a, h) + k * h * (1.0 - h)


static func everything() -> Callable:
	return func(_p: Vector3) -> float:
		return -1.0


# Head shell (ArmorBase "head"): centre (0, 1.675, 0.012), radii x 0.104,
# y 0.108, z 0.112. Eyes ~1.657, brow ~1.69, ears at |x| 0.1, y 1.63.

## Helmet cut from the head shell: open face below `brow`, back edge at
## `nape`; `ears` cuts the sides high (a high-cut helmet).
static func helmet(brow: float, nape: float, ears: bool) -> Callable:
	var face := both(half(Vector3(0, 0, 0.035), Vector3(0, 0, -1)), half(Vector3(0, brow, 0), Vector3(0, 1, 0)))
	var h := smax(everything(), _neg(face), 0.015)
	h = smax(h, half(Vector3(0, nape, 0), Vector3(0, -1, 0)), 0.01)
	if ears:
		var ear := pair(both(both(half(Vector3(0.06, 0, 0), Vector3(-1, 0, 0)), half(Vector3(0, brow - 0.025, 0), Vector3(0, 1, 0))), half(Vector3(0, 0, -0.045), Vector3(0, 0, -1))))
		h = smax(h, _neg(ear), 0.02)
	return h


static func _neg(f: Callable) -> Callable:
	return func(p: Vector3) -> float:
		return -f.call(p)


static func band(y0: float, y1: float) -> Callable:
	return both(half(Vector3(0, y1, 0), Vector3(0, 1, 0)), half(Vector3(0, y0, 0), Vector3(0, -1, 0)))


## Concept A: special-ops kit that gets better: soft carrier -> loaded
## carrier + high-cut helmet + NVG -> full hard armour, mandible, quad NVG.
static func _suit_a(g: int) -> Dictionary:
	var P := []
	# Plate carrier (every grade): shooter's-cut front + back plate,
	# cummerbund round the sides, shoulder straps over the top.
	var car: Color = [Color("6f6248"), Color("3d4436"), Color("232527")][g]
	var car_dk: Color = car.darkened(0.45)
	var hard: Color = [Color("4a4f45"), Color("2e3134"), Color("3b3f44")][g]
	var acc := Color("e07020")
	P.append({"f": plate(1.29, 0.13, 0.15, 0.0, true), "t": 0.036, "fab": true, "col": car, "rim": car_dk})
	P.append({"f": plate(1.29, 0.13, 0.15, -0.03, false), "t": 0.03, "fab": true, "col": car, "rim": car_dk})
	P.append({"f": box(Vector3(0, 1.15, 0), Vector3(0.3, 0.065, 0.3), 0.0), "t": 0.014, "lift": 0.004, "fab": true, "col": car.darkened(0.12), "rim": car_dk})
	P.append({"f": pair(box(Vector3(0.095, 1.5, 0), Vector3(0.032, 0.09, 0.3), 0.01)), "t": 0.016, "lift": 0.004, "fab": true, "col": car, "rim": car_dk})
	# Knee pads (every grade), harder and bigger with grade.
	P.append({"f": pair(both(box(Vector3(0.13, 0.47, 0.05), Vector3(0.05 + g * 0.006, 0.055 + g * 0.006, 0.1), 0.02), front(0.025))), "t": 0.026 + g * 0.005, "col": hard, "rim": hard.darkened(0.5)})
	match g:
		0:
			# Bump helmet: plain, high-cut, no kit on it.
			P.append({"f": helmet(1.69, 1.6, true), "head": true, "t": 0.014, "lift": 0.002, "col": Color("6a6450"), "rim": Color("3a372c")})
			return {"under": Color(0.5, 0.52, 0.44), "boot": Color(0.78, 0.68, 0.52), "shirt": Color("525a44"), "plates": P, "rough": 0.8, "metal": 0.0}
		1:
			# Triple rifle-mag pouch + radio pouch, elbow pads, high-cut
			# helmet with side rails and a dual NVG.
			for x in [-0.07, 0.0, 0.07]:
				P.append({"f": box(Vector3(x, 1.2, 0.3), Vector3(0.03, 0.05, 0.3), 0.008), "lift": 0.042, "t": 0.026, "fab": true, "col": car.lightened(0.06), "rim": car_dk})
			P.append({"f": both(box(Vector3(0, 1.27, -0.3), Vector3(0.07, 0.09, 0.3), 0.015), back(0.0)), "lift": 0.036, "t": 0.03, "fab": true, "col": car, "rim": car_dk})
			P.append({"f": pair(both(box(Vector3(0.44, 1.41, -0.3), Vector3(0.032, 0.05, 0.3), 0.02), back(-0.02))), "t": 0.022, "col": hard, "rim": hard.darkened(0.5)})
			P.append({"f": helmet(1.692, 1.595, true), "head": true, "t": 0.02, "lift": 0.002, "col": Color("2f3335"), "rim": Color("17191a")})
			P.append({"f": pair(both(box(Vector3(0.11, 1.675, 0.0), Vector3(0.05, 0.011, 0.05), 0.004), half(Vector3(0.07, 0, 0), Vector3(-1, 0, 0)))), "head": true, "t": 0.01, "lift": 0.021, "col": Color("1d1f21"), "rim": Color("0f1011"), "gap": 0.0})
			return {"under": Color(0.4, 0.42, 0.38), "boot": Color(0.36, 0.36, 0.34), "shirt": Color("3a3f35"), "plates": P, "rough": 0.65, "metal": 0.1, "nvg": 2, "lens": Color("49ff7a")}
		_:
			# Hard armour over the carrier: collar, two-lame pauldrons,
			# forearm guards, thigh + shin plates, a mandible helmet, quad NVG.
			for x in [-0.07, 0.0, 0.07]:
				P.append({"f": box(Vector3(x, 1.2, 0.3), Vector3(0.03, 0.05, 0.3), 0.008), "lift": 0.042, "t": 0.024, "col": hard, "rim": Color("17181a")})
			P.append({"f": both(box(Vector3(0, 1.36, 0.3), Vector3(0.1, 0.05, 0.3), 0.02), front(0.0)), "lift": 0.042, "t": 0.012, "col": hard, "rim": Color("17181a")})
			P.append({"f": both(box(Vector3(0.06, 1.36, 0.3), Vector3(0.022, 0.006, 0.3), 0.0), front(0.0)), "lift": 0.053, "t": 0.004, "gap": 0.0, "col": acc, "rim": acc.darkened(0.3)})
			P.append({"f": both(box(Vector3(0, 1.48, 0), Vector3(0.12, 0.045, 0.3), 0.02), any(front(0.04), back(-0.05))), "t": 0.022, "col": hard, "rim": Color("17181a")})
			P.append({"f": pair(both(box(Vector3(0.235, 1.46, 0.0), Vector3(0.06, 0.07, 0.085), 0.03), half(Vector3(0, 1.385, 0), Vector3(0, -1, 0)))), "t": 0.03, "col": hard, "rim": Color("17181a")})
			P.append({"f": pair(both(box(Vector3(0.31, 1.45, 0.0), Vector3(0.035, 0.07, 0.08), 0.025), half(Vector3(0, 1.39, 0), Vector3(0, -1, 0)))), "t": 0.022, "col": car, "rim": Color("17181a")})
			P.append({"f": pair(both(box(Vector3(0.235, 1.505, 0.0), Vector3(0.03, 0.006, 0.06), 0.0), half(Vector3(0, 1.39, 0), Vector3(0, -1, 0)))), "lift": 0.034, "t": 0.004, "gap": 0.0, "col": acc, "rim": acc.darkened(0.3)})
			P.append({"f": pair(both(box(Vector3(0.57, 1.41, 0.0), Vector3(0.08, 0.3, 0.3), 0.015), half(Vector3(0, 1.395, 0), Vector3(0, -1, 0)))), "t": 0.02, "col": hard, "rim": Color("17181a")})
			P.append({"f": pair(both(box(Vector3(0.44, 1.41, -0.3), Vector3(0.032, 0.05, 0.3), 0.02), back(-0.02))), "t": 0.024, "col": hard, "rim": Color("17181a")})
			P.append({"f": pair(both(box(Vector3(0.13, 0.75, 0.05), Vector3(0.06, 0.11, 0.12), 0.025), front(0.01))), "t": 0.022, "col": hard, "rim": Color("17181a")})
			P.append({"f": pair(both(both(box(Vector3(0.13, 0.29, 0.0), Vector3(0.07, 0.11, 0.1), 0.02), half(Vector3(0, 0.215, 0), Vector3(0, -1, 0))), front(0.02))), "t": 0.026, "col": hard, "rim": Color("17181a")})
			P.append({"f": pair(both(box(Vector3(0.155, 0.15, 0.03), Vector3(0.065, 0.055, 0.13), 0.02), front(-0.03))), "t": 0.016, "col": hard, "rim": Color("17181a"), "on": "skin"})
			P.append({"f": helmet(1.695, 1.59, true), "head": true, "t": 0.024, "lift": 0.002, "col": Color("2a2c2f"), "rim": Color("141516")})
			P.append({"f": pair(both(box(Vector3(0.11, 1.675, 0.0), Vector3(0.05, 0.011, 0.05), 0.004), half(Vector3(0.07, 0, 0), Vector3(-1, 0, 0)))), "head": true, "t": 0.01, "lift": 0.025, "col": Color("1d1f21"), "rim": Color("0f1011"), "gap": 0.0})
			P.append({"f": pair(both(box(Vector3(0.11, 1.7, -0.03), Vector3(0.05, 0.005, 0.03), 0.0), half(Vector3(0.07, 0, 0), Vector3(-1, 0, 0)))), "head": true, "t": 0.004, "lift": 0.025, "col": acc, "rim": acc.darkened(0.3), "gap": 0.0})
			# Mandible: jaw guard round the lower face.
			P.append({"f": both(both(band(1.567, 1.62), half(Vector3(0, 0, -0.01), Vector3(0, 0, -1))), _neg(pair(box(Vector3(0.0, 1.59, 0.13), Vector3(0.025, 0.012, 0.05), 0.006)))), "head": true, "t": 0.022, "lift": 0.004, "col": Color("34373b"), "rim": Color("141516")})
			return {"under": Color(0.27, 0.28, 0.29), "boot": Color(0.27, 0.27, 0.28), "shirt": Color("1e2022"), "lens": Color("ff8a2a"), "plates": P, "rough": 0.62, "metal": 0.15, "nvg": 4}


## Concept B: light polymer armour that grows into a powered exosuit.
static func _suit_b(g: int) -> Dictionary:
	var P := []
	var wh: Color = [Color("8f9296"), Color("c9cdd2"), Color("dfe2e5")][g]
	var gm: Color = [Color("3c4046"), Color("454a52"), Color("2e3238")][g]
	var dk := Color("17191c")
	var glow := Color("1a3644")
	# Chest: one moulded plate with a centre keel line (every grade).
	P.append({"f": both(smax(box(Vector3(0, 1.31, 0), Vector3(0.14, 0.13, 0.3), 0.04), _neg(box(Vector3(0, 1.46, 0.2), Vector3(0.05, 0.035, 0.2), 0.02)), 0.02), front(0.0)), "t": 0.034, "col": wh, "rim": dk})
	P.append({"f": both(box(Vector3(0, 1.3, -0.3), Vector3(0.12, 0.14, 0.3), 0.04), back(-0.02)), "t": 0.03, "col": wh, "rim": dk})
	# Abdomen lames.
	for i in 2 + mini(g, 1):
		P.append({"f": both(box(Vector3(0, 1.14 - i * 0.05, 0.2), Vector3(0.11 - i * 0.01, 0.02, 0.2), 0.008), front(0.0)), "t": 0.024, "col": gm, "rim": dk})
	P.append({"f": pair(both(box(Vector3(0.13, 0.47, 0.05), Vector3(0.05, 0.055, 0.1), 0.02), front(0.025))), "t": 0.03, "col": wh, "rim": dk})
	match g:
		0:
			# Open helmet with a dark glass band (not lit yet).
			P.append({"f": helmet(1.69, 1.6, false), "head": true, "t": 0.018, "lift": 0.002, "col": wh, "rim": dk})
			P.append({"f": both(both(band(1.64, 1.682), half(Vector3(0, 0, 0.03), Vector3(0, 0, -1))), smax(everything(), _neg(box(Vector3(0, 1.6, 0.2), Vector3(0.012, 0.05, 0.1), 0.0)), 0.004)), "head": true, "t": 0.012, "lift": 0.01, "col": Color("1b2630"), "rim": dk})
			return {"under": Color(0.36, 0.37, 0.39), "boot": Color(0.52, 0.53, 0.55), "shirt": Color("30343a"), "plates": P, "rough": 0.55, "metal": 0.05}
		1:
			# Closed helmet, one lit visor band, shoulders, forearms, shins.
			P.append_array(_closed_helmet(wh, gm, dk, glow, 0.02))
			P.append({"f": pair(both(box(Vector3(0.24, 1.46, 0.0), Vector3(0.065, 0.07, 0.09), 0.035), half(Vector3(0, 1.385, 0), Vector3(0, -1, 0)))), "t": 0.03, "col": wh, "rim": dk})
			P.append({"f": pair(box(Vector3(0.57, 1.41, 0.0), Vector3(0.08, 0.3, 0.3), 0.015)), "t": 0.018, "col": gm, "rim": dk})
			P.append({"f": pair(both(both(box(Vector3(0.13, 0.29, 0.0), Vector3(0.07, 0.11, 0.1), 0.02), half(Vector3(0, 0.215, 0), Vector3(0, -1, 0))), front(0.02))), "t": 0.024, "col": wh, "rim": dk})
			return {"under": Color(0.3, 0.31, 0.33), "boot": Color(0.62, 0.64, 0.67), "shirt": Color("2b2e33"), "plates": P, "rough": 0.5, "metal": 0.1, "glowcol": Color("4fd8ff"), "closed": true}
		_:
			# Exosuit: crested closed helmet, collar ring, big pauldrons,
			# power pack on the back, lit seams, armoured legs and boots.
			P.append_array(_closed_helmet(gm, wh, dk, glow, 0.024))
			P.append({"f": both(box(Vector3(0, 1.745, -0.02), Vector3(0.016, 0.1, 0.13), 0.006), half(Vector3(0, 1.715, 0), Vector3(0, -1, 0))), "head": true, "t": 0.012, "lift": 0.027, "col": wh, "rim": dk})
			P.append({"f": pair(both(box(Vector3(0.11, 1.625, -0.01), Vector3(0.04, 0.035, 0.05), 0.012), half(Vector3(0.08, 0, 0), Vector3(-1, 0, 0)))), "head": true, "t": 0.014, "lift": 0.024, "col": wh, "rim": dk})
			P.append({"f": both(box(Vector3(0, 1.5, 0), Vector3(0.13, 0.04, 0.3), 0.02), any(front(0.03), back(-0.05))), "t": 0.026, "col": gm, "rim": dk})
			P.append({"f": both(box(Vector3(0, 1.31, 0.3), Vector3(0.012, 0.1, 0.3), 0.0), front(0.0)), "lift": 0.038, "t": 0.004, "glow": true, "gap": 0.0, "col": glow, "rim": dk})
			P.append({"f": both(smax(box(Vector3(0, 1.28, -0.3), Vector3(0.085, 0.13, 0.3), 0.045), pair(half(Vector3(0.06, 1.15, 0), Vector3(0.8, -0.6, 0).normalized())), 0.02), back(-0.02)), "lift": 0.034, "t": 0.05, "col": gm, "rim": dk})
			for i in 2:
				P.append({"f": pair(both(box(Vector3(0.235 + i * 0.065, 1.46 - i * 0.006, 0.0), Vector3(0.065, 0.075, 0.095), 0.035), half(Vector3(0, 1.38, 0), Vector3(0, -1, 0)))), "t": 0.04 - i * 0.01, "lift": 0.006 + (1 - i) * 0.0, "col": wh if i == 0 else gm, "rim": dk})
			P.append({"f": pair(box(Vector3(0.57, 1.41, 0.0), Vector3(0.085, 0.3, 0.3), 0.015)), "t": 0.022, "col": wh, "rim": dk})
			P.append({"f": pair(both(box(Vector3(0.57, 1.465, 0.0), Vector3(0.06, 0.006, 0.3), 0.0), half(Vector3(0, 1.44, 0), Vector3(0, -1, 0)))), "lift": 0.026, "t": 0.004, "glow": true, "gap": 0.0, "col": glow, "rim": dk})
			P.append({"f": pair(both(box(Vector3(0.13, 0.75, 0.05), Vector3(0.065, 0.13, 0.12), 0.025), front(0.02))), "t": 0.026, "col": wh, "rim": dk})
			P.append({"f": pair(both(both(box(Vector3(0.13, 0.29, 0.0), Vector3(0.075, 0.12, 0.1), 0.02), half(Vector3(0, 0.215, 0), Vector3(0, -1, 0))), front(0.02))), "t": 0.03, "col": wh, "rim": dk})
			P.append({"f": pair(both(box(Vector3(0.155, 0.15, 0.05), Vector3(0.065, 0.055, 0.12), 0.02), front(0.0))), "t": 0.02, "col": wh, "rim": dk, "on": "skin"})
			return {"under": Color(0.2, 0.21, 0.23), "boot": Color(0.33, 0.35, 0.38), "shirt": Color("1f2226"), "plates": P, "rough": 0.5, "metal": 0.2, "glowcol": Color("4fd8ff"), "closed": true}


## Closed helmet in three pieces with real seams between them: a dome
## (top colour), a face plate below the eyes, and one visor band that
## wraps from cheek to cheek.
static func _closed_helmet(top: Color, face: Color, dk: Color, glow: Color, t: float) -> Array:
	var eyes := band(1.638, 1.683)
	return [
		{"f": smax(helmet(1.5, 1.585, false), _neg(both(half(Vector3(0, 1.683, 0), Vector3(0, 1, 0)), front(-0.02))), 0.006), "head": true, "t": t, "lift": 0.003, "col": top, "rim": dk},
		{"f": both(both(band(1.56, 1.638), front(-0.02)), half(Vector3(0, 1.5, 0), Vector3(0, -1, 0))), "head": true, "t": t * 0.9, "lift": 0.003, "col": face, "rim": dk},
		{"f": both(eyes, front(-0.015)), "head": true, "t": t * 0.35, "lift": 0.003, "glow": true, "col": glow, "rim": dk},
	]


static func _suit_c(g: int) -> Dictionary:
	return _suit_a(g)

class_name HeroLook
extends Node3D
## How the survivor looks at each growth tier. The tier comes from the
## worn gear grades (see tier_for), so better gear visibly turns a ragged
## survivor into a regular soldier, a special-ops operator, an exo-suit
## trooper and finally a glowing prototype.
##
## Everything is cheap for phones: one shader on the existing body mesh
## (texture recolour + rim light + panel lines), one outline pass, and a
## handful of low-poly parts riding the bones.

const NAMES := ["생존자", "정규군", "특수부대", "강화 외골격", "프로토타입"]

## Each tier is its own colour family and material, never one tint over
## everything (이드: same-colour gold/silver sets look bad):
## camo: cloth pattern (1 woodland blotch, 2 multicam, 3 digital, 4 hex)
## in colours c1..c4; gear: vest/pouch/helmet ramp and finish; irid: an
## oil-slick shift on the gear; rim / line: edge light and glowing seams;
## shell: added plates; accent: lenses, strobes, the ring.
const TIERS := [
	# 생존자: faded denim and worn brown leather, matte and dirty.
	{"camo": 1, "c": [Color("2c3a4e"), Color("3d4f66"), Color("26303d"), Color("4a5a6e")], "scale": 3.0,
		"gear": [Color("1e140c"), Color("7a5236")], "gear_recolor": 0.9, "irid": 0.0,
		"rough": [0.95, 0.85], "metal": 0.0,
		"rim": Color("ffffff"), "rim_amt": 0.1, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("5a3e2a"), "accent": Color("e0202a"), "glow": 1.0, "outline": Color("0b0b0c")},
	# 정규군: woodland camo, olive canvas webbing.
	{"camo": 1, "c": [Color("2f3a1e"), Color("556b2f"), Color("4a3524"), Color("141810")], "scale": 6.0,
		"gear": [Color("171c10"), Color("6b7448")], "gear_recolor": 0.9, "irid": 0.0,
		"rough": [0.9, 0.85], "metal": 0.0,
		"rim": Color("dfe9c4"), "rim_amt": 0.2, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("4b5634"), "accent": Color("9fe870"), "glow": 1.0, "outline": Color("0a0c07")},
	# 특수부대: desert multicam, coyote-brown plate carrier, orange NVG.
	{"camo": 2, "c": [Color("b49a72"), Color("8a6f4b"), Color("5d6b45"), Color("4a3a28")], "scale": 7.0,
		"gear": [Color("2a2016"), Color("9c7c56")], "gear_recolor": 0.92, "irid": 0.0,
		"rough": [0.85, 0.7], "metal": 0.0,
		"rim": Color("ff8a2a"), "rim_amt": 0.45, "line": Color("ff7a1a"), "line_amt": 0.0,
		"shell": Color("1b1c1f"), "accent": Color("ff8a2a"), "glow": 2.2, "outline": Color("000000")},
	# 강화 외골격: carbon-fibre under-suit, gloss crimson ceramic plates;
	# only the visor lights up.
	{"camo": 5, "c": [Color("111214"), Color("1e2024"), Color.BLACK, Color.BLACK], "scale": 6.0,
		"gear": [Color("3a0609"), Color("d02533")], "gear_recolor": 0.95, "irid": 0.0, "gear_mode": 0,
		"rough": [0.45, 0.15], "metal": 0.0,
		"rim": Color("ffffff"), "rim_amt": 0.15, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("c21f2d"), "accent": Color("33d6ff"), "glow": 2.0, "outline": Color("05070c")},
	# 프로토타입: black chrome armour with engraved gold scrollwork over a
	# fine carbon weave; gold-trimmed plates, a small white visor.
	{"camo": 5, "c": [Color("08080a"), Color("16161a"), Color.BLACK, Color.BLACK], "scale": 9.0,
		"gear": [Color("0e0f12"), Color("6c707a")], "gear_recolor": 0.97, "irid": 0.0, "gear_mode": 1,
		"rough": [0.4, 0.18], "metal": 0.45,
		"rim": Color("ffe2a0"), "rim_amt": 0.18, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("0c0c0e"), "accent": Color("e8c06a"), "glow": 1.2, "outline": Color("050403")},
]

const BODY_SHADER := preload("res://assets/shaders/hero_look.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/outline.gdshader")

## Outline thickness in screen pixels.
const OUTLINE_PX := 1.6

var tier := 0
var ch: Character3D
var _k := 1.0
var _mats: Array[ShaderMaterial] = []
var _nodes: Array[Node] = []
var _strobes: Array[StandardMaterial3D] = []
var _spin: Array[Node3D] = []
var _t := 0.0


## Tier from the worn gear: the average grade of the gun and the six
## armour parts (empty slots count as F), two grades per tier, SSS alone.
static func tier_for(grades: Array) -> int:
	if grades.is_empty():
		return 0
	var s := 0.0
	for g in grades:
		s += maxi(int(g), 0)
	var avg := s / grades.size()
	if avg >= 7.5:
		return 4
	return clampi(int(avg / 2.0), 0, 3)


func _init(character: Character3D, height_m: float) -> void:
	ch = character
	_k = (height_m / 1.85) / ch.model_scale


## The six armour slots, each dressed by its own worn grade.
const SLOTS := ["helmet", "shoulder", "armor", "hands", "knee", "boots"]


## Shape family of one piece: F/E scrap, D/C army, B/A special ops,
## S/SS exo ceramic, SSS prototype chrome (the same steps as tier_for).
static func piece_tier(g: int) -> int:
	if g < 0:
		return -1
	return 4 if g >= 8 else clampi(g / 2, 0, 3)


## t: the suit (body colours and finish) from the average grade.
## slots: worn grade per armour slot (-1 = none); each piece's shape comes
## from its own grade, so changing one piece changes that part of the body.
## Without slots every piece follows the suit (debug herotier=N).
func apply(t: int, slots := {}) -> void:
	tier = clampi(t, 0, TIERS.size() - 1)
	var d: Dictionary = TIERS[tier]
	_body(d)
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	_strobes.clear()
	_spin.clear()
	for slot in SLOTS:
		var g: int = int(slots.get(slot, tier * 2)) if not slots.is_empty() else (8 if tier == 4 else tier * 2)
		if g >= 0:
			_build_slot(slot, g)


func _body(d: Dictionary) -> void:
	if _mats.is_empty():
		for mi in ch._meshes:
			_tag_legs(mi)
			for s in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
				var m := ShaderMaterial.new()
				m.shader = BODY_SHADER
				if src:
					m.set_shader_parameter("albedo_tex", src.albedo_texture)
					# body1 = vest, pouches and helmet; body = the clothes.
					if src.albedo_texture and "body1" in src.albedo_texture.resource_path:
						m.set_shader_parameter("is_gear", true)
					if src.normal_enabled and src.normal_texture:
						m.set_shader_parameter("normal_tex", src.normal_texture)
						m.set_shader_parameter("has_normal", true)
				var o := ShaderMaterial.new()
				o.shader = OUTLINE_SHADER
				# About 1.5 cm of world space, in the mesh's own units.
				o.set_shader_parameter("width_px", OUTLINE_PX)
				m.next_pass = o
				mi.set_surface_override_material(s, m)
				_mats.append(m)
	for m in _mats:
		var c: Array = d["c"]
		m.set_shader_parameter("camo", d["camo"])
		m.set_shader_parameter("c1", c[0])
		m.set_shader_parameter("c2", c[1])
		m.set_shader_parameter("c3", c[2])
		m.set_shader_parameter("c4", c[3])
		m.set_shader_parameter("camo_scale", d["scale"])
		m.set_shader_parameter("gear_dark", d["gear"][0])
		m.set_shader_parameter("gear_light", d["gear"][1])
		m.set_shader_parameter("gear_recolor", d["gear_recolor"])
		m.set_shader_parameter("irid", d["irid"])
		m.set_shader_parameter("gear_mode", d.get("gear_mode", 0))
		m.set_shader_parameter("rough_cloth", d["rough"][0])
		m.set_shader_parameter("rough_gear", d["rough"][1])
		m.set_shader_parameter("metal_gear", d["metal"])
		m.set_shader_parameter("rim_col", d["rim"])
		m.set_shader_parameter("rim_amount", d["rim_amt"])
		m.set_shader_parameter("line_col", d["line"])
		m.set_shader_parameter("line_amount", d["line_amt"])
		(m.next_pass as ShaderMaterial).set_shader_parameter("col", d["outline"])


## Writes into vertex colour red how much each vertex rides the thighs and
## shins, for the shader (gear there gets the trouser camo). Done once per
## mesh; the colour channel is unused by the hero's materials.
func _tag_legs(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh as ArrayMesh
	if mesh == null or mi.skin == null or mesh.has_meta("legs_tagged"):
		return
	var leg := {}
	for i in mi.skin.get_bind_count():
		var n := String(mi.skin.get_bind_name(i))
		if n.ends_with("UpLeg") or n.ends_with("Leg"):
			leg[i] = true
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var nv: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var per := bones.size() / maxi(nv, 1)
		var cols := PackedColorArray()
		cols.resize(nv)
		for v in nv:
			var lw := 0.0
			for k in per:
				if leg.has(bones[v * per + k]):
					lw += w[v * per + k]
			cols[v] = Color(lw, 0, 0, 1)
		arr[Mesh.ARRAY_COLOR] = cols
		var flags := mesh.surface_get_format(s) & ~Mesh.ARRAY_FORMAT_COLOR
		flags &= ~(Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS | Mesh.ARRAY_FORMAT_INDEX)
		if per == 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		out.surface_set_material(s, mesh.surface_get_material(s))
	out.set_meta("legs_tagged", true)
	mi.mesh = out


## Hit flash for the shader body (Character3D.set_flash uses an overlay).
func set_flash(amount: float) -> void:
	for m in _mats:
		m.set_shader_parameter("flash", clampf(amount, 0.0, 1.0) * 0.6)


func _process(delta: float) -> void:
	_t += delta
	var blink := 1.0 if fmod(_t, 1.1) < 0.12 else 0.0
	for m in _strobes:
		m.emission_energy_multiplier = 0.2 + 5.0 * blink
	for n in _spin:
		n.rotate_y(delta * 0.8)


# --- parts --------------------------------------------------------------

func _mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


## A node riding a bone, offset in meters (full-size person) in the
## model's rest frame: +Y up, +Z the body's front.
func _part(bone: String, offset_m: Vector3) -> Node3D:
	var ba := ch.bone_attachment(bone)
	if ba == null:
		return null
	var skel := ba.get_parent() as Skeleton3D
	var rest := skel.get_bone_global_rest(skel.find_bone(bone))
	var node := Node3D.new()
	node.basis = rest.basis.inverse().scaled(Vector3.ONE * _k)
	node.position = rest.basis.inverse() * (offset_m * _k)
	ba.add_child(node)
	_nodes.append(ba)
	return node


func _mesh(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _box(size: Vector3, m: Material, pos: Vector3, parent: Node3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(b, m, pos, parent, rot)


func _sphere(r: float, h: float, m: Material, pos: Vector3, parent: Node3D, scl := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 16
	s.rings = 8
	return _mesh(s, m, pos, parent, Vector3.ZERO, scl)


func _cyl(r: float, h: float, m: Material, pos: Vector3, parent: Node3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 10
	return _mesh(c, m, pos, parent, rot)


## Materials of one piece tier: [main, trim, accent glow].
func _piece_mats(pt: int) -> Array:
	match pt:
		0:
			return [_mat(Color("5c4a36"), 0.95), _mat(Color("8c8a7a"), 0.95), _glow(Color("e0202a"), 1.0)]
		1:
			return [_mat(Color("5d6140"), 0.85), _mat(Color("2a2c22"), 0.8), _glow(Color("9fe870"), 1.0)]
		2:
			return [_mat(Color("8a6c48"), 0.8), _mat(Color("1b1c1f"), 0.55), _glow(Color("ff8a2a"), 2.2)]
		3:
			return [_mat(Color("c21f2d"), 0.12), _mat(Color("15161a"), 0.35, 0.3), _glow(Color("33d6ff"), 2.0)]
	return [_mat(Color("2a2c32"), 0.12, 0.55), _mat(Color("c49a45"), 0.25, 0.45), _glow(Color("e8c06a"), 1.2)]


## One armour piece in the shape of its grade. The second grade of each
## pair (E, C, A, SS) adds one more fitting, so every step shows.
func _build_slot(slot: String, g: int) -> void:
	var pt := piece_tier(g)
	var plus := g % 2 == 1 and g < 8
	var ms := _piece_mats(pt)
	var main: Material = ms[0]
	var trim: Material = ms[1]
	var glow: Material = ms[2]
	match slot:
		"helmet":
			var h := _part("mixamorig_Head", Vector3(0, 0.16, 0.0))
			if h == null:
				return
			# A shell over the head in the grade's shape and finish (the
			# model's own helmet is a texture, so the shell reads first).
			if pt >= 1:
				var dome := SphereMesh.new()
				dome.radius = 0.165 if pt != 2 else 0.155
				dome.height = dome.radius
				dome.is_hemisphere = true
				dome.radial_segments = 18
				dome.rings = 6
				_mesh(dome, main, Vector3(0, -0.03, -0.02), h, Vector3.ZERO, Vector3(1.0, 0.95 if pt != 2 else 0.85, 1.16))
			match pt:
				0:
					# Scrap: a rag tied round the head, knot at the back,
					# taped goggles.
					_cyl(0.165, 0.045, main, Vector3(0, -0.04, -0.02), h)
					_box(Vector3(0.05, 0.09, 0.035), main, Vector3(0.03, -0.04, -0.135), h, Vector3(0, 0, 0.4))
					for x in [-0.04, 0.04]:
						_cyl(0.026, 0.024, _mat(Color("1a2026"), 0.2), Vector3(x, -0.06, 0.135), h, Vector3(PI / 2, 0, 0))
				1:
					# Army steel pot: a flat brim and goggles on the front.
					var brim := CylinderMesh.new()
					brim.top_radius = 0.18
					brim.bottom_radius = 0.185
					brim.height = 0.014
					brim.radial_segments = 18
					_mesh(brim, main, Vector3(0, -0.03, -0.035), h, Vector3.ZERO, Vector3(1.0, 1.0, 1.1))
					for x in [-0.045, 0.045]:
						_cyl(0.028, 0.026, _mat(Color("1a2026"), 0.2), Vector3(x, 0.03, 0.15), h, Vector3(PI / 2 - 0.4, 0, 0))
					_box(Vector3(0.16, 0.018, 0.02), _mat(Color("a89a6e"), 0.9), Vector3(0, 0.03, 0.14), h, Vector3(-0.4, 0, 0))
				2:
					# Special ops high-cut: flip-down quad NVG, headset cups,
					# side rails, IR strobe on the back.
					var nv := Node3D.new()
					nv.position = Vector3(0, 0.015, 0.16)
					nv.rotation = Vector3(-0.2, 0, 0)
					h.add_child(nv)
					_box(Vector3(0.13, 0.04, 0.04), trim, Vector3.ZERO, nv)
					for x in [-0.05, -0.018, 0.018, 0.05]:
						var tube := _cyl(0.016, 0.06, trim, Vector3(x, -0.005, 0.04), nv, Vector3(PI / 2, 0, 0))
						_cyl(0.013, 0.01, glow, Vector3(0, 0.031, 0), tube)
					for x in [-0.15, 0.15]:
						_cyl(0.05, 0.05, trim, Vector3(x, -0.07, 0), h, Vector3(0, 0, PI / 2))
						_box(Vector3(0.012, 0.03, 0.14), trim, Vector3(x * 0.93, 0.0, 0), h)
					var sm := _glow(Color("ff8a2a"), 0.2)
					_strobes.append(sm)
					_box(Vector3(0.03, 0.022, 0.026), sm, Vector3(0, 0.1, -0.13), h)
				3:
					# Exo: closed ceramic helmet, glowing visor slit, ridge,
					# carbon jaw guard.
					_box(Vector3(0.17, 0.03, 0.03), glow, Vector3(0, -0.04, 0.16), h)
					_box(Vector3(0.035, 0.03, 0.3), trim, Vector3(0, 0.14, -0.01), h)
					_box(Vector3(0.14, 0.04, 0.05), trim, Vector3(0, -0.15, 0.12), h, Vector3(0.3, 0, 0))
				4:
					# Prototype: chrome helmet, tall gold crest, warm visor,
					# chrome cheek plates.
					_box(Vector3(0.15, 0.025, 0.03), glow, Vector3(0, -0.04, 0.16), h)
					_box(Vector3(0.025, 0.08, 0.3), trim, Vector3(0, 0.15, -0.02), h)
					for x in [-0.13, 0.13]:
						_box(Vector3(0.025, 0.12, 0.12), main, Vector3(x, -0.1, 0.04), h)
			if plus:
				# Helmet light on the left side.
				_cyl(0.018, 0.07, trim if pt > 0 else main, Vector3(0.15, -0.02, 0.04), h, Vector3(PI / 2, 0, 0))
		"armor":
			match pt:
				0:
					# Scrap: blanket roll on the back, cloth satchel.
					var back := _part("mixamorig_Spine2", Vector3(0, 0.12, -0.17))
					if back:
						_cyl(0.06, 0.34, _mat(Color("6b5a3e"), 0.95), Vector3.ZERO, back, Vector3(0, 0, PI / 2))
						for x in [-0.1, 0.1]:
							_cyl(0.064, 0.02, _mat(Color("4a3222"), 0.95), Vector3(x, 0, 0), back, Vector3(0, 0, PI / 2))
					var hip := _part("mixamorig_Hips", Vector3(0.17, -0.02, 0.02))
					if hip:
						_box(Vector3(0.06, 0.13, 0.16), main, Vector3.ZERO, hip)
				1:
					# Army: magazine pouches across the chest, canteen.
					var chest := _part("mixamorig_Spine2", Vector3(0, -0.07, 0.225))
					if chest:
						for x in [-0.1, -0.034, 0.034, 0.1]:
							_box(Vector3(0.054, 0.12, 0.05), main, Vector3(x, -0.01, 0.01), chest)
							_box(Vector3(0.05, 0.03, 0.054), _mat(Color("8f8a5c"), 0.85), Vector3(x, 0.05, 0.012), chest)
					var hip := _part("mixamorig_Hips", Vector3(-0.17, -0.02, -0.03))
					if hip:
						_cyl(0.045, 0.13, main, Vector3.ZERO, hip)
				2:
					# Special ops: plate carrier with flap and admin pouch.
					var chest := _part("mixamorig_Spine2", Vector3(0, -0.02, 0.17))
					if chest:
						_box(Vector3(0.28, 0.26, 0.05), main, Vector3.ZERO, chest)
						_box(Vector3(0.24, 0.08, 0.06), _mat(Color("6e5538"), 0.85), Vector3(0, -0.07, 0.01), chest)
						_box(Vector3(0.1, 0.07, 0.065), trim, Vector3(0, 0.07, 0.008), chest)
				3:
					# Exo: two rounded ceramic pectoral shells either side of a
					# carbon spine, segmented carbon-and-ceramic belly bands
					# (one flat panel read as a red square on the chest).
					var chest := _part("mixamorig_Spine2", Vector3(0, -0.01, 0.2))
					if chest:
						for sx in [-1.0, 1.0]:
							_sphere(0.085, 0.085, main, Vector3(0.075 * sx, 0.03, -0.02), chest, Vector3(1.0, 0.9, 0.45))
						_box(Vector3(0.03, 0.26, 0.05), trim, Vector3(0, -0.03, 0.0), chest)
						for k in 3:
							_box(Vector3(0.2 - k * 0.02, 0.03, 0.04), trim if k % 2 == 0 else main, Vector3(0, -0.09 - k * 0.04, -0.015), chest)
					var back := _part("mixamorig_Spine2", Vector3(0, 0.02, -0.2))
					if back:
						_box(Vector3(0.24, 0.3, 0.06), trim, Vector3.ZERO, back)
						for x in [-0.07, 0.07]:
							_box(Vector3(0.025, 0.24, 0.02), main, Vector3(x, 0.0, -0.04), back)
				4:
					# Prototype: chrome breastplate with a gold chevron,
					# gold-ribbed back plate, gold collar.
					var chest := _part("mixamorig_Spine2", Vector3(0, -0.01, 0.2))
					if chest:
						_sphere(0.18, 0.2, main, Vector3(0, 0, -0.04), chest, Vector3(1.0, 1.25, 0.45))
						for sx in [-1.0, 1.0]:
							_box(Vector3(0.14, 0.018, 0.02), trim, Vector3(0.055 * sx, 0.02, 0.045), chest, Vector3(0, 0, -0.5 * sx))
					var back := _part("mixamorig_Spine2", Vector3(0, 0.02, -0.2))
					if back:
						_box(Vector3(0.26, 0.32, 0.05), main, Vector3.ZERO, back)
						for y in [0.15, -0.15]:
							_box(Vector3(0.27, 0.02, 0.055), trim, Vector3(0, y, 0), back)
						_box(Vector3(0.02, 0.26, 0.056), trim, Vector3.ZERO, back)
					var neck := _part("mixamorig_Neck", Vector3(0, -0.02, 0.0))
					if neck:
						var ring := TorusMesh.new()
						ring.inner_radius = 0.075
						ring.outer_radius = 0.1
						ring.rings = 20
						ring.ring_segments = 6
						_mesh(ring, trim, Vector3.ZERO, neck)
			if plus:
				# A radio pouch on the left of the chest.
				var r := _part("mixamorig_Spine2", Vector3(0.12, 0.1, 0.2))
				if r:
					_box(Vector3(0.05, 0.09, 0.04), trim, Vector3.ZERO, r)
					_cyl(0.005, 0.14, trim, Vector3(0.0, 0.1, -0.01), r)
		"shoulder":
			# On the chest, not the arms: the aiming pose swung arm parts
			# onto the chest as flat squares.
			for sx in [-1.0, 1.0]:
				var a := _part("mixamorig_Spine2", Vector3(0.2 * sx, 0.13 if pt >= 3 else 0.12, -0.01))
				if a == null:
					continue
				match pt:
					0:
						# Rag wrapping and a strap.
						_box(Vector3(0.13, 0.035, 0.14), main, Vector3.ZERO, a, Vector3(0, 0, -0.3 * sx))
						_box(Vector3(0.02, 0.035, 0.13), trim, Vector3(0.03 * sx, 0.005, 0), a, Vector3(0, 0, -0.3 * sx))
					1:
						# Canvas shoulder pads, stitched edge.
						_box(Vector3(0.14, 0.04, 0.16), main, Vector3.ZERO, a, Vector3(0, 0, -0.32 * sx))
						_box(Vector3(0.124, 0.012, 0.02), trim, Vector3(0, 0.01, 0.065), a, Vector3(0, 0, -0.32 * sx))
					2:
						# Hard coyote pads with a glowing IR patch.
						_box(Vector3(0.15, 0.045, 0.17), main, Vector3.ZERO, a, Vector3(0, 0, -0.35 * sx))
						_box(Vector3(0.07, 0.008, 0.04), glow, Vector3(0.0, 0.024, 0.0), a, Vector3(0, 0, -0.35 * sx))
					3:
						# Gloss ceramic guards, carbon edge.
						_box(Vector3(0.15, 0.045, 0.17), main, Vector3.ZERO, a, Vector3(0, 0, -0.35 * sx))
						_box(Vector3(0.155, 0.02, 0.02), trim, Vector3(0, 0.0, 0.08), a, Vector3(0, 0, -0.35 * sx))
						_box(Vector3(0.1, 0.03, 0.12), main, Vector3(0.05 * sx, -0.035, 0), a, Vector3(0, 0, -0.7 * sx))
					4:
						# Chrome domes ringed in gold.
						_sphere(0.095, 0.08, main, Vector3.ZERO, a, Vector3(1.0, 0.7, 1.1))
						var t := TorusMesh.new()
						t.inner_radius = 0.078
						t.outer_radius = 0.088
						t.rings = 24
						t.ring_segments = 6
						_mesh(t, trim, Vector3(0, -0.005, 0), a, Vector3.ZERO, Vector3(1.0, 1.0, 1.1))
				if plus:
					_box(Vector3(0.05, 0.01, 0.06), trim, Vector3(0, 0.03, 0.0), a, Vector3(0, 0, -0.35 * sx))
		"hands":
			# Rest pose is a T-pose: forearms and hands run along x.
			for fa in [["mixamorig_LeftForeArm", "mixamorig_LeftHand", 1.0], ["mixamorig_RightForeArm", "mixamorig_RightHand", -1.0]]:
				var sx: float = fa[2]
				var f := _part(fa[0], Vector3(0.12 * sx, 0.0, 0))
				var hd := _part(fa[1], Vector3(0.045 * sx, 0.0, 0))
				match pt:
					0:
						# Cloth wraps round the wrist and palm.
						if f:
							for x in [0.07, 0.11]:
								_cyl(0.048, 0.03, main, Vector3(x * sx, 0, 0), f, Vector3(0, 0, PI / 2))
						if hd:
							_box(Vector3(0.06, 0.05, 0.1), trim, Vector3(-0.01 * sx, 0, 0), hd)
					1:
						# Leather work gloves with a cuff.
						if hd:
							_box(Vector3(0.1, 0.05, 0.1), main, Vector3.ZERO, hd)
						if f:
							_cyl(0.052, 0.06, main, Vector3(0.12 * sx, 0, 0), f, Vector3(0, 0, PI / 2))
					2:
						# Tactical gloves: black, hard coyote knuckles, wrist strap.
						if hd:
							_box(Vector3(0.1, 0.05, 0.1), trim, Vector3.ZERO, hd)
							_box(Vector3(0.035, 0.025, 0.09), main, Vector3(0.03 * sx, 0.03, 0), hd)
						if f:
							_cyl(0.054, 0.06, main, Vector3(0.12 * sx, 0, 0), f, Vector3(0, 0, PI / 2))
					3:
						# Ceramic forearm guards over carbon gloves.
						if f:
							_box(Vector3(0.18, 0.085, 0.085), main, Vector3.ZERO, f)
						if hd:
							_box(Vector3(0.1, 0.05, 0.1), trim, Vector3.ZERO, hd)
					4:
						# Chrome gauntlets, gold cuffs, chrome gloves.
						if f:
							_cyl(0.058, 0.19, main, Vector3.ZERO, f, Vector3(0, 0, PI / 2))
							_cyl(0.062, 0.025, trim, Vector3(0.09 * sx, 0, 0), f, Vector3(0, 0, PI / 2))
						if hd:
							_box(Vector3(0.1, 0.05, 0.1), main, Vector3.ZERO, hd)
				if plus and f:
					_box(Vector3(0.06, 0.014, 0.05), glow if pt >= 2 else trim, Vector3(0.0, 0.055, 0), f)
		"knee":
			# Shin bones start at the knee; +Z is the front.
			for leg in ["mixamorig_LeftLeg", "mixamorig_RightLeg"]:
				var k := _part(leg, Vector3(0, 0.0, 0.065))
				if k == null:
					continue
				match pt:
					0:
						# A patch of cloth tied over the knee.
						_box(Vector3(0.12, 0.12, 0.025), main, Vector3.ZERO, k)
						_box(Vector3(0.15, 0.02, 0.03), trim, Vector3(0, -0.035, -0.01), k)
					1:
						# Rubber knee pads.
						_sphere(0.07, 0.07, main, Vector3(0, 0, -0.01), k, Vector3(1.0, 1.2, 0.6))
						_box(Vector3(0.14, 0.02, 0.06), trim, Vector3(0, -0.04, -0.03), k)
					2:
						# Hard-cap pads with a strap above and below.
						_sphere(0.075, 0.075, trim, Vector3(0, 0, -0.005), k, Vector3(1.0, 1.25, 0.6))
						for y in [0.06, -0.06]:
							_box(Vector3(0.14, 0.02, 0.05), main, Vector3(0, y, -0.03), k)
					3:
						# Pointed ceramic knee guard over a shin plate.
						_box(Vector3(0.12, 0.12, 0.045), main, Vector3(0, 0.0, 0.0), k, Vector3(0, 0, PI / 4))
						_box(Vector3(0.08, 0.26, 0.03), trim, Vector3(0, -0.17, -0.01), k)
					4:
						# Chrome greave with a gold knee ring.
						_box(Vector3(0.1, 0.32, 0.035), main, Vector3(0, -0.15, -0.01), k)
						_sphere(0.06, 0.06, trim, Vector3(0, 0.0, 0.0), k, Vector3(1.0, 1.0, 0.6))
				if plus:
					_box(Vector3(0.03, 0.03, 0.02), trim, Vector3(0, 0.07, 0.01), k)
		"boots":
			# Foot bones start at the ankle; the toes point +Z, the sole -Y.
			for foot in ["mixamorig_LeftFoot", "mixamorig_RightFoot"]:
				var b := _part(foot, Vector3(0, 0.0, 0.0))
				if b == null:
					continue
				match pt:
					0:
						# Rags wound round the ankle and over the toes.
						for y in [0.0, 0.05]:
							_cyl(0.07, 0.035, main, Vector3(0, y, 0), b)
						_box(Vector3(0.11, 0.06, 0.12), trim, Vector3(0, -0.05, 0.1), b)
					1:
						# Olive canvas gaiters over the boot tops.
						_cyl(0.074, 0.16, main, Vector3(0, 0.05, 0), b)
						_cyl(0.078, 0.02, trim, Vector3(0, 0.12, 0), b)
					2:
						# Black tactical boots: a high shaft, coyote toe cap.
						_cyl(0.074, 0.14, trim, Vector3(0, 0.04, 0), b)
						_box(Vector3(0.115, 0.08, 0.2), trim, Vector3(0, -0.05, 0.07), b)
						_box(Vector3(0.11, 0.05, 0.07), main, Vector3(0, -0.05, 0.17), b)
					3:
						# Ceramic boots with a shin plate on carbon soles.
						_cyl(0.078, 0.16, main, Vector3(0, 0.05, 0), b)
						_box(Vector3(0.12, 0.085, 0.22), main, Vector3(0, -0.05, 0.08), b)
						_box(Vector3(0.125, 0.025, 0.24), trim, Vector3(0, -0.095, 0.08), b)
					4:
						# Chrome sabatons with a gold ankle band.
						_cyl(0.078, 0.16, main, Vector3(0, 0.05, 0), b)
						_box(Vector3(0.12, 0.085, 0.22), main, Vector3(0, -0.05, 0.08), b)
						_cyl(0.082, 0.03, trim, Vector3(0, 0.0, 0), b)
				if plus:
					_box(Vector3(0.025, 0.03, 0.05), trim if pt > 0 else main, Vector3(0.075, 0.03, 0.0), b)


## Rising specks of light around the body (top tier only).
func _motes(c: Color) -> void:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.38 * ch.height / 1.11
	p.emission_ring_inner_radius = 0.25 * ch.height / 1.11
	p.emission_ring_height = 0.05
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.6
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 0.02)
	var m := _glow(c, 3.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	p.position = Vector3(0, 0.1, 0)
	add_child(p)
	_nodes.append(p)


## The ring at the feet in the tier's colour (thin and plain at first,
## brighter with a turning outer dash ring from the exo-suit up).
func make_ring() -> Node3D:
	var d: Dictionary = TIERS[tier]
	var root := Node3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.21
	tm.outer_radius = 0.24 if tier < 2 else 0.25
	tm.rings = 40
	tm.ring_segments = 6
	var c: Color = Color("e0202a") if tier == 0 else d["accent"]
	_mesh(tm, _glow(c, 1.0 if tier < 2 else d["glow"] * 0.6), Vector3(0, 0.02, 0), root, Vector3.ZERO, Vector3(1, 0.15, 1))
	if tier >= 3:
		var spinner := Node3D.new()
		root.add_child(spinner)
		_spin.append(spinner)
		for i in 12:
			var a := TAU * i / 12.0
			_box(Vector3(0.05, 0.005, 0.012), _glow(c, d["glow"] * 0.5), Vector3(cos(a), 0.02, sin(a)) * 0.29, spinner, Vector3(0, -a, 0))
	return root

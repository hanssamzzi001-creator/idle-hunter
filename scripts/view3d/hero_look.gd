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


func apply(t: int) -> void:
	tier = clampi(t, 0, TIERS.size() - 1)
	var d: Dictionary = TIERS[tier]
	_body(d)
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	_strobes.clear()
	_spin.clear()
	_build_parts(d)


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


func _build_parts(d: Dictionary) -> void:
	var shell := _mat(d["shell"], 0.55 if tier < 3 else 0.25, 0.0 if tier < 3 else 0.5)
	var accent: Color = d["accent"]
	var glow := _glow(accent, d["glow"])
	match tier:
		0:
			# Survivor: scavenged kit. A rolled blanket on the back and a
			# cloth satchel. (No arm pad: in the aiming pose the raised arm
			# put it flat on the chest as a black square.)
			var leather := _mat(Color("4a3222"), 0.95)
			var back := _part("mixamorig_Spine2", Vector3(0, 0.12, -0.17))
			if back:
				_cyl(0.06, 0.34, _mat(Color("6b5a3e"), 0.95), Vector3.ZERO, back, Vector3(0, 0, PI / 2))
				for x in [-0.1, 0.1]:
					_cyl(0.064, 0.02, leather, Vector3(x, 0, 0), back, Vector3(0, 0, PI / 2))
			var hip := _part("mixamorig_Hips", Vector3(0.17, -0.02, 0.02))
			if hip:
				_box(Vector3(0.06, 0.13, 0.16), _mat(Color("5c5040"), 0.95), Vector3.ZERO, hip)
		1:
			# Regular army: goggles on the helmet, a row of magazine
			# pouches across the chest, a canteen on the hip.
			var olive := _mat(Color("6b6a45"), 0.85)
			var h := _part("mixamorig_Head", Vector3(0, 0.1, 0.0))
			if h:
				for x in [-0.04, 0.04]:
					_cyl(0.028, 0.026, _mat(Color("1a2026"), 0.2), Vector3(x, 0.05, 0.14), h, Vector3(PI / 2, 0, 0))
				_box(Vector3(0.15, 0.018, 0.02), _mat(Color("a89a6e"), 0.9), Vector3(0, 0.05, 0.128), h)
			var chest := _part("mixamorig_Spine2", Vector3(0, -0.07, 0.225))
			if chest:
				for x in [-0.1, -0.034, 0.034, 0.1]:
					_box(Vector3(0.054, 0.12, 0.05), olive, Vector3(x, -0.01, 0.01), chest)
					_box(Vector3(0.05, 0.03, 0.054), _mat(Color("8f8a5c"), 0.85), Vector3(x, 0.05, 0.012), chest)
			var hip := _part("mixamorig_Hips", Vector3(-0.17, -0.02, -0.03))
			if hip:
				_cyl(0.045, 0.13, olive, Vector3.ZERO, hip)
		2:
			# Special ops: flip-down quad night vision with orange lenses
			# and a blinking IR strobe on the back of the helmet.
			var h := _part("mixamorig_Head", Vector3(0, 0.115, 0.15))
			if h:
				var nv := Node3D.new()
				nv.rotation = Vector3(-0.2, 0, 0)
				h.add_child(nv)
				_box(Vector3(0.13, 0.04, 0.04), shell, Vector3(0, 0.0, 0.0), nv)
				for x in [-0.05, -0.018, 0.018, 0.05]:
					var tube := _cyl(0.016, 0.06, shell, Vector3(x, -0.005, 0.04), nv, Vector3(PI / 2, 0, 0))
					_cyl(0.013, 0.01, glow, Vector3(0, 0.031, 0), tube)
				var sm := _glow(accent, 0.2)
				_strobes.append(sm)
				_box(Vector3(0.03, 0.022, 0.026), sm, Vector3(0, 0.08, -0.22), h)
			for arm in ["mixamorig_LeftArm", "mixamorig_RightArm"]:
				var a := _part(arm, Vector3(0, 0.045, 0))
				if a:
					_box(Vector3(0.07, 0.008, 0.015), glow, Vector3(0, 0.0, 0.05), a)
			# Plate carrier: a squared front plate with a flap and an admin
			# pouch, comms headset cups over the ears, rails on the helmet.
			var coyote := _mat(Color("8a6c48"), 0.8)
			var chest := _part("mixamorig_Spine2", Vector3(0, -0.02, 0.17))
			if chest:
				_box(Vector3(0.28, 0.26, 0.05), coyote, Vector3.ZERO, chest)
				_box(Vector3(0.24, 0.08, 0.06), _mat(Color("6e5538"), 0.85), Vector3(0, -0.07, 0.01), chest)
				_box(Vector3(0.1, 0.07, 0.065), shell, Vector3(0, 0.07, 0.008), chest)
			var hd := _part("mixamorig_Head", Vector3(0, 0.03, 0.0))
			if hd:
				for x in [-0.115, 0.115]:
					_cyl(0.05, 0.05, shell, Vector3(x * 1.25, 0, 0), hd, Vector3(0, 0, PI / 2))
					_box(Vector3(0.012, 0.03, 0.12), shell, Vector3(x * 1.08, 0.08, 0), hd)
		3:
			# Exo-suit: gloss crimson ceramic shoulder guards with carbon
			# edges, a carbon back pack; only a slim visor slit lights up.
			var ceramic := _mat(d["shell"], 0.12, 0.0)
			var carbon := _mat(Color("15161a"), 0.35, 0.3)
			var h := _part("mixamorig_Head", Vector3(0, 0.1, 0.0))
			if h:
				_box(Vector3(0.14, 0.018, 0.02), glow, Vector3(0, 0.0, 0.125), h)
				_box(Vector3(0.03, 0.025, 0.2), ceramic, Vector3(0, 0.11, -0.01), h)
			# Shoulder guards ride the chest, not the arms: on the arms the
			# aiming pose swung them onto the chest as flat squares.
			for sx in [-1.0, 1.0]:
				var a := _part("mixamorig_Spine2", Vector3(0.2 * sx, 0.13, -0.01))
				if a:
					_box(Vector3(0.13, 0.04, 0.15), ceramic, Vector3.ZERO, a, Vector3(0, 0, -0.35 * sx))
					_box(Vector3(0.135, 0.02, 0.02), carbon, Vector3(0, 0.0, 0.08), a, Vector3(0, 0, -0.35 * sx))
			var back := _part("mixamorig_Spine2", Vector3(0, 0.02, -0.2))
			if back:
				# Carbon pack with two thin ceramic ribs (a solid red panel
				# here read as a red square from the top-down camera).
				_box(Vector3(0.24, 0.3, 0.06), carbon, Vector3.ZERO, back)
				for x in [-0.07, 0.07]:
					_box(Vector3(0.025, 0.24, 0.02), ceramic, Vector3(x, 0.0, -0.04), back)
			# Angular ceramic chest plate with a carbon spine, ceramic
			# forearm guards and a jaw guard under the visor.
			var chest := _part("mixamorig_Spine2", Vector3(0, -0.01, 0.215))
			if chest:
				# Two angled halves make a keeled chest, a carbon spine on the keel.
				for sx in [-1.0, 1.0]:
					_box(Vector3(0.155, 0.22, 0.05), ceramic, Vector3(0.075 * sx, 0, -0.012), chest, Vector3(-0.12, 0.3 * sx, 0))
					_box(Vector3(0.11, 0.07, 0.05), ceramic, Vector3(0.055 * sx, -0.14, -0.03), chest, Vector3(0.15, 0.3 * sx, 0))
				_box(Vector3(0.035, 0.3, 0.05), carbon, Vector3(0, -0.04, 0.03), chest, Vector3(-0.1, 0, 0))
			if h:
				_box(Vector3(0.15, 0.05, 0.05), carbon, Vector3(0, -0.1, 0.1), h, Vector3(0.3, 0, 0))
			# Rest pose is a T-pose: forearms run along x.
			for fa in [["mixamorig_LeftForeArm", 1.0], ["mixamorig_RightForeArm", -1.0]]:
				var f := _part(fa[0], Vector3(0.12 * fa[1], 0.0, 0))
				if f:
					_box(Vector3(0.16, 0.075, 0.075), ceramic, Vector3.ZERO, f)
		4:
			# Prototype: black chrome shells trimmed in polished gold, a gold
			# crest, a small warm visor. Rich material, almost no light.
			# No reflection probe in battle: keep metalness moderate so the
			# chrome and gold read by their own colour, not the dark sky.
			var chrome := _mat(Color("2a2c32"), 0.12, 0.55)
			var gold := _mat(Color("c49a45"), 0.25, 0.45)
			var h := _part("mixamorig_Head", Vector3(0, 0.1, 0.0))
			if h:
				_box(Vector3(0.12, 0.016, 0.02), glow, Vector3(0, 0.0, 0.125), h)
				_box(Vector3(0.022, 0.03, 0.22), gold, Vector3(0, 0.115, -0.01), h)
			for sx in [-1.0, 1.0]:
				var a := _part("mixamorig_Spine2", Vector3(0.2 * sx, 0.12, -0.01))
				if a:
					_sphere(0.085, 0.07, chrome, Vector3.ZERO, a, Vector3(1.0, 0.7, 1.1))
					var trim := TorusMesh.new()
					trim.inner_radius = 0.078
					trim.outer_radius = 0.088
					trim.rings = 24
					trim.ring_segments = 6
					_mesh(trim, gold, Vector3(0, -0.005, 0), a, Vector3.ZERO, Vector3(1.0, 1.0, 1.1))
			var back := _part("mixamorig_Spine2", Vector3(0, 0.02, -0.2))
			if back:
				_box(Vector3(0.26, 0.32, 0.05), chrome, Vector3.ZERO, back)
				_box(Vector3(0.27, 0.02, 0.055), gold, Vector3(0, 0.15, 0), back)
				_box(Vector3(0.27, 0.02, 0.055), gold, Vector3(0, -0.15, 0), back)
				_box(Vector3(0.02, 0.26, 0.056), gold, Vector3(0, 0, 0), back)
			# Chrome breastplate with a gold chevron, a gold collar ring,
			# chrome gauntlets with gold cuffs.
			var chest := _part("mixamorig_Spine2", Vector3(0, -0.01, 0.2))
			if chest:
				_sphere(0.18, 0.2, chrome, Vector3(0, 0, -0.04), chest, Vector3(1.0, 1.25, 0.45))
				for sx in [-1.0, 1.0]:
					_box(Vector3(0.14, 0.018, 0.02), gold, Vector3(0.055 * sx, 0.02, 0.045), chest, Vector3(0, 0, -0.5 * sx))
			var neck := _part("mixamorig_Neck", Vector3(0, -0.02, 0.0))
			if neck:
				var ring := TorusMesh.new()
				ring.inner_radius = 0.075
				ring.outer_radius = 0.1
				ring.rings = 20
				ring.ring_segments = 6
				_mesh(ring, gold, Vector3.ZERO, neck)
			for fa in [["mixamorig_LeftForeArm", 1.0], ["mixamorig_RightForeArm", -1.0]]:
				var f := _part(fa[0], Vector3(0.12 * fa[1], 0.0, 0))
				if f:
					_cyl(0.05, 0.17, chrome, Vector3.ZERO, f, Vector3(0, 0, PI / 2))
					_cyl(0.054, 0.02, gold, Vector3(0.08 * fa[1], 0, 0), f, Vector3(0, 0, PI / 2))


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
